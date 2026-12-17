import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

class SelectedDestination {
 const SelectedDestination(this.name,this.latitude,this.longitude,{this.placeId=''});
 final String name;
 final double latitude,longitude;
 final String placeId;
 String get coordinates => '$latitude,$longitude';
}

class DestinationSearchPage extends StatefulWidget {
 const DestinationSearchPage({super.key,this.initialQuery=''});
 final String initialQuery;
 @override State<DestinationSearchPage> createState()=>_DestinationSearchPageState();
}
class _DestinationSearchPageState extends State<DestinationSearchPage> {
 static const places=MethodChannel('ridepilot/places');
 final text=TextEditingController();
 final focus=FocusNode();
 Timer? debounce;
 int requestId=0;
 bool loading=false;
 String error='';
 List<Map<String,String>> predictions=[];
 List<Map<String,String>> recent=[];
 @override void initState(){super.initState();_loadRecent();if(widget.initialQuery.isNotEmpty){text.text=widget.initialQuery;_type(widget.initialQuery);}WidgetsBinding.instance.addPostFrameCallback((_){if(mounted)focus.requestFocus();});}
 Future<void> _loadRecent()async{final p=await SharedPreferences.getInstance();final rows=p.getStringList('ridepilot_recent')??[];if(!mounted)return;setState(()=>recent=rows.map((line){final parts=line.split('\t');return parts.length==4?{'name':parts[0],'lat':parts[1],'lng':parts[2],'id':parts[3]}:<String,String>{};}).where((e)=>e.isNotEmpty).toList());}
 Future<void> _save(SelectedDestination dest)async{final p=await SharedPreferences.getInstance();final row='${dest.name.replaceAll('\t',' ')}\t${dest.latitude}\t${dest.longitude}\t${dest.placeId}';final rows=p.getStringList('ridepilot_recent')??[];rows.removeWhere((r)=>r==row);rows.insert(0,row);if(rows.length>10)rows.removeRange(10,rows.length);await p.setStringList('ridepilot_recent',rows);}
 void _type(String query){debounce?.cancel();final seq=++requestId;if(query.trim().length<2){setState((){predictions=[];error='';loading=false;});return;}setState(()=>loading=true);debounce=Timer(const Duration(milliseconds:350),()async{try{final results=await places.invokeMethod<List<dynamic>>('autocomplete',{'query':query.trim()});if(!mounted||seq!=requestId)return;setState((){predictions=(results??[]).whereType<Map>().map((m)=>{'id':'${m['id']}','name':'${m['name']}','description':'${m['description']}'}).toList();loading=false;error='';});}catch(e){if(mounted&&seq==requestId)setState((){error='Search unavailable: $e';loading=false;});}});}
 Future<void> _choose(Map<String,String> row)async{setState(()=>loading=true);try{final data=await places.invokeMethod<Map<dynamic,dynamic>>('resolve',{'id':row['id']});if(data==null)throw StateError('No place details');final lat=(data['latitude'] as num).toDouble(),lng=(data['longitude'] as num).toDouble();final selected=SelectedDestination('${data['name']}',lat,lng,placeId:'${data['id']}');await _save(selected);if(mounted)Navigator.pop(context,selected);}catch(e){if(mounted)setState(()=>error='Could not load location: $e');}finally{if(mounted)setState(()=>loading=false);}}
 Future<void> _chooseRecent(Map<String,String> r)async{final lat=double.tryParse(r['lat']??''),lng=double.tryParse(r['lng']??'');if(lat==null||lng==null)return;final dest=SelectedDestination(r['name']??'Destination',lat,lng,placeId:r['id']??'');await _save(dest);if(mounted)Navigator.pop(context,dest);}
 @override Widget build(BuildContext context)=>Scaffold(backgroundColor:const Color(0xFF0A1726),appBar:AppBar(backgroundColor:const Color(0xFF0A1726),leading:IconButton(icon:const Icon(Icons.arrow_back),onPressed:()=>Navigator.pop(context)),title:TextField(controller:text,focusNode:focus,onChanged:_type,decoration:InputDecoration(hintText:'Search places or addresses',border:InputBorder.none,suffixIcon:IconButton(icon:const Icon(Icons.clear),onPressed:(){text.clear();_type('');})),textInputAction:TextInputAction.search)),body:ListView(children:[if(loading)const LinearProgressIndicator(minHeight:2),if(error.isNotEmpty)Padding(padding:const EdgeInsets.all(16),child:Text(error,style:const TextStyle(color:Colors.orangeAccent))),if(text.text.trim().length<2)...[const Padding(padding:EdgeInsets.all(16),child:Text('RECENT DESTINATIONS',style:TextStyle(color:Colors.white70,fontWeight:FontWeight.bold))),if(recent.isEmpty)const ListTile(title:Text('No recent destinations yet')),for(final r in recent)ListTile(leading:const Icon(Icons.history),title:Text(r['name']??''),subtitle:Text('${r['lat']}, ${r['lng']}'),onTap:()=>_chooseRecent(r))]else...[if(!loading&&predictions.isEmpty&&error.isEmpty)const ListTile(title:Text('No suggestions found')),for(final row in predictions)ListTile(leading:const Icon(Icons.place_outlined,color:Color(0xFF67B7FF)),title:Text(row['name']??''),subtitle:Text(row['description']??'',maxLines:2,overflow:TextOverflow.ellipsis),onTap:()=>_choose(row))]]));
 @override void dispose(){debounce?.cancel();text.dispose();focus.dispose();super.dispose();}
}
