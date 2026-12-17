from pathlib import Path
from urllib.request import urlopen
import cairosvg
out=Path('android/app/src/main/res/drawable-nodpi');out.mkdir(parents=True,exist_ok=True)
for slug,color in [('whatsapp','#25D366'),('instagram','#E4405F')]:
    url=f'https://cdn.jsdelivr.net/npm/simple-icons@16/icons/{slug}.svg'
    data=urlopen(url,timeout=25).read().decode('utf-8')
    if '<svg' not in data or '<path' not in data:raise RuntimeError('Invalid icon from '+url)
    data=data.replace('<svg ',f'<svg fill="{color}" ',1)
    cairosvg.svg2png(bytestring=data.encode(),write_to=str(out/f'ridepilot_{slug}.png'),output_width=96,output_height=96)
    print('Created',slug)
