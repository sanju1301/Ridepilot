package com.ridepilot.ridepilot

import android.Manifest
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Bundle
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

class MainActivity:FlutterActivity() {
 private var places:PlacesClient?=null
 private var token:AutocompleteSessionToken?=null
 override fun onCreate(savedInstanceState:Bundle?){super.onCreate(savedInstanceState);window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)}
 override fun configureFlutterEngine(engine:FlutterEngine){
  super.configureFlutterEngine(engine)
  val key=try{packageManager.getApplicationInfo(packageName,PackageManager.GET_META_DATA).metaData?.getString("com.google.android.geo.API_KEY").orEmpty()}catch(_:Exception){""}
  if(key.isNotBlank()&&!Places.isInitialized())Places.initializeWithNewPlacesApiEnabled(applicationContext,key)
  if(Places.isInitialized())places=Places.createClient(this)
  EventChannel(engine.dartExecutor.binaryMessenger,"ridepilot/ble_events").setStreamHandler(object:EventChannel.StreamHandler{
   override fun onListen(args:Any?,sink:EventChannel.EventSink?){BleService.listener=sink;BleService.instance?.publishState()}
   override fun onCancel(args:Any?){BleService.listener=null}
  })
  MethodChannel(engine.dartExecutor.binaryMessenger,"ridepilot/ble").setMethodCallHandler{call,result->
   when(call.method){
    "paired"->{if(ActivityCompat.checkSelfPermission(this,Manifest.permission.ACCESS_FINE_LOCATION)!=PackageManager.PERMISSION_GRANTED){ActivityCompat.requestPermissions(this,arrayOf(Manifest.permission.ACCESS_FINE_LOCATION),301);result.error("PERMISSION","Grant location and retry",null)}else{val adapter=(getSystemService(BLUETOOTH_SERVICE) as android.bluetooth.BluetoothManager).adapter;result.success(adapter.bondedDevices.map{mapOf("name" to (it.name?:"Bluetooth device"),"address" to it.address)})}}
    "connect"->{val address=call.argument<String>("address")?:getSharedPreferences("ridepilot_ble",MODE_PRIVATE).getString("address",null);if(address==null)result.error("NO_DEVICE","Select paired iPhone",null)else{val intent=Intent(this,BleService::class.java).setAction(BleService.ACTION_CONNECT).putExtra("address",address);startForegroundService(intent);result.success(null)}}
    "saved"->result.success(getSharedPreferences("ridepilot_ble",MODE_PRIVATE).getString("address",null))
    "autoConnectEnabled"->result.success(!getSharedPreferences("ridepilot_ble",MODE_PRIVATE).getBoolean("manual_disconnect",false))
    "disconnect"->{startService(Intent(this,BleService::class.java).setAction(BleService.ACTION_DISCONNECT));result.success(null)}
    "callAction"->{val uid=call.argument<Int>("uid")?:-1;val action=call.argument<Int>("action")?:-1
     startService(Intent(this,BleService::class.java).setAction(BleService.ACTION_CALL).putExtra("uid",uid).putExtra("action",action));result.success(null)}
    "readBattery"->{startService(Intent(this,BleService::class.java).setAction(BleService.ACTION_BATTERY));result.success(null)}
    else->result.notImplemented()
   }
  }
  MethodChannel(engine.dartExecutor.binaryMessenger,"ridepilot/native_navigation").setMethodCallHandler{call,result->
   when(call.method){
    "open"->{val lat=call.argument<Double>("latitude");val lng=call.argument<Double>("longitude");if(lat==null||lng==null)result.error("COORDINATES","Destination missing",null)else{startActivity(Intent(this,NativeNavigationActivity::class.java).putExtra("lat",lat).putExtra("lng",lng).putExtra("title",call.argument<String>("title")?:"Destination"));result.success(null)}}
    else->result.notImplemented()
   }
  }
  MethodChannel(engine.dartExecutor.binaryMessenger,"ridepilot/places").setMethodCallHandler{call,result->
   val client=places
   if(client==null){result.error("NO_KEY","Google Places not initialized",null);return@setMethodCallHandler}
   when(call.method){
    "autocomplete"->{val query=call.argument<String>("query").orEmpty().trim();if(query.length<2){result.success(emptyList<Map<String,String>>());return@setMethodCallHandler};if(token==null)token=AutocompleteSessionToken.newInstance();val req=FindAutocompletePredictionsRequest.builder().setQuery(query).setRegionCode("IN").setSessionToken(token!!).build();client.findAutocompletePredictions(req).addOnSuccessListener{r->result.success(r.autocompletePredictions.take(6).map{p->mapOf("id" to p.placeId,"name" to p.getPrimaryText(null).toString(),"description" to p.getFullText(null).toString())})}.addOnFailureListener{e->result.error("SEARCH",e.message,null)}}
    "resolve"->{val id=call.argument<String>("id").orEmpty();val req=FetchPlaceRequest.builder(id,listOf(Place.Field.ID,Place.Field.DISPLAY_NAME,Place.Field.LOCATION,Place.Field.FORMATTED_ADDRESS)).setSessionToken(token?:AutocompleteSessionToken.newInstance()).build();client.fetchPlace(req).addOnSuccessListener{r->token=null;val p=r.place;try{val loc=p.javaClass.getMethod("getLocation").invoke(p);if(loc==null){result.error("LOCATION","No coordinates",null)}else{val lat=(loc.javaClass.getField("latitude").get(loc) as Number).toDouble();val lng=(loc.javaClass.getField("longitude").get(loc) as Number).toDouble();result.success(mapOf("name" to (p.displayName?:"Destination"),"address" to (p.formattedAddress?:""),"latitude" to lat,"longitude" to lng,"id" to id))}}catch(e:Exception){result.error("LOCATION",e.message,null)}}.addOnFailureListener{e->result.error("DETAILS",e.message,null)}}
    "resetSession"->{token=null;result.success(null)}
    else->result.notImplemented()
   }
  }
 }
}
