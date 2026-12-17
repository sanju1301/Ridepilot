import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'search_page.dart';
import 'notification_history.dart';

void main()=>runApp(const RidePilot());
const midnight=Color(0xFF0B1A2A),panel=Color(0xEB1C344A),accent=Color(0xFF58B8FF);
class RidePilot extends StatelessWidget{const RidePilot({super.key});@override Widget build(BuildContext context)=>MaterialApp(debugShowCheckedModeBanner:false,title:'RidePilot',theme:ThemeData(brightness:Brightness.dark,useMaterial3:true,colorSchemeSeed:accent,scaffoldBackgroundColor:midnight),home:const Dashboard());}
class Dashboard extends StatefulWidget{const Dashboard({super.key});@override State<Dashboard> createState()=>_DashboardState();}
class _DashboardState extends State<Dashboard>{
 static const ble=MethodChannel('ridepilot/ble'),nav=MethodChannel('ridepilot/native_navigation');
 static const events=EventChannel('ridepilot/ble_events');
 StreamSubscription<dynamic>? subscription;
 final history=RideNotificationStore();
 final List<Map<String,String>> visible=[];
 final Map<String,Timer> timers={};
 String connection='Disconnected',battery='--',error='';
 int? incomingUid; bool canAccept=false,canDecline=false;
 String? saved;
 Map<String,String> favorites={'Home':'','Office':''};
 @override void initState(){super.initState();subscription=events.receiveBroadcastStream().listen(_event,onError:(Object e){if(mounted)setState(()=>error='$e');});_load();}
 Future<void> _load()async{final p=await SharedPreferences.getInstance();saved=p.getString('iphone');for(final name in favorites.keys){favorites[name]=p.getString('fav$name')??'';}if(mounted)setState((){});if(saved!=null && (await ble.invokeMethod<bool>('autoConnectEnabled')??true)){try{await ble.invokeMethod('connect',{'address':saved});}catch(e){if(mounted)setState(()=>error='$e');}}}
 void _event(dynamic raw){if(!mounted||raw is! Map)return;final type='${raw['type']}',value=raw['value'];if(type=='state')setState(()=>connection='$value');if(type=='battery')setState(()=>battery='$value');if(type=='error')setState(()=>error='$value');if(type=='ancs'&&value is Map&&value['category']==1){incomingUid=value['uid'] as int?;canAccept=value['positive']==true;canDecline=value['negative']==true;_add('Incoming call','Caller details loading','','call-${value['uid']}');}if(type=='ancs'&&value is Map&&value['category']==1&&value['event']==2){final id='call-${value['uid']}';timers.remove(id)?.cancel();setState(()=>visible.removeWhere((n)=>n['id']==id));incomingUid=null;}if(type=='notification'&&value is Map){final app='${value['app']}',uid='${value['uid']}',sender='${value['title']}',message='${value['message']}';if(app=='WhatsApp'||app=='Instagram')_add(app,sender,message,uid);else if(incomingUid!=null && '$incomingUid'==uid)_add('Incoming call',sender,'','call-$uid');}}
 void _add(String app,String sender,String preview,String id){if(!mounted)return;history.add(RideNotification(id:id,app:app,sender:sender,preview:preview,receivedAt:DateTime.now()));setState((){visible.removeWhere((n)=>n['id']==id);visible.insert(0,{'id':id,'app':app,'sender':sender,'preview':preview});if(visible.length>4)visible.removeLast();});timers.remove(id)?.cancel();if(app=='Incoming call')return;timers[id]=Timer(const Duration(seconds:10),(){if(mounted)setState(()=>visible.removeWhere((n)=>n['id']==id));timers.remove(id);});}
 Future<void> _callAction(int action)async{if(incomingUid==null)return;try{await ble.invokeMethod('callAction',{'uid':incomingUid,'action':action});if(mounted)setState(()=>visible.removeWhere((n)=>n['app']=='Incoming call'));}catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('Call action unavailable: $e')));}}
 Widget glass(Widget child,{EdgeInsets padding=const EdgeInsets.all(15)})=>Container(padding:padding,decoration:BoxDecoration(color:panel,borderRadius:BorderRadius.circular(22),border:Border.all(color:Colors.white.withOpacity(.18)),boxShadow:const [BoxShadow(color:Color(0x44000000),blurRadius:14,offset:Offset(0,5))]),child:child);
 Future<void> _devices() async {
  List<dynamic> list=[];
  try { list=await ble.invokeMethod<List<dynamic>>('paired')??[]; }
  catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('Grant Location permission and retry: $e')));return;}
  if(!mounted)return;
  await showModalBottomSheet<void>(context:context,isScrollControlled:true,useSafeArea:true,showDragHandle:true,
    backgroundColor:const Color(0xFF172A3C),builder:(sheetContext)=>DraggableScrollableSheet(
      expand:false,initialChildSize:.68,minChildSize:.35,maxChildSize:.94,
      builder:(ctx,controller)=>ListView(controller:controller,padding:const EdgeInsets.fromLTRB(16,4,16,24),children:[
        const Text('Choose paired iPhone',style:TextStyle(fontSize:20,fontWeight:FontWeight.bold)),
        const SizedBox(height:8),
        const Text('Previously paired Bluetooth devices. Scroll to find your iPhone.',style:TextStyle(color:Colors.white70)),
        const SizedBox(height:10),
        ...list.whereType<Map>().map((d)=>ListTile(
          leading:const Icon(Icons.bluetooth,color:accent),
          title:Text('${d['name']}',maxLines:1,overflow:TextOverflow.ellipsis),
          subtitle:Text('${d['address']}',style:const TextStyle(fontSize:12)),
          onTap:()async{
            final address='${d['address']}';Navigator.pop(sheetContext);
            saved=address;
            final prefs=await SharedPreferences.getInstance();
            await prefs.setString('iphone',address);
            try{await ble.invokeMethod('connect',{'address':address});}
            catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('Bluetooth connection: $e')));}
          })),
        const Divider(),
        ListTile(leading:const Icon(Icons.bluetooth_disabled),title:const Text('Disconnect and stop auto-reconnect'),onTap:(){Navigator.pop(sheetContext);ble.invokeMethod('disconnect');}),
      ])));
 }
 Future<void> _openNavigation(SelectedDestination place)async{try{await nav.invokeMethod('open',{'title':place.name,'latitude':place.latitude,'longitude':place.longitude});}catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('Navigation: $e')));}}
 Future<void> _search()async{final dest=await Navigator.push<SelectedDestination>(context,MaterialPageRoute(builder:(_)=>const DestinationSearchPage()));if(dest!=null)await _openNavigation(dest);}
 Future<void> _favorite(String name)async{final raw=favorites[name]??'';if(raw.isNotEmpty){final parts=raw.split('|');if(parts.length==3){final lat=double.tryParse(parts[1]),lng=double.tryParse(parts[2]);if(lat!=null&&lng!=null){await _openNavigation(SelectedDestination(parts[0],lat,lng));return;}}}final dest=await Navigator.push<SelectedDestination>(context,MaterialPageRoute(builder:(_)=>const DestinationSearchPage()));if(dest==null)return;final p=await SharedPreferences.getInstance();await p.setString('fav$name','${dest.name}|${dest.latitude}|${dest.longitude}');setState(()=>favorites[name]='${dest.name}|${dest.latitude}|${dest.longitude}');await _openNavigation(dest);}
 Widget _tile(String name,IconData icon)=>Expanded(child:InkWell(onTap:()=>_favorite(name),borderRadius:BorderRadius.circular(20),child:glass(Column(children:[Icon(icon,color:accent,size:28),const SizedBox(height:9),Text(name,style:const TextStyle(fontWeight:FontWeight.w700)),const SizedBox(height:3),Text((favorites[name]??'').isEmpty?'Set location':'Navigate',style:const TextStyle(fontSize:11,color:Colors.white70))]),padding:const EdgeInsets.symmetric(vertical:8,horizontal:4))));
 @override Widget build(BuildContext context)=>Scaffold(body:SafeArea(child:Padding(padding:const EdgeInsets.all(12),child:Column(children:[Row(children:[Expanded(child:glass(const Row(children:[Icon(Icons.two_wheeler,color:Color(0xFF66DCC8)),SizedBox(width:6),Flexible(child:Text('RidePilot',overflow:TextOverflow.ellipsis,style:TextStyle(fontSize:17,fontWeight:FontWeight.bold)))]),padding:const EdgeInsets.all(10))),const SizedBox(width:6),InkWell(onTap:_devices,child:glass(Row(mainAxisSize:MainAxisSize.min,children:[const Icon(Icons.bluetooth,size:16,color:accent),const SizedBox(width:5),Text(battery=='--'?'--':'$battery%',style:const TextStyle(fontSize:13))]),padding:const EdgeInsets.all(10))),IconButton(tooltip:'Notification history',onPressed:()=>Navigator.push(context,MaterialPageRoute(builder:(_)=>NotificationHistoryPage(store:history))),icon:const Icon(Icons.notifications_none)),IconButton(tooltip:'Bluetooth settings',onPressed:_devices,icon:const Icon(Icons.settings_outlined))]),const SizedBox(height:12),Expanded(child:Stack(children:[Positioned.fill(child:glass(Column(mainAxisAlignment:MainAxisAlignment.center,children:[const Icon(Icons.map_outlined,size:90,color:Color(0xFF53A5DD)),const SizedBox(height:12),const Text('Google Maps Navigation',style:TextStyle(fontSize:22,fontWeight:FontWeight.bold)),const SizedBox(height:10),const Text('Choose a destination to open the native Google map inside RidePilot.',textAlign:TextAlign.center,style:TextStyle(color:Colors.white70)),const SizedBox(height:12),FilledButton.icon(onPressed:_search,icon:const Icon(Icons.search),label:const Text('Search & Get Directions'))]))),if(visible.isNotEmpty)Positioned(top:10,left:10,right:10,child:Column(children:visible.map((n)=>Padding(padding:const EdgeInsets.only(bottom:6),child:glass(Row(children:[Icon(n['app']=='WhatsApp'?Icons.chat:n['app']=='Instagram'?Icons.camera_alt:Icons.call,color:const Color(0xFF6DDBB1)),const SizedBox(width:10),Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[Text('${n['sender']}',maxLines:1,overflow:TextOverflow.ellipsis,style:const TextStyle(fontWeight:FontWeight.bold)),if((n['preview']??'').isNotEmpty)Text(n['preview']!,maxLines:1,overflow:TextOverflow.ellipsis),if(n['app']=='Incoming call')Wrap(spacing:8,children:[if(canAccept)TextButton.icon(onPressed:()=>_callAction(0),icon:const Icon(Icons.call,color:Colors.greenAccent),label:const Text('Accept',style:TextStyle(color:Colors.greenAccent))),if(canDecline)TextButton.icon(onPressed:()=>_callAction(1),icon:const Icon(Icons.call_end,color:Colors.redAccent),label:const Text('Reject',style:TextStyle(color:Colors.redAccent)))])]))])))).toList()))])),const SizedBox(height:12),InkWell(onTap:_search,child:glass(const Row(children:[Icon(Icons.search),SizedBox(width:10),Expanded(child:Text('Search destinations, places or addresses',style:TextStyle(color:Colors.white70))),Icon(Icons.arrow_forward,color:accent)]))),const SizedBox(height:6),Row(children:[_tile('Home',Icons.home_filled),const SizedBox(width:8),_tile('Office',Icons.apartment)]),const SizedBox(height:8),Text(connection,maxLines:1,overflow:TextOverflow.ellipsis,style:const TextStyle(fontSize:11,color:Colors.white70))]))));
 @override void dispose(){subscription?.cancel();for(final t in timers.values){t.cancel();}history.dispose();super.dispose();}
}
