import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'search_page.dart';

class RoutePlanner extends StatefulWidget {
  final SelectedDestination destination;
  const RoutePlanner({super.key,required this.destination});
  @override State<RoutePlanner> createState()=>_RoutePlannerState();
}
class _RoutePlannerState extends State<RoutePlanner> {
  static const nav=MethodChannel('ridepilot/native_navigation');
  final List<SelectedDestination> stops=[];
  late SelectedDestination destination;
  bool starting=false;
  @override void initState(){super.initState();destination=widget.destination;}
  Future<void> select({bool finalDestination=false,bool fuel=false})async{
    final picked=await Navigator.push<SelectedDestination>(context,MaterialPageRoute(builder:(_)=>DestinationSearchPage(initialQuery:fuel?'petrol pump near me':'')));
    if(picked==null||!mounted)return;
    setState((){if(finalDestination){destination=picked;}else{stops.add(picked);}});
  }
  Future<void> start()async{
    if(starting)return;
    setState(()=>starting=true);
    try{await nav.invokeMethod('open',{'title':destination.name,'latitude':destination.latitude,'longitude':destination.longitude,
      'stops':stops.map((p)=>{'name':p.name,'latitude':p.latitude,'longitude':p.longitude}).toList()});
    }catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('Could not open navigation: $e')));}
    finally{if(mounted)setState(()=>starting=false);}
  }
  Widget placeRow(IconData icon,String label,{VoidCallback? onTap,VoidCallback? onRemove})=>Padding(
    padding:const EdgeInsets.only(bottom:9),child:Row(children:[Icon(icon,color:const Color(0xFF60D5C6)),const SizedBox(width:12),
    Expanded(child:InkWell(onTap:onTap,child:Container(padding:const EdgeInsets.symmetric(horizontal:15,vertical:16),
      decoration:BoxDecoration(color:const Color(0xFF20394C),borderRadius:BorderRadius.circular(15),border:Border.all(color:Colors.white24)),
      child:Text(label,maxLines:2,overflow:TextOverflow.ellipsis,style:const TextStyle(fontSize:15))))),
    if(onRemove!=null)IconButton(tooltip:'Remove stop',onPressed:onRemove,icon:const Icon(Icons.close,color:Colors.redAccent)),
  ]));
  @override Widget build(BuildContext context)=>Scaffold(backgroundColor:const Color(0xFF091B2B),
    appBar:AppBar(title:const Text('Plan your route'),backgroundColor:const Color(0xFF091B2B)),
    body:SafeArea(child:Column(children:[Expanded(child:ListView(padding:const EdgeInsets.all(16),children:[
      placeRow(Icons.radio_button_checked,'Your location'),
      for(var i=0;i<stops.length;i++)placeRow(Icons.place_outlined,stops[i].name,onTap:()=>select(),onRemove:(){setState(()=>stops.removeAt(i));}),
      placeRow(Icons.location_on,destination.name,onTap:()=>select(finalDestination:true)),
      placeRow(Icons.add_circle_outline,'Add destination',onTap:()=>select()),
      const SizedBox(height:12),
      OutlinedButton.icon(onPressed:()=>select(fuel:true),icon:const Icon(Icons.local_gas_station),label:const Text('Find fuel station and add stop')),
      const SizedBox(height:12),const Text('Stops are visited in the order shown. Fuel results use Google Places search.',style:TextStyle(color:Colors.white60)),
    ])),Padding(padding:const EdgeInsets.all(16),child:SizedBox(width:double.infinity,child:FilledButton.icon(
      onPressed:starting?null:start,icon:const Icon(Icons.navigation),label:Text(starting?'Opening route...':'Start navigation'))))])));
}
