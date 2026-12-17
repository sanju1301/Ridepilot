package com.ridepilot.ridepilot

import android.Manifest
import android.app.*
import android.bluetooth.*
import android.content.*
import android.content.pm.PackageManager
import android.os.*
import androidx.core.app.ActivityCompat
import io.flutter.plugin.common.EventChannel
import java.util.UUID
import java.util.ArrayDeque

/** Owns the BLE connection independently of the Flutter Activity. */
class BleService:Service(){
 companion object {
  const val ACTION_CONNECT="ridepilot.CONNECT"
  const val ACTION_DISCONNECT="ridepilot.DISCONNECT"
  const val ACTION_BATTERY="ridepilot.BATTERY"
  const val ACTION_CALL="ridepilot.CALL_ACTION"
  @Volatile var instance:BleService?=null
  @Volatile var listener:EventChannel.EventSink?=null
 }
 private val main=Handler(Looper.getMainLooper())
 private val prefs by lazy {getSharedPreferences("ridepilot_ble",MODE_PRIVATE)}
 private val adapter by lazy {(getSystemService(BLUETOOTH_SERVICE) as BluetoothManager).adapter}
 private var gatt:BluetoothGatt?=null
 private var address:String?=null
 private var manual=false
 private var connected=false
 private var ready=false
 private var subscriptions=0
 private var busy=false
 private var operation=false
 private var batteryRequested=false
 private var attempts=0
 private var currentUid:Int?=null
 private var pendingCallAction:Pair<Int,Int>?=null
 private val callFlags=mutableMapOf<Int,Int>()
 private val pending=ArrayList<Byte>()
 private val requests=ArrayDeque<Int>()
 private val queued=mutableSetOf<Int>()
 private val retryCount=mutableMapOf<Int,Int>()
 private val batterySvc=UUID.fromString("0000180f-0000-1000-8000-00805f9b34fb")
 private val batteryChr=UUID.fromString("00002a19-0000-1000-8000-00805f9b34fb")
 private val ancsSvc=UUID.fromString("7905f431-b5ce-4e99-a40f-4b1e122d00d0")
 private val source=UUID.fromString("9fbf120d-6301-42d9-8c58-25e699a21dbd")
 private val data=UUID.fromString("22eac6e9-24d6-4bb5-be44-b36ace7c7bfb")
 private val control=UUID.fromString("69d1d8f3-45e1-49a8-9821-9bbdfdaad9d9")
 private val cccd=UUID.fromString("00002902-0000-1000-8000-00805f9b34fb")
 private var status="Disconnected"
 private val reconnect=Runnable {address?.let{connect(it)}}
 private val batteryTick=object:Runnable{override fun run(){if(connected&&ready){batteryRequested=true;next();main.postDelayed(this,60000)}}}
 private val responseTimeout=Runnable {
  val failed=currentUid
  busy=false;operation=false;currentUid=null;pending.clear()
  if(failed!=null){val attempts=retryCount[failed]?:0
   if(attempts<2){retryCount[failed]=attempts+1;enqueue(failed,true)}
   else {retryCount.remove(failed);emit("error","ANCS details unavailable for notification $failed")}
  }
  next()
 }
 private fun permitted()=ActivityCompat.checkSelfPermission(this,Manifest.permission.ACCESS_FINE_LOCATION)==PackageManager.PERMISSION_GRANTED
 private fun emit(type:String,value:Any){main.post{listener?.success(mapOf("type" to type,"value" to value))}}
 private fun state(s:String){status=s;prefs.edit().putString("connection_status",s).apply();emit("state",s);updateNotification()}
 fun sendCallAction(uid:Int,action:Int){
  val flags=callFlags[uid]?:0
  if((action==0&&(flags and 8)!=0)||(action==1&&(flags and 16)!=0)){pendingCallAction=Pair(uid,action);next()}
  else emit("error","iPhone did not offer that call action")
 }
 fun publishState(){emit("state",status)}
 override fun onBind(intent:Intent?)=null
 override fun onCreate(){super.onCreate();instance=this;val channel=NotificationChannel("ridepilot_ble","RidePilot iPhone connection",NotificationManager.IMPORTANCE_LOW);(getSystemService(NOTIFICATION_SERVICE) as NotificationManager).createNotificationChannel(channel)}
 private fun notification():Notification=Notification.Builder(this,"ridepilot_ble").setSmallIcon(android.R.drawable.ic_dialog_info).setContentTitle("RidePilot Bluetooth").setContentText(status).setOngoing(true).setContentIntent(PendingIntent.getActivity(this,0,Intent(this,MainActivity::class.java),PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)).build()
 private fun updateNotification(){if(instance===this)(getSystemService(NOTIFICATION_SERVICE) as NotificationManager).notify(41,notification())}
 override fun onStartCommand(intent:Intent?,flags:Int,startId:Int):Int{
  startForeground(41,notification())
  when(intent?.action){
   ACTION_CONNECT->{address=intent.getStringExtra("address")?:prefs.getString("address",null);if(address!=null){prefs.edit().putString("address",address).putBoolean("manual_disconnect",false).apply();manual=false;attempts=0;if(!connected)connect(address!!)}}
   ACTION_DISCONNECT->{manual=true;prefs.edit().putBoolean("manual_disconnect",true).apply();main.removeCallbacks(reconnect);gatt?.disconnect();state("Disconnected by user");stopForeground(STOP_FOREGROUND_REMOVE);stopSelf()}
   ACTION_BATTERY->{batteryRequested=true;next()}
   ACTION_CALL->{val uid=intent.getIntExtra("uid",-1);val action=intent.getIntExtra("action",-1);val flags=callFlags[uid]?:0
    if(uid>=0&&action in 0..1&&((action==0&&(flags and 8)!=0)||(action==1&&(flags and 16)!=0))){pendingCallAction=Pair(uid,action);next()}else emit("error","Call action unavailable on this iPhone notification") }
   else->{address=prefs.getString("address",null);if(address!=null&&!prefs.getBoolean("manual_disconnect",false)&&!manual)connect(address!!)}
  }
  return START_STICKY
 }
 private fun connect(addr:String){
  if(!permitted()||!adapter.isEnabled){state("Bluetooth / Location permission required");return}
  main.removeCallbacks(reconnect);main.removeCallbacks(batteryTick);main.removeCallbacks(responseTimeout)
  gatt?.close();gatt=null;connected=false;ready=false;subscriptions=0;busy=false;operation=false;requests.clear();queued.clear();retryCount.clear();pending.clear()
  try{val device=adapter.getRemoteDevice(addr);state("Connecting to ${device.name?:"iPhone"}");gatt=device.connectGatt(this,false,callback,BluetoothDevice.TRANSPORT_LE)}catch(e:Exception){state("Connection error: ${e.message}");schedule()}
 }
 private fun schedule(){if(manual||address==null)return;val intervals=longArrayOf(2000,5000,10000,20000,30000,60000);val wait=intervals[attempts.coerceAtMost(5)];attempts++;state("Out of range • retry in ${wait/1000}s");main.removeCallbacks(reconnect);main.postDelayed(reconnect,wait)}
 @Suppress("DEPRECATION") private fun subscribe(g:BluetoothGatt,id:UUID):Boolean{val c=g.getService(ancsSvc)?.getCharacteristic(id)?:return false;val d=c.getDescriptor(cccd)?:return false;if(!g.setCharacteristicNotification(c,true))return false;d.value=BluetoothGattDescriptor.ENABLE_NOTIFICATION_VALUE;return g.writeDescriptor(d)}
 @Suppress("DEPRECATION") private fun next(){
  if(!ready||operation||busy)return
  if(subscriptions==2&&pendingCallAction!=null){
   val action=pendingCallAction!!;pendingCallAction=null
   val ch=gatt?.getService(ancsSvc)?.getCharacteristic(control)?:return
   ch.value=byteArrayOf(2,(action.first and 255).toByte(),((action.first ushr 8) and 255).toByte(),((action.first ushr 16) and 255).toByte(),((action.first ushr 24) and 255).toByte(),action.second.toByte())
   operation=true
   if(gatt?.writeCharacteristic(ch)!=true){operation=false;emit("error","Could not send call action")}
   return
  }
  if(subscriptions==2&&requests.isNotEmpty()){
   val id=requests.removeFirst();queued.remove(id);val c=gatt?.getService(ancsSvc)?.getCharacteristic(control)?:return
   c.value=byteArrayOf(0,(id and 255).toByte(),((id ushr 8) and 255).toByte(),((id ushr 16) and 255).toByte(),((id ushr 24) and 255).toByte(),0,1,64,0,2,64,0,3,120,0)
   currentUid=id;pending.clear();operation=true
   if(gatt?.writeCharacteristic(c)!=true){operation=false;currentUid=null;next()}
   return
  }
  if(batteryRequested){batteryRequested=false;val c=gatt?.getService(batterySvc)?.getCharacteristic(batteryChr)?:return;operation=true;if(gatt?.readCharacteristic(c)!=true)operation=false}
 }
 private fun enqueue(uid:Int,priority:Boolean=false){
  if(queued.contains(uid)||currentUid==uid)return
  if(requests.size>=120){val dropped=requests.removeFirst();queued.remove(dropped);emit("error","ANCS backlog overflow; oldest notification dropped")}
  if(priority)requests.addFirst(uid) else requests.addLast(uid)
  queued.add(uid)
  next()
 }
 private fun parse(){
  val b=pending.map{it.toInt() and 255};if(b.size<5||b[0]!=0)return
  var p=5;val fields=mutableMapOf<Int,String>()
  while(p+3<=b.size){val id=b[p];val len=b[p+1] or (b[p+2] shl 8);p+=3;if(len>1024||p+len>b.size)return;fields[id]=String(ByteArray(len){b[p+it].toByte()},Charsets.UTF_8);p+=len}
  if(!(0..3).all{fields.containsKey(it)})return
  val app=fields[0].orEmpty();val kind=when{app.contains("whatsapp",true)->"WhatsApp";app.contains("instagram",true)->"Instagram";else->"Other"}
  emit("notification",mapOf("app" to kind,"title" to fields[1].orEmpty(),"subtitle" to fields[2].orEmpty(),"message" to fields[3].orEmpty(),"uid" to (currentUid?:-1)))
  if(kind=="WhatsApp"||kind=="Instagram")NativeNavigationActivity.active?.showIncomingMessage(kind,fields[1].orEmpty(),fields[3].orEmpty())
  if(currentUid!=null&&callFlags.containsKey(currentUid))NativeNavigationActivity.active?.updateCallerName(currentUid?:-1,fields[1].orEmpty())
  busy=false;retryCount.remove(currentUid);currentUid=null;pending.clear();main.removeCallbacks(responseTimeout);next()
 }
 private val callback=object:BluetoothGattCallback(){
  override fun onConnectionStateChange(g:BluetoothGatt,code:Int,newState:Int){main.post{if(gatt!==g){g.close();return@post};if(code==BluetoothGatt.GATT_SUCCESS&&newState==BluetoothProfile.STATE_CONNECTED){connected=true;attempts=0;state("Connected • discovering services");g.discoverServices()}else{connected=false;ready=false;main.removeCallbacks(batteryTick);g.close();gatt=null;state("Disconnected ($code)");schedule()}}}
  override fun onServicesDiscovered(g:BluetoothGatt,code:Int){main.post{if(gatt!==g)return@post;if(code!=BluetoothGatt.GATT_SUCCESS){state("Discovery error $code");schedule();return@post};ready=true;if(g.getService(ancsSvc)!=null&&subscribe(g,data)){}else{state("Connected • battery only");batteryRequested=true;next()}}}
  override fun onDescriptorWrite(g:BluetoothGatt,d:BluetoothGattDescriptor,code:Int){main.post{if(gatt!==g)return@post;if(code!=BluetoothGatt.GATT_SUCCESS){state("ANCS subscription error $code");return@post};if(d.characteristic.uuid==data){subscriptions=1;subscribe(g,source)}else if(d.characteristic.uuid==source){subscriptions=2;state("Connected • ANCS listening");batteryRequested=true;next();main.postDelayed(batteryTick,60000)}}}
  @Suppress("DEPRECATION") override fun onCharacteristicRead(g:BluetoothGatt,c:BluetoothGattCharacteristic,code:Int){val value=c.value;main.post{if(gatt!==g)return@post;operation=false;if(c.uuid==batteryChr&&code==BluetoothGatt.GATT_SUCCESS&&value!=null&&value.isNotEmpty()){val percent=value[0].toInt() and 255;prefs.edit().putInt("battery_percent",percent).apply();emit("battery",percent)};next()}}
  override fun onCharacteristicWrite(g:BluetoothGatt,c:BluetoothGattCharacteristic,code:Int){main.post{if(gatt!==g)return@post;if(c.uuid==control){operation=false;if(code==BluetoothGatt.GATT_SUCCESS){if(currentUid!=null){busy=true;main.postDelayed(responseTimeout,6500)}else next()}else{currentUid=null;next()}}}}
  @Suppress("DEPRECATION") override fun onCharacteristicChanged(g:BluetoothGatt,c:BluetoothGattCharacteristic){val bytes=c.value?:return;main.post{if(gatt!==g)return@post;if(c.uuid==source&&bytes.size>=8){val id=(0..3).fold(0){a,i->a or ((bytes[i+4].toInt() and 255) shl (8*i))};val event=bytes[0].toInt() and 255;val flags=bytes[1].toInt() and 255;val category=bytes[2].toInt() and 255;if(category==1){if(event==2)callFlags.remove(id) else callFlags[id]=flags};emit("ancs",mapOf("event" to event,"category" to category,"uid" to id,"positive" to ((flags and 8)!=0),"negative" to ((flags and 16)!=0)));if(event==2){requests.remove(id);queued.remove(id);retryCount.remove(id);NativeNavigationActivity.active?.dismissIncomingCall(id)}
   else if(event==0||event==1){enqueue(id,category==1)}
   if(category==1&&event!=2)NativeNavigationActivity.active?.showIncomingCall(id,flags)}else if(c.uuid==data&&busy){bytes.forEach{if(pending.size<4096)pending.add(it)};parse()}else if(c.uuid==batteryChr&&bytes.isNotEmpty())emit("battery",bytes[0].toInt() and 255)}}
 }
 override fun onDestroy(){main.removeCallbacks(reconnect);main.removeCallbacks(batteryTick);main.removeCallbacks(responseTimeout);gatt?.close();instance=null;super.onDestroy()}
}
