import 'dart:async';
import 'search_page.dart';
import 'notification_history.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_navigation_flutter/google_navigation_flutter.dart';
import 'package:permission_handler/permission_handler.dart';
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
 String connection='Not connected', battery='--', error='', destination='';
 final List<Map<String,String>> notices=[];
 final RideNotificationStore notificationStore=RideNotificationStore();
 bool navBusy=false;
 final Map<String,Timer> noticeTimers={};
 final RegExp locationPattern=RegExp(r'(https?://(?:www\.)?(?:maps\.google\.[^/\s]+|google\.com/maps|maps\.app\.goo\.gl)/[^\s]+|[-+]?\d{1,2}\.\d+\s*,\s*[-+]?\d{1,3}\.\d+)',caseSensitive:false);
 String? savedAddress;
 final input=TextEditingController();
 final favorites=<String,String>{'Home':'','Office':''};
 List<Map<String,String>> devices=[];
 int stage=0; // 0 dashboard, 1 route preview, 2 active ride
 GoogleNavigationViewController? navController;
 bool navReady=false;
 String navError='';
 Timer? navStatsTimer;
 String remaining='--';
 String duration='--';
 NavigationWaypoint? mainWaypoint;
 final List<NavigationWaypoint> intermediateStops=[];

 @override void initState(){super.initState();_load();_initNavigation();stream=events.receiveBroadcastStream().listen(_event,onError:(Object e){if(mounted)setState(()=>error='$e');});}
 Future<void> _load() async {final p=await SharedPreferences.getInstance();if(!mounted)return;setState((){savedAddress=p.getString('iphone');for(final k in favorites.keys)favorites[k]=p.getString('fav$k')??'';});if(savedAddress!=null)await _invoke('connect',{'address':savedAddress});}
 void _event(dynamic raw) {
  if (!mounted || raw is! Map) return;
  final type='${raw['type']}'; final v=raw['value'];
  if(type=='state') setState(()=>connection='$v');
  if(type=='battery') setState(()=>battery='$v');
  if(type=='error') setState(()=>error='$v');
  if(type=='found' && v is Map) {
   final addr='${v['address']}';
   if(!devices.any((d)=>d['address']==addr)) setState(()=>devices.add({'name':'${v['name']}','address':addr}));
  }
  if(type=='ancs' && v is Map && v['category']==1) _notice('Incoming iPhone call','Caller details loading','', 'call-${v['uid']}');
  if(type=='notification' && v is Map) {
   final app='${v['app']}'; final title='${v['title']}'.trim();
   final message='${v['message']}'.trim(); final subtitle='${v['subtitle']}'.trim();
   final uid='${v['uid']}';
   if(app=='WhatsApp'||app=='Instagram') _notice(app,title.isEmpty?'New notification':title,message.isNotEmpty?message:subtitle,uid);
   else if(notices.any((n)=>n['id']=='call-$uid')) _notice('Incoming iPhone call',title.isEmpty?'Unknown caller':title,'','call-$uid');
  }
 }
 void _notice(String app,String title,String message,String id) {
  if(!mounted)return;
  final text=message.replaceAll(RegExp(r'\s+'),' ').trim();
  final match=locationPattern.firstMatch(text);
  setState(() {
   notices.removeWhere((n)=>n['id']==id);
   notices.insert(0,{'id':id,'app':app,'title':title,'message':text,'location':match?.group(0)??''});
   if(notices.length>4) {final old=notices.removeLast();noticeTimers.remove(old['id'])?.cancel();}
  });
  notificationStore.add(RideNotification(id:id,app:app,sender:title,preview:text,receivedAt:DateTime.now()));
  noticeTimers.remove(id)?.cancel();
  noticeTimers[id]=Timer(Duration(seconds:app.contains('call')?12:10),(){
   if(mounted)setState(()=>notices.removeWhere((n)=>n['id']==id));
   noticeTimers.remove(id);
  });
 }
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
 void _select(String value){if(value.trim().isEmpty){ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('Enter or save a destination first')));return;}setState((){destination=value.trim();stage=0;});_prepareRoute();}
 Future<void> _externalMaps()async{final uri=Uri.https('www.google.com','/maps/dir/',{'api':'1','destination':destination});await launchUrl(uri,mode:LaunchMode.externalApplication);}
 Widget _glass(Widget child,{EdgeInsets padding=const EdgeInsets.all(14)})=>Container(padding:padding,decoration:BoxDecoration(color:glass,borderRadius:BorderRadius.circular(22),border:Border.all(color:Colors.white.withOpacity(.16)),boxShadow:const [BoxShadow(color:Color(0x55000000),blurRadius:14,offset:Offset(0,5))]),child:child);
 Widget _status()=>InkWell(onTap:_showDevices,borderRadius:BorderRadius.circular(18),child:_glass(Row(mainAxisSize:MainAxisSize.min,children:[Icon(Icons.bluetooth_connected,size:16,color:connection.contains('Connected')?const Color(0xFF7DE2CC):Colors.white54),const SizedBox(width:6),Text(battery=='--'?'--':'$battery%',style:const TextStyle(fontWeight:FontWeight.bold,fontSize:13)),const SizedBox(width:4),const Icon(Icons.battery_full,size:16),const SizedBox(width:6),const Tooltip(message:'iPhone cellular signal unavailable through current BLE connection',child:Icon(Icons.signal_cellular_off,size:16,color:Colors.white54))]),padding:const EdgeInsets.symmetric(horizontal:11,vertical:9)));
 Future<void> _initNavigation() async {
  if(navBusy)return;
  setState((){navBusy=true;navError='';});
  try {
   final granted=await Permission.locationWhenInUse.request();
   if(!granted.isGranted)throw StateError('Location permission required');
   final before=await GoogleMapsNavigator.areTermsAccepted();
   debugPrint('RidePilot terms before: $before');
   if(!before){
    final dialog=await GoogleMapsNavigator.showTermsAndConditionsDialog('RidePilot Navigation','RidePilot');
    debugPrint('RidePilot dialog accepted: $dialog');
    if(!dialog)throw StateError('Google Navigation terms not accepted');
   }
   var after=await GoogleMapsNavigator.areTermsAccepted();
   if(!after){await Future<void>.delayed(const Duration(milliseconds:750));after=await GoogleMapsNavigator.areTermsAccepted();}
   debugPrint('RidePilot terms after: $after');
   if(!after)throw StateError('Google SDK did not record terms acceptance. Tap Retry.');
   await GoogleMapsNavigator.initializeNavigationSession(taskRemovedBehavior:TaskRemovedBehavior.continueService);
   if(mounted)setState(()=>navReady=true);
  }catch(e,stack){debugPrint('Navigation initialization failed: $e\n$stack');if(mounted)setState(()=>navError='$e');}
  finally{if(mounted)setState(()=>navBusy=false);}
 }
 Future<void> _openSearch()async{
  final selected=await Navigator.push<SelectedDestination>(context,MaterialPageRoute(builder:(_)=>const DestinationSearchPage()));
  if(selected==null||!mounted)return;
  destination=selected.name;
  mainWaypoint=NavigationWaypoint.withLatLngTarget(title:selected.name,target:LatLng(latitude:selected.latitude,longitude:selected.longitude));
  if(!navReady){_show('Navigation not ready. Retry initialization.');return;}
  await _calculateRoute();
 }
 void _openHistory(){Navigator.push(context,MaterialPageRoute(builder:(_)=>NotificationHistoryPage(store:notificationStore)));}
 Future<void> _prepareRoute() async {
  if(!navReady) { _show('Navigation SDK not ready'); return; }
  final match=RegExp(r'^\s*(-?\d+(?:\.\d+)?)\s*,\s*(-?\d+(?:\.\d+)?)\s*$').firstMatch(destination);
  if(match==null){await _openSearch();return;}
  final lat=double.tryParse(match.group(1)!);final lng=double.tryParse(match.group(2)!);
  if(lat==null||lng==null||lat.abs()>90||lng.abs()>180){_show('Invalid GPS coordinates');return;}
  mainWaypoint=NavigationWaypoint.withLatLngTarget(title:'Main destination',target:LatLng(latitude:lat,longitude:lng));
  await _calculateRoute();
 }
 Future<void> _calculateRoute() async {
  if(mainWaypoint==null)return;
  try {
   final status=await GoogleMapsNavigator.setDestinations(Destinations(
    waypoints:[...intermediateStops,mainWaypoint!],
    routingOptions:RoutingOptions(travelMode:NavigationTravelMode.twoWheeler),
    displayOptions:NavigationDisplayOptions(showDestinationMarkers:true),
   ));
   if(status==NavigationRouteStatus.statusOk){
    if(mounted)setState(()=>stage=1);
    await navController?.showRouteOverview();
    _updateNavStats();
   } else {_show('Could not calculate motorcycle route: $status');}
  } catch(e){_show('Route error: $e');}
 }
 Future<void> _startGuidance() async {
  if(stage!=1)return;
  try {await GoogleMapsNavigator.startGuidance();if(mounted)setState(()=>stage=2);
   navStatsTimer?.cancel();navStatsTimer=Timer.periodic(const Duration(seconds:10),(_)=>_updateNavStats());
  }catch(e){_show('Guidance error: $e');}
 }
 Future<void> _stopGuidance() async {
  try{await GoogleMapsNavigator.stopGuidance();}catch(_){}
  navStatsTimer?.cancel();if(mounted)setState(()=>stage=1);
 }
 Future<void> _updateNavStats()async {
  try{final data=await GoogleMapsNavigator.getCurrentTimeAndDistance();
   if(mounted)setState((){remaining='${data.distance.round()} m';duration='${data.time ~/ 60} min';});
  }catch(_){/* No active route yet */}
 }
 void _show(String message){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(message)));}
 Widget _map()=>Stack(children:[
  Positioned.fill(child:navReady?GoogleMapsNavigationView(
   onViewCreated:(controller){navController=controller;controller.setMyLocationEnabled(true);},
   initialNavigationUIEnabledPreference:NavigationUIEnabledPreference.automatic,
  ):Container(color:const Color(0xFF172A3D),alignment:Alignment.center,child:Text(navError.isEmpty?'Initializing Google Navigation…':navError,textAlign:TextAlign.center))),
  if(!navReady && navError.isNotEmpty) Positioned(bottom:110,left:40,right:40,child:FilledButton.icon(onPressed:_initNavigation,icon:const Icon(Icons.refresh),label:const Text('Retry Google Navigation'))),
  Positioned(right:12,bottom:16,child:Column(children:[
   _mapButton(Icons.route,'Route overview',onTap:()=>navController?.showRouteOverview()),
   const SizedBox(height:9),
   _mapButton(Icons.my_location,'Recenter',onTap:()=>navController?.followMyLocation(CameraPerspective.tilted)),
  ])),
 ]);
 Widget _mapButton(IconData icon,String label,{required VoidCallback onTap})=>Tooltip(message:label,child:Material(color:const Color(0xE51A3449),borderRadius:BorderRadius.circular(18),child:InkWell(borderRadius:BorderRadius.circular(18),onTap:onTap,child:Padding(padding:const EdgeInsets.all(12),child:Icon(icon,size:23)))));
 Widget _quick(String name,IconData icon)=>Expanded(child:InkWell(onTap:()=>favorites[name]!.isEmpty?_saveFavorite(name):_select(favorites[name]!),onLongPress:()=>_saveFavorite(name),borderRadius:BorderRadius.circular(16),child:_glass(Column(children:[Icon(icon,size:26),const SizedBox(height:6),Text(name,style:const TextStyle(fontWeight:FontWeight.w600)),const SizedBox(height:3),Text(favorites[name]!.isEmpty?'Set location':'Navigate',style:const TextStyle(fontSize:11,color:Colors.white70))]),padding:const EdgeInsets.symmetric(vertical:12,horizontal:5))));
 Widget _sheet() {
  if (stage == 0) {
   return Column(mainAxisSize: MainAxisSize.min, children: [
    _glass(Row(children: [
     const Icon(Icons.search), const SizedBox(width: 8),
     Expanded(child: InkWell(onTap:_openSearch,child:const Padding(padding:EdgeInsets.symmetric(vertical:12),child:Text('Search destinations, places or addresses',style:TextStyle(color:Colors.white70))))),
     IconButton(onPressed: _openSearch, icon: const Icon(Icons.arrow_forward, color: Color(0xFF54AEFF))),
    ])),
    const SizedBox(height: 10),
    Row(children: [
     _quick('Home', Icons.home_filled), const SizedBox(width: 8),
     _quick('Office', Icons.apartment), const SizedBox(width: 8),
     Expanded(child: InkWell(onTap: _openSearch, child: _glass(
      const Column(children: [Icon(Icons.star, size: 26), SizedBox(height: 6), Text('Saved'), SizedBox(height: 3), Text('Places', style: TextStyle(fontSize: 11, color: Colors.white70))]),
      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 5),
     ))),
    ]),
   ]);
  }
  return _glass(Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
   Text(destination, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold), maxLines: 1, overflow: TextOverflow.ellipsis),
   const SizedBox(height: 7),
   Text(stage == 1 ? 'Review the highlighted route before starting' : 'Google Navigation guidance running', style: const TextStyle(fontSize: 12, color: Colors.white70)),
   const SizedBox(height: 14),
   Row(mainAxisAlignment: MainAxisAlignment.spaceAround, children: [_Metric('Arrival', '--'), _Metric('Time', duration), _Metric('Distance', remaining)]),
   const SizedBox(height: 12),
   Row(children: [
    Expanded(child: FilledButton.icon(onPressed: stage == 1 ? _startGuidance : _stopGuidance,
     icon: Icon(stage == 1 ? Icons.play_arrow : Icons.map_outlined), label: Text(stage == 1 ? 'Start Ride' : 'Stop Ride'))),
    const SizedBox(width: 8),
    OutlinedButton(onPressed: _externalMaps, child: const Text('Google Maps')),
   ]),
   if (stage == 2) Row(children: [
    TextButton.icon(onPressed: () => ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Nearby fuel station search requires Places integration; destination preserved'))), icon: const Icon(Icons.local_gas_station), label: const Text('Fuel')),
    TextButton.icon(onPressed: () => ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Add-stop picker coming next; original destination is preserved'))), icon: const Icon(Icons.add_location_alt), label: const Text('Add stop')),
   ]),
   TextButton(onPressed: () async {if(stage==2)await _stopGuidance();await GoogleMapsNavigator.clearDestinations();if(mounted)setState(()=>stage=0);}, child: const Text('End trip')),
  ]));
 }
 @override Widget build(BuildContext context)=>Scaffold(body:SafeArea(child:LayoutBuilder(builder:(context,limits)=>Stack(children:[Positioned.fill(child:_map()),Positioned(top:12,left:12,right:12,child:Column(children:[Row(children:[Expanded(child:_glass(const Row(mainAxisSize:MainAxisSize.min,children:[Icon(Icons.two_wheeler,color:Color(0xFF55E0CC)),SizedBox(width:5),Flexible(child:Text('RidePilot',maxLines:1,overflow:TextOverflow.ellipsis,style:TextStyle(fontSize:16,fontWeight:FontWeight.bold)))]),padding:const EdgeInsets.symmetric(horizontal:8,vertical:9))),const SizedBox(width:10),_status(),IconButton(onPressed:_openHistory,tooltip:'Notifications',icon:const Icon(Icons.notifications_none,color:Colors.white)),IconButton(onPressed:_showDevices,icon:const Icon(Icons.settings,color:Colors.white))]),if(stage==2)Padding(padding:const EdgeInsets.only(top:10),child:_glass(const Row(children:[Icon(Icons.turn_right,size:40,color:Color(0xFF54AEFF)),SizedBox(width:8),Expanded(child:Text('Navigation guidance pending SDK integration',style:TextStyle(fontWeight:FontWeight.w700)))]))),if(notices.isNotEmpty)Padding(padding:const EdgeInsets.only(top:10),child:Column(children:notices.map((n)=>Padding(padding:const EdgeInsets.only(bottom:6),child:_glass(Row(children:[Icon(n['app']=='WhatsApp'?Icons.chat:n['app']=='Instagram'?Icons.camera_alt:Icons.call,color:const Color(0xFF75E4BB)),const SizedBox(width:10),Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[Text('${n['app']} • ${n['title']}',maxLines:1,overflow:TextOverflow.ellipsis,style:const TextStyle(fontWeight:FontWeight.bold)),if((n['message']??'').isNotEmpty)Text(n['message']!,maxLines:1,overflow:TextOverflow.ellipsis,style:const TextStyle(fontSize:12,color:Colors.white70)),if((n['location']??'').isNotEmpty)TextButton(onPressed:()=>_select(n['location']!),child:const Text('Use detected location'))])),IconButton(onPressed:()=>setState(()=>notices.removeWhere((item)=>item['id']==n['id'])),icon:const Icon(Icons.close))])))).toList()))])),Positioned(left:12,right:12,bottom:12,child:_sheet()),Positioned(left:12,right:12,top:115,child:connection.contains('Disconnected')?_glass(Column(crossAxisAlignment:CrossAxisAlignment.start,children:[Text(connection,style:const TextStyle(fontSize:12)),if(error.isNotEmpty)Text(error,style:const TextStyle(fontSize:11,color:Colors.orangeAccent)),Row(children:[TextButton(onPressed:()=>_invoke('connect',{'address':savedAddress}),child:const Text('Reconnect')),TextButton(onPressed:()=>_invoke('readBattery'),child:const Text('Read battery'))])]),padding:const EdgeInsets.all(8)):const SizedBox.shrink())]))));
 @override void dispose(){navStatsTimer?.cancel();GoogleMapsNavigator.cleanup();stream?.cancel();notificationStore.dispose();for(final timer in noticeTimers.values){timer.cancel();}input.dispose();super.dispose();}
}
class _Metric extends StatelessWidget {final String label,value;const _Metric(this.label,this.value);@override Widget build(BuildContext context)=>Column(children:[Text(value,style:const TextStyle(fontSize:18,fontWeight:FontWeight.bold)),Text(label,style:const TextStyle(fontSize:11,color:Colors.white70))]);}
