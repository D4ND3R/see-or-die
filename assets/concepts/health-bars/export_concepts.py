"""Size concept cutouts and build a labelled comparison without redrawing the art."""
from pathlib import Path
import json
import math
from PIL import Image, ImageDraw, ImageFont, PngImagePlugin
root=Path(__file__).resolve().parent
items=json.loads((root/'prompts.json').read_text(encoding='utf-8'))
sources=json.loads((root/'sources.json').read_text(encoding='utf-8'))
meta=PngImagePlugin.PngInfo();meta.add(b'sRGB',b'\x00')
report=[]
for item in items:
    if item['name'] not in sources: continue
    im=Image.open(sources[item['name']]).convert('RGBA')
    assert im.getchannel('A').getextrema()[0]==0
    # Ignore near-invisible generator specks when fitting the concept to its canvas.
    bbox=im.getchannel('A').point(lambda value:255 if value>=16 else 0).getbbox()
    art=im.crop(bbox)
    ratio=min(900/art.width,224/art.height)
    art=art.resize((round(art.width*ratio),round(art.height*ratio)),Image.Resampling.LANCZOS)
    dest=Image.new('RGBA',(1024,256),(0,0,0,0))
    dest.alpha_composite(art,((1024-art.width)//2,(256-art.height)//2))
    dest.save(root/item['name'],pnginfo=meta,optimize=True)
    report.append({'name':item['name'],'size':list(dest.size),'alpha':list(dest.getchannel('A').getextrema()),'bbox':list(dest.getchannel('A').getbbox())})
sheet=Image.new('RGB',(1100,len(report)*285+40),'#2C3268')
draw=ImageDraw.Draw(sheet)
font=ImageFont.truetype('C:/Windows/Fonts/arialbd.ttf',27)
small=ImageFont.truetype('C:/Windows/Fonts/arial.ttf',19)
for n,item in enumerate(items):
    path=root/item['name']
    if not path.exists():continue
    y=20+n*285
    draw.text((35,y),item['label'],font=font,fill='#FFF6E1')
    draw.text((35,y+37),item['description'],font=small,fill='#A0AAD7')
    art=Image.open(path)
    art.thumbnail((1024,205),Image.Resampling.LANCZOS)
    sheet.paste(art,((1100-art.width)//2,y+74),art)
sheet.save(root/'Comparativa.png',pnginfo=meta,optimize=True)
(root/'check.json').write_text(json.dumps(report,indent=2),encoding='utf-8')
print(json.dumps({'exported':len(report),'folder':str(root),'comparison':str(root/'Comparativa.png')}))
