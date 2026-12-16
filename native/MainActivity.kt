package com.ridepilot.ridepilot

import android.Manifest
import android.bluetooth.*
import android.bluetooth.le.ScanCallback
import android.bluetooth.le.ScanResult
import android.content.Context
import android.content.pm.PackageManager
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.view.WindowManager
import androidx.core.app.ActivityCompat
import com.google.android.libraries.places.api.Places
import com.google.android.libraries.places.api.model.AutocompleteSessionToken
import com.google.android.libraries.places.api.model.Place
import com.google.android.libraries.places.api.net.FetchPlaceRequest
import com.google.android.libraries.places.api.net.FindAutocompletePredictionsRequest
import com.google.android.libraries.places.api.net.PlacesClient
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel
import java.util.UUID
import java.util.ArrayDeque

class MainActivity: FlutterActivity() {
 private val main=Handler(Looper.getMainLooper())
 private val prefs by lazy {getSharedPreferences("ridepilot_ble",Context.MODE_PRIVATE)}
 private val adapter by lazy {(getSystemService(BLUETOOTH_SERVICE) as BluetoothManager).adapter}
 private var places:PlacesClient?=null
 private var sessionToken:AutocompleteSessionToken?=null
 private val batterySvc=UUID.fromString("0000180f-0000-1000-8000-00805f9b34fb")
 private val batteryChr=UUID.fromString("00002a19-0000-1000-8000-00805f9b34fb")
 private val ancsSvc=UUID.fromString("7905f431-b5ce-4e99-a40f-4b1e122d00d0")
 private val sourceId=UUID.fromString("9fbf120d-6301-42d9-8c58-25e699a21dbd")
 private val dataId=UUID.fromString("22eac6e9-24d6-4bb5-be44-b36ace7c7bfb")
 private val controlId=UUID.fromString("69d1d8f3-45e1-49a8-9821-9bbdfdaad9d9")
 private val cccd=UUID.fromString("00002902-0000-1000-8000-00805f9b34fb")
 private var sink:EventChannel.EventSink?=null
 private var gatt:BluetoothGatt?=null
 private var selected:String?=null
 private var manual=false
 private var ready=false
 private var subscriptions=0
 private var attempts=0
 private var scanning=false
 private var scannerCallback:ScanCallback?=null
 private var operation=false
 private var waitingResponse=false
 private var wantBattery=false
 private var uid:Int?=null
 private val requests=ArrayDeque<Int>()
 private val buffer=ArrayList<Byte>()
 private val retry=Runnable {selected?.let {connect(it)}}
 private val batteryTick=object:Runnable {override fun run(){if(ready){wantBattery=true;nextOperation();main.postDelayed(this,60000)}}}
 private val responseTimeout=Runnable {waitingResponse=false;uid=null;buffer.clear();nextOperation()}
 private fun permitted()=ActivityCompat.checkSelfPermission(this,Manifest.permission.ACCESS_FINE_LOCATION)==PackageManager.PERMISSION_GRANTED
 private fun emit(type:String,value:Any){main.post {sink?.success(mapOf("type" to type,"value" to value))}}
 private fun state(s:String)=emit("state",s)
 private fun fail(s:String)=emit("error",s)
 override fun onCreate(savedInstanceState:Bundle?){super.onCreate(savedInstanceState);window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)}
 override fun configureFlutterEngine(engine:FlutterEngine){
  super.configureFlutterEngine(engine)
  val key=try {packageManager.getApplicationInfo(packageName,PackageManager.GET_META_DATA).metaData?.getString("com.google.android.geo.API_KEY").orEmpty()}catch(_:Exception){""}
  if(key.isNotBlank()&&!Places.isInitialized()){Places.initializeWithNewPlacesApiEnabled(applicationContext,key)}
  if(Places.isInitialized())places=Places.createClient(this)
  EventChannel(engine.dartExecutor.binaryMessenger,"ridepilot/ble_events").setStreamHandler(object:EventChannel.StreamHandler{
   override fun onListen(arguments:Any?,events:EventChannel.EventSink?){sink=events;state("Select paired iPhone")}
   override fun onCancel(arguments:Any?){sink=null}
  })
  MethodChannel(engine.dartExecutor.binaryMessenger,"ridepilot/places").setMethodCallHandler {call,result->
   val client=places
   if(client==null){result.error("NO_KEY","Places SDK unavailable: check API key",null);return@setMethodCallHandler}
   when(call.method){
    "autocomplete"->{
     val text=call.argument<String>("query").orEmpty().trim()
     if(text.length<2){result.success(emptyList<Map<String,String>>());return@setMethodCallHandler}
     if(sessionToken==null)sessionToken=AutocompleteSessionToken.newInstance()
     val req=FindAutocompletePredictionsRequest.builder().setQuery(text).setRegionCode("IN").setSessionToken(sessionToken!!).build()
     client.findAutocompletePredictions(req).addOnSuccessListener {response->result.success(response.autocompletePredictions.take(6).map {p->mapOf("id" to p.placeId,"name" to p.getPrimaryText(null).toString(),"description" to p.getFullText(null).toString())})}.addOnFailureListener {e->result.error("PLACES_SEARCH",e.message,null)}
    }
    "resolve"->{
     val id=call.argument<String>("id").orEmpty()
     if(id.isEmpty()){result.error("NO_ID","Missing place ID",null);return@setMethodCallHandler}
     val req=FetchPlaceRequest.builder(id,listOf(Place.Field.ID,Place.Field.DISPLAY_NAME,Place.Field.LOCATION,Place.Field.FORMATTED_ADDRESS)).setSessionToken(sessionToken ?: AutocompleteSessionToken.newInstance()).build()
     client.fetchPlace(req).addOnSuccessListener { response ->
      sessionToken = null
      val place = response.place
      // Navigation SDK bundles the Maps model classes. The standalone
      // play-services-maps artifact must be excluded, which means Kotlin
      // cannot statically link Place.getLocation()'s LatLng return type.
      // Reflection avoids the compile-time dependency on that duplicate jar.
      try {
       val location = place.javaClass.getMethod("getLocation").invoke(place)
       if (location == null) {
        result.error("NO_LOCATION", "Selected place has no coordinates", null)
       } else {
        val lat = (location.javaClass.getField("latitude").get(location) as Number).toDouble()
        val lng = (location.javaClass.getField("longitude").get(location) as Number).toDouble()
        result.success(mapOf(
         "name" to (place.displayName ?: "Destination"),
         "address" to (place.formattedAddress ?: ""),
         "latitude" to lat, "longitude" to lng, "id" to id
        ))
       }
      } catch (e: Exception) {
       result.error("PLACE_LOCATION", "Could not decode place location: ${e.message}", null)
      }
     }.addOnFailureListener { e -> result.error("PLACE_DETAILS", e.message, null) }
    }
    "resetSession"->{sessionToken=null;result.success(null)}
    else->result.notImplemented()
   }
  }
  MethodChannel(engine.dartExecutor.binaryMessenger,"ridepilot/ble").setMethodCallHandler {call,result->
   when(call.method){
    "paired"->{if(!permitted()){ActivityCompat.requestPermissions(this,arrayOf(Manifest.permission.ACCESS_FINE_LOCATION),301);result.error("PERMISSION","Grant location and retry",null)}else result.success(adapter.bondedDevices.map {mapOf("name" to (it.name?:"Bluetooth device"),"address" to it.address)})}
    "connect"->{val address=call.argument<String>("address")?:prefs.getString("address",null);if(address==null)result.error("NO_DEVICE","Choose paired iPhone",null)else{selected=address;manual=false;attempts=0;prefs.edit().putString("address",address).apply();connect(address);result.success(null)}}
    "saved"->result.success(prefs.getString("address",null))
    "scan"->{scan();result.success(null)}
    "disconnect"->{manual=true;main.removeCallbacks(retry);gatt?.disconnect();result.success(null)}
    "readBattery"->{wantBattery=true;nextOperation();result.success(null)}
    else->result.notImplemented()
   }
  }
 }
 private fun connect(address:String){
  if(!permitted()||!adapter.isEnabled){fail("Bluetooth and Location permissions required");return}
  main.removeCallbacks(retry);stopScan();main.removeCallbacks(batteryTick);main.removeCallbacks(responseTimeout)
  gatt?.close();gatt=null;ready=false;subscriptions=0;operation=false;waitingResponse=false;requests.clear();buffer.clear()
  try{val device=adapter.getRemoteDevice(address);state("Connecting to ${device.name?:"iPhone"}");gatt=device.connectGatt(this,false,callback,BluetoothDevice.TRANSPORT_LE)}catch(e:Exception){fail("Connect: ${e.message}");schedule()}
 }
 private fun schedule(){if(manual||selected==null)return;val delays=longArrayOf(2000,5000,10000,20000,30000,60000);val d=delays[attempts.coerceAtMost(5)];attempts++;state("Disconnected. Retry in ${d/1000}s");main.removeCallbacks(retry);main.postDelayed(retry,d)}
 private fun scan(){if(!permitted()){ActivityCompat.requestPermissions(this,arrayOf(Manifest.permission.ACCESS_FINE_LOCATION),301);return};stopScan();scannerCallback=object:ScanCallback(){override fun onScanResult(type:Int,r:ScanResult){if(r.device.bondState==BluetoothDevice.BOND_BONDED)emit("found",mapOf("name" to (r.device.name?:"Paired device"),"address" to r.device.address))}};scanning=true;adapter.bluetoothLeScanner?.startScan(scannerCallback);main.postDelayed({stopScan()},12000)}
 private fun stopScan(){if(scanning&&permitted())try{adapter.bluetoothLeScanner?.stopScan(scannerCallback)}catch(_:Exception){};scanning=false;scannerCallback=null}
 @Suppress("DEPRECATION")
 private fun subscribe(g:BluetoothGatt,id:UUID):Boolean{
  val ch=g.getService(ancsSvc)?.getCharacteristic(id)?:return false
  val desc=ch.getDescriptor(cccd)?:return false
  if(!g.setCharacteristicNotification(ch,true))return false
  desc.value=BluetoothGattDescriptor.ENABLE_NOTIFICATION_VALUE
  return g.writeDescriptor(desc)
 }
 private fun nextOperation(){
  if(!ready||operation||waitingResponse)return
  if(subscriptions==2&&requests.isNotEmpty()){
   val current=requests.removeFirst();val ch=gatt?.getService(ancsSvc)?.getCharacteristic(controlId)?:return
   val bytes=byteArrayOf(0,(current and 255).toByte(),((current ushr 8) and 255).toByte(),((current ushr 16) and 255).toByte(),((current ushr 24) and 255).toByte(),0,1,64,0,2,64,0,3,120,0)
   uid=current;buffer.clear();operation=true
   ch.value=bytes
   if(gatt?.writeCharacteristic(ch)!=true){operation=false;uid=null;fail("ANCS write not started");nextOperation()}
   return
  }
  if(wantBattery){wantBattery=false;val ch=gatt?.getService(batterySvc)?.getCharacteristic(batteryChr)?:return;operation=true;if(gatt?.readCharacteristic(ch)!=true){operation=false;fail("Battery read not started")}}
 }
 private fun parse(){
  val b=buffer.map {it.toInt() and 255};if(b.size<5||b[0]!=0)return
  var pos=5;val attrs=mutableMapOf<Int,String>()
  while(pos+3<=b.size){val id=b[pos];val length=b[pos+1] or (b[pos+2] shl 8);pos+=3;if(length>1024||pos+length>b.size)return;attrs[id]=String(ByteArray(length){b[pos+it].toByte()},Charsets.UTF_8);pos+=length}
  if(!(0..3).all {attrs.containsKey(it)})return
  val app=attrs[0].orEmpty();val kind=when{app.contains("whatsapp",true)->"WhatsApp";app.contains("instagram",true)->"Instagram";else->"Other"}
  emit("notification",mapOf("app" to kind,"appId" to app,"title" to attrs[1].orEmpty(),"subtitle" to attrs[2].orEmpty(),"message" to attrs[3].orEmpty(),"uid" to (uid?:-1)))
  waitingResponse=false;uid=null;buffer.clear();main.removeCallbacks(responseTimeout);nextOperation()
 }
 private val callback=object:BluetoothGattCallback(){
  override fun onConnectionStateChange(g:BluetoothGatt,status:Int,newState:Int){main.post{
   if(gatt!==g){g.close();return@post}
   if(status==BluetoothGatt.GATT_SUCCESS&&newState==BluetoothProfile.STATE_CONNECTED){attempts=0;state("Connected; discovering services");if(!g.discoverServices())fail("Service discovery failed to start")}
   else{ready=false;main.removeCallbacks(batteryTick);state("Disconnected ($status)");g.close();gatt=null;schedule()}
  }}
  override fun onServicesDiscovered(g:BluetoothGatt,status:Int){main.post{if(gatt!==g)return@post;if(status!=BluetoothGatt.GATT_SUCCESS){fail("Service discovery $status");return@post};ready=true;state("Services ready");if(g.getService(ancsSvc)!=null&&subscribe(g,dataId)){}else{wantBattery=true;nextOperation()}}}
  override fun onDescriptorWrite(g:BluetoothGatt,d:BluetoothGattDescriptor,status:Int){main.post{if(gatt!==g)return@post;if(status!=BluetoothGatt.GATT_SUCCESS){fail("ANCS subscription $status");return@post};if(d.characteristic.uuid==dataId){subscriptions=1;if(!subscribe(g,sourceId))fail("ANCS source subscription failed")}else if(d.characteristic.uuid==sourceId){subscriptions=2;state("Connected • ANCS listening");wantBattery=true;nextOperation();main.removeCallbacks(batteryTick);main.postDelayed(batteryTick,60000)}}}
  @Suppress("DEPRECATION") override fun onCharacteristicRead(g:BluetoothGatt,ch:BluetoothGattCharacteristic,status:Int){val value=ch.value;main.post{if(gatt!==g)return@post;operation=false;if(ch.uuid==batteryChr&&status==BluetoothGatt.GATT_SUCCESS&&value!=null&&value.isNotEmpty())emit("battery",value[0].toInt() and 255);nextOperation()}}
  override fun onCharacteristicWrite(g:BluetoothGatt,ch:BluetoothGattCharacteristic,status:Int){main.post{if(gatt!==g)return@post;if(ch.uuid==controlId){operation=false;if(status==BluetoothGatt.GATT_SUCCESS){waitingResponse=true;main.postDelayed(responseTimeout,4000)}else{uid=null;fail("ANCS write failed $status");nextOperation()}}}}
  @Suppress("DEPRECATION") override fun onCharacteristicChanged(g:BluetoothGatt,ch:BluetoothGattCharacteristic){val bytes=ch.value?:return;main.post{if(gatt!==g)return@post;if(ch.uuid==sourceId&&bytes.size>=8){val id=(0..3).fold(0){a,i->a or ((bytes[i+4].toInt() and 255) shl (8*i))};val event=bytes[0].toInt() and 255;val category=bytes[2].toInt() and 255;emit("ancs",mapOf("event" to event,"category" to category,"uid" to id));if(event==0&&(category==1||category==2||category==4)){if(requests.size<20)requests.addLast(id);nextOperation()}}else if(ch.uuid==dataId){if(waitingResponse){bytes.forEach {if(buffer.size<4096)buffer.add(it)};parse()}}else if(ch.uuid==batteryChr&&bytes.isNotEmpty())emit("battery",bytes[0].toInt() and 255)}}
 }
 override fun onDestroy(){manual=true;main.removeCallbacks(retry);main.removeCallbacks(batteryTick);main.removeCallbacks(responseTimeout);stopScan();gatt?.close();super.onDestroy()}
}
