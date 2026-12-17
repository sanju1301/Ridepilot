from pathlib import Path
p=Path('lib/main.dart')
s=p.read_text()
# Modify the existing code conservatively, rather than rewriting BLE and search.
needle="const Text('Google Maps Navigation',style:TextStyle(fontSize:22,fontWeight:FontWeight.bold))"
s=s.replace(needle,"const Text('Ready to ride',style:TextStyle(fontSize:20,fontWeight:FontWeight.bold))")
s=s.replace("const Text('Choose a destination to open the native Google map inside RidePilot.',textAlign:TextAlign.center,style:TextStyle(color:Colors.white70))", "const Text('Search a destination to preview your route.',textAlign:TextAlign.center,style:TextStyle(color:Colors.white70))")
s=s.replace("const Icon(Icons.map_outlined,size:90,color:Color(0xFF53A5DD))", "const Icon(Icons.two_wheeler,size:56,color:Color(0xFF53A5DD))")
s=s.replace("const SizedBox(height:20)","const SizedBox(height:10)")
s=s.replace("padding:const EdgeInsets.symmetric(vertical:8,horizontal:4)","padding:const EdgeInsets.symmetric(vertical:6,horizontal:4)")
# User attribution in existing settings bottom sheet. Ensure only one instance.
marker="const Text('Choose paired iPhone',style:TextStyle(fontSize:20,fontWeight:FontWeight.bold)),"
if marker in s and 'Developed by Sanjay Kariyanna' not in s:
 s=s.replace(marker,marker+"\n        const Padding(padding:EdgeInsets.symmetric(vertical:6),child:Text('Developed by Sanjay Kariyanna',style:TextStyle(fontSize:12,color:Colors.white70))),")
p.write_text(s)
print('Dashboard patch applied; attribution present:', 'Developed by Sanjay Kariyanna' in s)
