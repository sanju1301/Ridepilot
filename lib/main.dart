import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

void main() { WidgetsFlutterBinding.ensureInitialized(); runApp(const RidePilot()); }

class RidePilot extends StatelessWidget {
  const RidePilot({super.key});
  @override Widget build(BuildContext context) => MaterialApp(
    title: 'RidePilot', debugShowCheckedModeBanner: false,
    theme: ThemeData(brightness: Brightness.dark, colorSchemeSeed: const Color(0xFF00C9AD), scaffoldBackgroundColor: const Color(0xFF0D1520), useMaterial3: true),
    home: const Dashboard(),
  );
}

class Dashboard extends StatefulWidget { const Dashboard({super.key}); @override State<Dashboard> createState() => _DashboardState(); }
class _DashboardState extends State<Dashboard> {
  static const bridge = MethodChannel('ridepilot/ble');
  static const events = EventChannel('ridepilot/ble_events');
  StreamSubscription<dynamic>? subscription;
  String ble = 'Not connected', battery = '--', lastEvent = 'No notification yet';
  bool mapVisible = false;
  String? mapsKey;
  final address = TextEditingController();
  final Map<String,String> favorites = {'Home':'', 'Office':''};
  @override void initState() { super.initState(); _load(); subscription = events.receiveBroadcastStream().listen((e) { if (!mounted || e is! Map) return; setState(() { final kind = e['type']; if (kind == 'state') ble = '${e['value']}'; if (kind == 'battery') battery = '${e['value']}%'; if (kind == 'ancs') lastEvent = 'ANCS event: ${e['value']}'; if (kind == 'error') lastEvent = 'Bluetooth: ${e['value']}'; }); }, onError: (Object e) { if (mounted) setState(() => ble = 'Bluetooth event error'); }); }
  Future<void> _load() async { final prefs = await SharedPreferences.getInstance(); if (!mounted) return; setState(() { for (final key in favorites.keys) { favorites[key] = prefs.getString('fav_$key') ?? ''; } mapsKey = prefs.getString('maps_key'); }); }
  Future<void> _save(String name) async { final c = TextEditingController(text: favorites[name]); final value = await showDialog<String>(context: context, builder: (ctx) => AlertDialog(title: Text('Set $name destination'), content: TextField(controller:c, autofocus:true, decoration:const InputDecoration(hintText:'Address or latitude,longitude')), actions:[TextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('Cancel')), FilledButton(onPressed:()=>Navigator.pop(ctx,c.text.trim()),child:const Text('Save'))])); c.dispose(); if (value == null) return; final prefs = await SharedPreferences.getInstance(); await prefs.setString('fav_$name',value); if(mounted)setState(()=>favorites[name]=value); }
  Future<void> _navigate(String target) async { if(target.trim().isEmpty) { _message('Save a destination first'); return; } final uri = Uri.https('www.google.com','/maps/dir/', {'api':'1','destination':target}); if(!await launchUrl(uri,mode:LaunchMode.externalApplication)) _message('Unable to launch Google Maps'); }
  void _message(String text) { if(mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(text))); }
  Future<void> _scan() async { try { await bridge.invokeMethod('scan'); } catch(e) { _message('BLE scan failed: $e'); } }
  Future<void> _stop() async { try { await bridge.invokeMethod('disconnect'); } catch(e) { _message('$e'); } }
  Future<void> _readBattery() async { try { await bridge.invokeMethod('readBattery'); } catch(e) { _message('Battery read failed: $e'); } }
  @override void dispose() { subscription?.cancel(); address.dispose(); super.dispose(); }
  Widget _panel({required Widget child}) => Container(padding:const EdgeInsets.all(16), decoration:BoxDecoration(color:const Color(0xFF192737),borderRadius:BorderRadius.circular(20)), child:child);
  @override Widget build(BuildContext context) => Scaffold(appBar:AppBar(title:const Text('🏍 RidePilot',style:TextStyle(fontWeight:FontWeight.w800)),backgroundColor:Colors.transparent,actions:[IconButton(tooltip:'About',onPressed:()=>showAboutDialog(context:context,applicationName:'RidePilot',applicationVersion:'0.1 diagnostic prototype',children:[const Text('Embedded map preview, saved places and BLE/ANCS discovery. In-app turn-by-turn navigation and call controls are NOT implemented yet.')]),icon:const Icon(Icons.info_outline))]), body:SafeArea(child:ListView(padding:const EdgeInsets.all(14),children:[
    _panel(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[const Text('RIDE DASHBOARD',style:TextStyle(color:Color(0xFF55DCC7),fontWeight:FontWeight.bold,letterSpacing:2)),const SizedBox(height:8),Text('iPhone Bluetooth: $ble'),Text('iPhone battery: $battery'),const SizedBox(height:6),Text(lastEvent,style:const TextStyle(color:Colors.white70)),const SizedBox(height:12),Wrap(spacing:8,runSpacing:8,children:[FilledButton.icon(onPressed:_scan,icon:const Icon(Icons.bluetooth_searching),label:const Text('Find paired iPhone')),OutlinedButton(onPressed:_readBattery,child:const Text('Read battery')),OutlinedButton(onPressed:_stop,child:const Text('Disconnect'))]),const SizedBox(height:8),const Text('ANCS shows raw event metadata only. Caller names and WhatsApp locations require additional attribute handling and testing.',style:TextStyle(fontSize:12,color:Colors.white60))])),
    const SizedBox(height:12),
    _panel(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[const Text('QUICK DESTINATIONS',style:TextStyle(fontWeight:FontWeight.bold,letterSpacing:1)),const SizedBox(height:10),for(final name in favorites.keys) Padding(padding:const EdgeInsets.only(bottom:8),child:Row(children:[Expanded(child:OutlinedButton.icon(onPressed:()=>_save(name),icon:Icon(name=='Home'?Icons.home:Icons.work),label:Text(favorites[name]!.isEmpty?'Set $name':name))),const SizedBox(width:8),FilledButton(onPressed:()=>_navigate(favorites[name]!),child:const Text('GO'))])),TextField(controller:address,decoration:InputDecoration(labelText:'Address or GPS coordinates',suffixIcon:IconButton(icon:const Icon(Icons.navigation),onPressed:()=>_navigate(address.text))),onSubmitted:_navigate)])),
    const SizedBox(height:12),
    _panel(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[Row(children:[const Expanded(child:Text('GOOGLE MAPS',style:TextStyle(fontWeight:FontWeight.bold,letterSpacing:1))),Switch(value:mapVisible,onChanged:(v)=>setState(()=>mapVisible=v))]),const Text('Map preview only. Google Navigation SDK will be integrated after API key, billing and device compatibility checks.',style:TextStyle(fontSize:12,color:Colors.white70)),const SizedBox(height:12),if(mapVisible) SizedBox(height:250,child:ClipRRect(borderRadius:BorderRadius.circular(12),child:const GoogleMap(initialCameraPosition:CameraPosition(target:LatLng(19.0760,72.8777),zoom:11),myLocationButtonEnabled:false,zoomControlsEnabled:false,compassEnabled:false))) else Container(height:110,alignment:Alignment.center,decoration:BoxDecoration(color:const Color(0xFF253C48),borderRadius:BorderRadius.circular(12)),child:const Text('Tap the switch to load the embedded map'))])),
    const SizedBox(height:16),const Text('Prototype • No root • No iPhone installation • Wi-Fi for maps, BLE for iPhone data',textAlign:TextAlign.center,style:TextStyle(fontSize:11,color:Colors.white54)),
  ])));
}
