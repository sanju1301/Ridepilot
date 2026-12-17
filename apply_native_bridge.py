from pathlib import Path
p=Path('native/MainActivity.kt')
if not p.exists(): raise SystemExit('Run from repository root; native/MainActivity.kt not found')
s=p.read_text()
old='startActivity(Intent(this,NativeNavigationActivity::class.java).putExtra("lat",lat).putExtra("lng",lng).putExtra("title",call.argument<String>("title")?:"Destination"))'
if 'stop_coords' in s: print('Bridge already present')
elif old not in s: raise SystemExit('Existing open handler differs; review native/MainActivity_route_patch.txt before editing')
else:
 new='''val rows=call.argument<List<Map<String,Any>>>("stops")?:emptyList()
     val names=ArrayList<String>();val coords=ArrayList<Double>()
     for(row in rows){val a=(row["latitude"] as? Number)?.toDouble();val b=(row["longitude"] as? Number)?.toDouble()
      if(a!=null&&b!=null&&a in -90.0..90.0&&b in -180.0..180.0){names.add(row["name"] as? String?:"Stop");coords.add(a);coords.add(b)}}
     startActivity(Intent(this,NativeNavigationActivity::class.java).putExtra("lat",lat).putExtra("lng",lng).putExtra("title",call.argument<String>("title")?:"Destination").putStringArrayListExtra("stop_names",names).putExtra("stop_coords",coords.toDoubleArray()))'''
 p.write_text(s.replace(old,new,1));print('Applied stop bridge')
