import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

void main() => runApp(const RidePilot());
const navy=Color(0xFF081827), blue=Color(0xFF087EFF), glass=Color(0xE51D3449);
class RidePilot extends StatelessWidget {
 const RidePilot({super.key});
 @override Widget build(BuildContext context)=>MaterialApp(title:'RidePilot',debugShowCheckedModeBanner:false,theme:ThemeData(useMaterial3:true,brightness:Brightness.dark,scaffoldBackgroundColor:navy,colorSchemeSeed:blue,fontFamily:'Roboto'),home:const RideScreen());
}
class RideScreen extends StatefulWidget { const RideScreen({super.key}); @override State<RideScreen> createState()=>_RideScreenState(); }
class _RideScreenState extends State<RideScreen> {
 static const channel=MethodChannel('ridepilot/ble');
 static const events=EventChannel('ridepilot/ble_events');
 StreamSubscription<dynamic>? stream;
 String connection='Not connected', battery='--', error='', destination='', activeNotice='', noticeApp='';
 String? savedAddress;
 final input=TextEditingController();
 final favorites=<String,String>{'Home':'','Office':''};
 List<Map<String,String>> devices=[];
 int stage=0; // 0 dashboard, 1 route preview, 2 active ride
 Timer? hideNotice;
 @override void initState(){super.initState();_load();stream=events.receiveBroadcastStream().listen(_event,onError:(Object e){if(mounted)setState(()=>error='$e');});}
 Future<void> _load() async {final p=await SharedPreferences.getInstance();if(!mounted)return;setState((){savedAddress=p.getString('iphone');for(final k in favorites.keys)favorites[k]=p.getString('fav$k')??'';});}
 void _event(dynamic raw){if(!mounted||raw is! Map)return;final type='${raw['type']}',v=raw['value'];setState((){
  if(type=='state')connection='$v';if(type=='battery')battery='$v';if(type=='error')error='$v';
  if(type=='found'&&v is Map){final addr='${v['address']}';if(!devices.any((d)=>d['address']==addr))devices.add({'name':'${v['name']}','address':addr});}
  if(type=='ancs'&&v is Map&&v['category']==1){_notice('Incoming iPhone call','Caller details loading');}
  if(type=='notification'&&v is Map){final app='${v['app']}',title='${v['title']}'.trim();if(app=='WhatsApp'||app=='Instagram'){_notice(app,title.isEmpty?'New notification':title);}else if(noticeApp=='Incoming iPhone call'&&title.isNotEmpty){_notice('Incoming iPhone call',title);}}
 });}
 void _notice(String app,String text){noticeApp=app;activeNotice=text;hideNotice?.cancel();hideNotice=Timer(Duration(seconds:app.contains('call')?12:5),(){if(mounted)setState((){noticeApp='';activeNotice='';});});}
 Future<void> _invoke(String method,[Map<String,dynamic>? args])async{try{await channel.invokeMethod(method,args);}catch(e){if(mounted)setState(()=>error='$e');}}
 Future<void> _showDevices() async {
  try {
   final result = await channel.invokeMethod<List<dynamic>>('paired');
   if (!mounted) return;
   setState(() {
    devices = (result ?? []).whereType<Map>().map((m) => <String,String>{
     'name': '${m['name']}', 'address': '${m['address']}',
    }).toList();
   });
  } catch (e) {
   if (mounted) setState(() => error = 'Permission needed: $e');
  }
  if (!mounted) return;
  showModalBottomSheet<void>(
   context: context, isScrollControlled: true,
   backgroundColor: const Color(0xFF172A3D),
   builder: (ctx) => SafeArea(child: Padding(
    padding: const EdgeInsets.all(18),
    child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
     const Text('Connect your iPhone', style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
     const SizedBox(height: 8),
     const Text('Select the iPhone already paired in Android Bluetooth settings. No iPhone app required.', style: TextStyle(color: Colors.white70)),
     const SizedBox(height: 14),
     ...devices.map((d) => ListTile(
      leading: const Icon(Icons.bluetooth, color: Color(0xFF75D9CB)),
      title: Text(d['name'] ?? 'Device'), subtitle: Text(d['address'] ?? ''),
      onTap: () async {
       Navigator.pop(ctx);
       savedAddress = d['address'];
       if (savedAddress == null) return;
       final prefs = await SharedPreferences.getInstance();
       await prefs.setString('iphone', savedAddress!);
       await _invoke('connect', {'address': savedAddress});
      },
     )),
     const SizedBox(height: 8),
     Wrap(spacing: 8, children: [
      OutlinedButton.icon(onPressed: () { _invoke('scan'); Navigator.pop(ctx); }, icon: const Icon(Icons.search), label: const Text('Scan nearby')),
      OutlinedButton.icon(onPressed: () { Navigator.pop(ctx); _showDevices(); }, icon: const Icon(Icons.refresh), label: const Text('Refresh')),
     ]),
    ]),
   )),
  );
 }
 Future<void> _saveFavorite(String key)async{final ctrl=TextEditingController(text:favorites[key]);final value=await showDialog<String>(context:context,builder:(ctx)=>AlertDialog(title:Text('Set $key'),content:TextField(controller:ctrl,decoration:const InputDecoration(hintText:'Address or coordinates')),actions:[TextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('Cancel')),FilledButton(onPressed:()=>Navigator.pop(ctx,ctrl.text.trim()),child:const Text('Save'))]));ctrl.dispose();if(value==null)return;final p=await SharedPreferences.getInstance();await p.setString('fav$key',value);if(mounted)setState(()=>favorites[key]=value);}
 void _select(String value){if(value.trim().isEmpty){ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('Enter or save a destination first')));return;}setState((){destination=value.trim();stage=1;});}
 Future<void> _externalMaps()async{final uri=Uri.https('www.google.com','/maps/dir/',{'api':'1','destination':destination});await launchUrl(uri,mode:LaunchMode.externalApplication);}
 Widget _glass(Widget child,{EdgeInsets padding=const EdgeInsets.all(14)})=>Container(padding:padding,decoration:BoxDecoration(color:glass,borderRadius:BorderRadius.circular(22),border:Border.all(color:Colors.white.withOpacity(.16)),boxShadow:const [BoxShadow(color:Color(0x55000000),blurRadius:14,offset:Offset(0,5))]),child:child);
 Widget _status()=>InkWell(onTap:_showDevices,borderRadius:BorderRadius.circular(18),child:_glass(Row(mainAxisSize:MainAxisSize.min,children:[Icon(Icons.bluetooth_connected,size:16,color:connection.contains('Connected')?const Color(0xFF7DE2CC):Colors.white54),const SizedBox(width:6),Text(battery=='--'?'--':'$battery%',style:const TextStyle(fontWeight:FontWeight.bold,fontSize:13)),const SizedBox(width:4),const Icon(Icons.battery_full,size:16)]),padding:const EdgeInsets.symmetric(horizontal:11,vertical:9)));
 Widget _map()=>Stack(children:[const Positioned.fill(child:GoogleMap(initialCameraPosition:CameraPosition(target:LatLng(12.9716,77.5946),zoom:12),zoomControlsEnabled:false,myLocationButtonEnabled:false,compassEnabled:true,mapToolbarEnabled:false)),Positioned(right:12,bottom:16,child:Column(children:[_mapButton(Icons.layers_outlined,'Map layers'),const SizedBox(height:9),_mapButton(Icons.my_location,'Recenter')]))]);
 Widget _mapButton(IconData icon,String label)=>Tooltip(message:label,child:Material(color:const Color(0xE51A3449),borderRadius:BorderRadius.circular(18),child:InkWell(borderRadius:BorderRadius.circular(18),onTap:()=>ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('$label requires live navigation map controller'))),child:Padding(padding:const EdgeInsets.all(12),child:Icon(icon,size:23)))));
 Widget _quick(String name,IconData icon)=>Expanded(child:InkWell(onTap:()=>favorites[name]!.isEmpty?_saveFavorite(name):_select(favorites[name]!),onLongPress:()=>_saveFavorite(name),borderRadius:BorderRadius.circular(16),child:_glass(Column(children:[Icon(icon,size:26),const SizedBox(height:6),Text(name,style:const TextStyle(fontWeight:FontWeight.w600)),const SizedBox(height:3),Text(favorites[name]!.isEmpty?'Set location':'Navigate',style:const TextStyle(fontSize:11,color:Colors.white70))]),padding:const EdgeInsets.symmetric(vertical:12,horizontal:5))));
 Widget _sheet() {
  if (stage == 0) {
   return Column(mainAxisSize: MainAxisSize.min, children: [
    _glass(Row(children: [
     const Icon(Icons.search), const SizedBox(width: 8),
     Expanded(child: TextField(controller: input, onSubmitted: _select,
      decoration: const InputDecoration(hintText: 'Search destination', border: InputBorder.none, isDense: true))),
     IconButton(onPressed: () => _select(input.text), icon: const Icon(Icons.arrow_forward, color: Color(0xFF54AEFF))),
    ])),
    const SizedBox(height: 10),
    Row(children: [
     _quick('Home', Icons.home_filled), const SizedBox(width: 8),
     _quick('Office', Icons.apartment), const SizedBox(width: 8),
     Expanded(child: InkWell(onTap: () => _select(input.text), child: _glass(
      const Column(children: [Icon(Icons.star, size: 26), SizedBox(height: 6), Text('Saved'), SizedBox(height: 3), Text('Places', style: TextStyle(fontSize: 11, color: Colors.white70))]),
      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 5),
     ))),
    ]),
   ]);
  }
  return _glass(Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
   Text(destination, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold), maxLines: 1, overflow: TextOverflow.ellipsis),
   const SizedBox(height: 7),
   Text(stage == 1 ? 'Route preview requires Navigation SDK configuration' : 'Active ride UI preview. Native turn-by-turn is not enabled.', style: const TextStyle(fontSize: 12, color: Colors.white70)),
   const SizedBox(height: 14),
   const Row(mainAxisAlignment: MainAxisAlignment.spaceAround, children: [_Metric('ETA', '--'), _Metric('Time', '--'), _Metric('Distance', '--')]),
   const SizedBox(height: 12),
   Row(children: [
    Expanded(child: FilledButton.icon(onPressed: stage == 1 ? () => setState(() => stage = 2) : () => setState(() => stage = 1),
     icon: Icon(stage == 1 ? Icons.play_arrow : Icons.map_outlined), label: Text(stage == 1 ? 'Preview ride UI' : 'Route preview'))),
    const SizedBox(width: 8),
    OutlinedButton(onPressed: _externalMaps, child: const Text('Google Maps')),
   ]),
   if (stage == 2) Row(children: [
    TextButton.icon(onPressed: () => ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Fuel-stop search will be enabled with Places API'))), icon: const Icon(Icons.local_gas_station), label: const Text('Fuel')),
    TextButton.icon(onPressed: () => ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Add-stop requires Navigation SDK'))), icon: const Icon(Icons.add_location_alt), label: const Text('Add stop')),
   ]),
   TextButton(onPressed: () => setState(() => stage = 0), child: const Text('Back to dashboard')),
  ]));
 }
 @override Widget build(BuildContext context)=>Scaffold(body:SafeArea(child:LayoutBuilder(builder:(context,limits)=>Stack(children:[Positioned.fill(child:_map()),Positioned(top:12,left:12,right:12,child:Column(children:[Row(children:[Expanded(child:_glass(const Row(mainAxisSize:MainAxisSize.min,children:[Icon(Icons.two_wheeler,color:Color(0xFF55E0CC)),SizedBox(width:7),Text('Ride',style:TextStyle(fontSize:20,fontWeight:FontWeight.bold)),Text('Pilot',style:TextStyle(fontSize:20,fontWeight:FontWeight.bold,color:Color(0xFF57E3D1)))]),padding:const EdgeInsets.symmetric(horizontal:12,vertical:9))),const SizedBox(width:10),_status(),IconButton(onPressed:_showDevices,icon:const Icon(Icons.settings,color:Colors.white))]),if(stage==2)Padding(padding:const EdgeInsets.only(top:10),child:_glass(const Row(children:[Icon(Icons.turn_right,size:40,color:Color(0xFF54AEFF)),SizedBox(width:8),Expanded(child:Text('Navigation guidance pending SDK integration',style:TextStyle(fontWeight:FontWeight.w700)))]))),if(noticeApp.isNotEmpty)Padding(padding:const EdgeInsets.only(top:10),child:_glass(Row(children:[Icon(noticeApp=='WhatsApp'?Icons.chat:noticeApp=='Instagram'?Icons.camera_alt:Icons.call,color:const Color(0xFF75E4BB)),const SizedBox(width:10),Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[Text(noticeApp,style:const TextStyle(fontWeight:FontWeight.bold)),Text(activeNotice,maxLines:2,overflow:TextOverflow.ellipsis)])),IconButton(onPressed:()=>setState(()=>noticeApp=''),icon:const Icon(Icons.close))])))])),Positioned(left:12,right:12,bottom:12,child:_sheet()),Positioned(left:12,right:12,top:115,child:connection.contains('Disconnected')||error.isNotEmpty?_glass(Column(crossAxisAlignment:CrossAxisAlignment.start,children:[Text(connection,style:const TextStyle(fontSize:12)),if(error.isNotEmpty)Text(error,style:const TextStyle(fontSize:11,color:Colors.orangeAccent)),Row(children:[TextButton(onPressed:()=>_invoke('connect',{'address':savedAddress}),child:const Text('Reconnect')),TextButton(onPressed:()=>_invoke('readBattery'),child:const Text('Read battery'))])]),padding:const EdgeInsets.all(8)):const SizedBox.shrink())]))));
 @override void dispose(){stream?.cancel();hideNotice?.cancel();input.dispose();super.dispose();}
}
class _Metric extends StatelessWidget {final String label,value;const _Metric(this.label,this.value);@override Widget build(BuildContext context)=>Column(children:[Text(value,style:const TextStyle(fontSize:18,fontWeight:FontWeight.bold)),Text(label,style:const TextStyle(fontSize:11,color:Colors.white70))]);}
