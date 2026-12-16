package com.ridepilot.ridepilot

import android.Manifest
import android.bluetooth.*
import android.bluetooth.le.ScanCallback
import android.bluetooth.le.ScanResult
import android.content.Context
import android.content.pm.PackageManager
import android.view.WindowManager
import android.os.Handler
import android.os.Looper
import androidx.core.app.ActivityCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel
import java.util.UUID
import java.util.ArrayDeque

/** Android 10 ANCS diagnostic implementation. Keep the app open during first tests. */
class MainActivity : FlutterActivity() {
 override fun onCreate(savedInstanceState: android.os.Bundle?) { super.onCreate(savedInstanceState); window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON) }
 private val main = Handler(Looper.getMainLooper())
 private val prefs by lazy { getSharedPreferences("ridepilot_ble", Context.MODE_PRIVATE) }
 private val manager by lazy { getSystemService(BLUETOOTH_SERVICE) as BluetoothManager }
 private val adapter get() = manager.adapter
 private val batterySvc = UUID.fromString("0000180f-0000-1000-8000-00805f9b34fb")
 private val batteryChr = UUID.fromString("00002a19-0000-1000-8000-00805f9b34fb")
 private val ancsSvc = UUID.fromString("7905f431-b5ce-4e99-a40f-4b1e122d00d0")
 private val sourceId = UUID.fromString("9fbf120d-6301-42d9-8c58-25e699a21dbd")
 private val dataId = UUID.fromString("22eac6e9-24d6-4bb5-be44-b36ace7c7bfb")
 private val controlId = UUID.fromString("69d1d8f3-45e1-49a8-9821-9bbdfdaad9d9")
 private val cccd = UUID.fromString("00002902-0000-1000-8000-00805f9b34fb")
 private var events: EventChannel.EventSink? = null
 private var gatt: BluetoothGatt? = null
 private var scanning = false
 private var scanCallback: ScanCallback? = null
 private var selectedAddress: String? = null
 private var userDisconnect = false
 private var retry = 0
 private var connected = false
 private var ready = false
 private var subscriptions = 0
 private var busy = false
 private var gattOperation = false
 private var batteryRequested = false
 private val batteryTick = object:Runnable { override fun run() { if(ready && connected) { batteryRequested=true; serviceQueue(); main.postDelayed(this,60000) } } }
 private val queue = ArrayDeque<Int>()
 private var activeUid: Int? = null
 private var pending = ArrayList<Byte>()
 private val timeout = Runnable { if (busy) { busy = false; activeUid = null; pending.clear(); serviceQueue() } }
 private val reconnect = Runnable { selectedAddress?.let { connect(it) } }
 private fun permitted() = ActivityCompat.checkSelfPermission(this, Manifest.permission.ACCESS_FINE_LOCATION) == PackageManager.PERMISSION_GRANTED
 private fun notify(type:String, value:Any) { main.post { events?.success(mapOf("type" to type, "value" to value)) } }
 private fun state(s:String) = notify("state",s)
 private fun fail(s:String) = notify("error",s)

 override fun configureFlutterEngine(engine:FlutterEngine) {
  super.configureFlutterEngine(engine)
  EventChannel(engine.dartExecutor.binaryMessenger,"ridepilot/ble_events").setStreamHandler(object:EventChannel.StreamHandler {
   override fun onListen(arguments:Any?, sink:EventChannel.EventSink?) { events=sink; state("Ready. Select your paired iPhone.") }
   override fun onCancel(arguments:Any?) { events=null }
  })
  MethodChannel(engine.dartExecutor.binaryMessenger,"ridepilot/ble").setMethodCallHandler { call,result ->
   when(call.method) {
    "paired" -> { if (!permitted()) { ActivityCompat.requestPermissions(this,arrayOf(Manifest.permission.ACCESS_FINE_LOCATION),301); result.error("PERMISSION","Allow location permission, then retry",null) } else {
      val list = adapter.bondedDevices.map { mapOf("name" to (it.name ?: "Bluetooth device"), "address" to it.address) }
      result.success(list)
    } }
    "connect" -> { val addr=call.argument<String>("address") ?: prefs.getString("address",null); if(addr==null) result.error("NO_DEVICE","Select a paired iPhone",null) else { userDisconnect=false; selectedAddress=addr; prefs.edit().putString("address",addr).apply(); retry=0; connect(addr); result.success(null) } }
    "saved" -> result.success(prefs.getString("address",null))
    "scan" -> { scan(); result.success(null) }
    "disconnect" -> { userDisconnect=true; main.removeCallbacks(reconnect); stopScan(); gatt?.disconnect(); state("Disconnected by user"); result.success(null) }
    "readBattery" -> { readBattery(); result.success(null) }
    else -> result.notImplemented()
   }
  }
 }
 private fun connect(address:String) {
  if(!permitted()) { fail("Grant Location permission and enable device Location"); return }
  if(!adapter.isEnabled) { fail("Enable Bluetooth"); return }
  main.removeCallbacks(reconnect)
  stopScan()
  gatt?.close(); gatt=null; connected=false; ready=false; subscriptions=0; busy=false; gattOperation=false; batteryRequested=false; queue.clear(); pending.clear(); main.removeCallbacks(batteryTick)
  try { val device=adapter.getRemoteDevice(address); state("Connecting to ${device.name ?: address}"); gatt=device.connectGatt(this,false,callback,BluetoothDevice.TRANSPORT_LE) }
  catch(e:Exception) { fail("Connect failed: ${e.message}"); scheduleReconnect() }
 }
 private fun scheduleReconnect() {
  if(userDisconnect || selectedAddress==null) return
  val delays = longArrayOf(2000,5000,10000,20000,30000,60000)
  val delay=delays[retry.coerceAtMost(delays.lastIndex)]; retry++
  state("Disconnected. Retrying in ${delay/1000}s")
  main.removeCallbacks(reconnect); main.postDelayed(reconnect,delay)
 }
 private fun scan() {
  if(!permitted()) { ActivityCompat.requestPermissions(this,arrayOf(Manifest.permission.ACCESS_FINE_LOCATION),301); return }
  if(!adapter.isEnabled) { fail("Enable Bluetooth"); return }
  stopScan(); state("Scanning 12 seconds. Pair the iPhone in Android Bluetooth settings first.")
  scanCallback=object:ScanCallback() {
   override fun onScanResult(callbackType:Int,result:ScanResult) {
    val device=result.device
    if(device.bondState==BluetoothDevice.BOND_BONDED) notify("found",mapOf("name" to (device.name ?: "Paired BLE device"),"address" to device.address))
   }
   override fun onScanFailed(code:Int) { scanning=false; fail("Scan error $code") }
  }
  scanning=true; adapter.bluetoothLeScanner?.startScan(scanCallback)
  main.postDelayed({ if(scanning) { stopScan(); state("Scan finished. Select a paired device.") } },12000)
 }
 private fun stopScan() { if(scanning && permitted()) try { adapter.bluetoothLeScanner?.stopScan(scanCallback) } catch(_:Exception) {} ; scanning=false; scanCallback=null }
 private fun subscribe(g:BluetoothGatt,id:UUID):Boolean {
  val ch=g.getService(ancsSvc)?.getCharacteristic(id) ?: return false
  val desc=ch.getDescriptor(cccd) ?: return false
  if(!g.setCharacteristicNotification(ch,true)) return false
  @Suppress("DEPRECATION") desc.value=BluetoothGattDescriptor.ENABLE_NOTIFICATION_VALUE
  @Suppress("DEPRECATION") return g.writeDescriptor(desc)
 }
 private fun readBattery() {
  batteryRequested=true
  serviceQueue()
 }
 private fun serviceQueue() {
  if(!ready || !connected || gattOperation || busy) return
  // Give incoming ANCS attributes priority over periodic battery updates.
  if(subscriptions>=2 && queue.isNotEmpty()) { pump(); return }
  if(batteryRequested) {
   val ch=gatt?.getService(batterySvc)?.getCharacteristic(batteryChr)
   batteryRequested=false
   if(ch==null) { fail("Battery characteristic unavailable"); return }
   gattOperation=true
   if(gatt?.readCharacteristic(ch)!=true) { gattOperation=false; fail("Battery read could not start") }
  }
 }
 private fun pump() {
  if(busy || gattOperation || !ready || subscriptions<2 || queue.isEmpty()) return
  val uid=queue.removeFirst(); val ch=gatt?.getService(ancsSvc)?.getCharacteristic(controlId) ?: return
  // ANCS command 0: UID + AppIdentifier(0), Title(1,max64), Subtitle(2,max64).
  val request=byteArrayOf(0,(uid and 255).toByte(),((uid ushr 8) and 255).toByte(),((uid ushr 16) and 255).toByte(),((uid ushr 24) and 255).toByte(),0,1,64,0,2,64,0,3,120,0)
  activeUid=uid; pending.clear(); busy=true
  @Suppress("DEPRECATION") ch.value=request
  @Suppress("DEPRECATION") if(gatt?.writeCharacteristic(ch)!=true) { busy=false; activeUid=null; fail("ANCS write could not start; retry on next event"); serviceQueue() }
  else main.postDelayed(timeout,3500)
 }
 private fun parseResponse() {
  val bytes=pending.map { it.toInt() and 255 }
  if(bytes.size<5 || bytes[0]!=0) return
  var pos=5; val attrs=mutableMapOf<Int,String>()
  while(pos+3<=bytes.size) {
   val id=bytes[pos]; val len=bytes[pos+1] or (bytes[pos+2] shl 8); pos+=3
   if(len>1024 || pos+len>bytes.size) return
   attrs[id]=String(ByteArray(len){bytes[pos+it].toByte()},Charsets.UTF_8); pos+=len
  }
  if(attrs.containsKey(0) && attrs.containsKey(1) && attrs.containsKey(2) && attrs.containsKey(3)) {
   val app=attrs[0].orEmpty(); val title=attrs[1].orEmpty(); val subtitle=attrs[2].orEmpty(); val message=attrs[3].orEmpty()
   val kind=when { app.contains("whatsapp",true)->"WhatsApp"; app.contains("instagram",true)->"Instagram"; else->"Other" }
   // Phone calls are categorized by the ANCS source event, sent separately.
   notify("notification",mapOf("app" to kind,"appId" to app,"title" to title,"subtitle" to subtitle,"message" to message,"uid" to (activeUid ?: -1)))
   busy=false; activeUid=null; pending.clear(); main.removeCallbacks(timeout); serviceQueue()
  }
 }
 private val callback=object:BluetoothGattCallback() {
  override fun onConnectionStateChange(g:BluetoothGatt,status:Int,newState:Int) {
   if(status==BluetoothGatt.GATT_SUCCESS && newState==BluetoothProfile.STATE_CONNECTED) {
    connected=true; retry=0; state("Connected; discovering services"); if(!g.discoverServices()) fail("Service discovery could not start")
   } else { if(gatt !== g) { g.close(); return }; connected=false; ready=false; main.removeCallbacks(batteryTick); state("Disconnected (GATT $status)"); g.close(); gatt=null; scheduleReconnect() }
  }
  override fun onServicesDiscovered(g:BluetoothGatt,status:Int) {
   if(status!=BluetoothGatt.GATT_SUCCESS) { fail("Discovery failed: $status"); return }
   ready=true; val hasBattery=g.getService(batterySvc)?.getCharacteristic(batteryChr)!=null
   state("Services ready • Battery ${if(hasBattery) "found" else "missing"} • ANCS ${if(g.getService(ancsSvc)!=null) "found" else "missing"}")
   if(g.getService(ancsSvc)!=null && subscribe(g,dataId)) subscriptions=0
   else { subscriptions=0; if(hasBattery) readBattery() }
  }
  override fun onDescriptorWrite(g:BluetoothGatt,descriptor:BluetoothGattDescriptor,status:Int) {
   if(status!=BluetoothGatt.GATT_SUCCESS) { fail("ANCS subscription failed: $status"); return }
   if(descriptor.characteristic.uuid==dataId) { subscriptions=1; if(!subscribe(g,sourceId)) fail("Notification Source subscription failed") }
   else if(descriptor.characteristic.uuid==sourceId) { subscriptions=2; state("Connected • ANCS listening"); main.removeCallbacks(batteryTick); main.postDelayed(batteryTick,60000); readBattery() }
  }
  @Suppress("DEPRECATION") override fun onCharacteristicRead(g:BluetoothGatt,ch:BluetoothGattCharacteristic,status:Int) {
   val value = ch.value
   gattOperation=false
   if(status==BluetoothGatt.GATT_SUCCESS && ch.uuid==batteryChr && value != null && value.isNotEmpty()) notify("battery",value[0].toInt() and 255)
   else if(ch.uuid==batteryChr) fail("Battery read GATT status $status")
   serviceQueue()
  }
  override fun onCharacteristicWrite(g:BluetoothGatt,ch:BluetoothGattCharacteristic,status:Int) {
   if(ch.uuid==controlId && status!=BluetoothGatt.GATT_SUCCESS) {
    busy=false; activeUid=null; pending.clear(); main.removeCallbacks(timeout)
    fail("ANCS Control Point write failed: $status"); serviceQueue()
   }
  }
  @Suppress("DEPRECATION") override fun onCharacteristicChanged(g:BluetoothGatt,ch:BluetoothGattCharacteristic) {
   val bytes=ch.value ?: return
   if(ch.uuid==sourceId && bytes.size>=8) {
    val uid=(0..3).fold(0){acc,i->acc or ((bytes[i+4].toInt() and 255) shl (8*i))}
    val event=bytes[0].toInt() and 255; val category=bytes[2].toInt() and 255
    notify("ancs",mapOf("event" to event,"category" to category,"uid" to uid))
    if(event==0 && (category==1 || category==2 || category==4)) { if(queue.size<20) queue.addLast(uid); serviceQueue() }
   } else if(ch.uuid==dataId) { if(busy) { bytes.forEach { if(pending.size<4096) pending.add(it) }; parseResponse() } }
   else if(ch.uuid==batteryChr && bytes.isNotEmpty()) notify("battery",bytes[0].toInt() and 255)
  }
 }
 override fun onDestroy() { userDisconnect=true; main.removeCallbacks(reconnect); main.removeCallbacks(timeout); main.removeCallbacks(batteryTick); stopScan(); gatt?.close(); super.onDestroy() }
}
