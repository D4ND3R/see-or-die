"""Check delivery requirements and render review sheets without changing any assets."""
import json
import math
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont
from export_assets import ROOT, OUT, contact_sheets

items=json.loads((ROOT/'catalog.json').read_text(encoding='utf-8'))
missing=[]
issues=[]
records=[]
for item in items:
    path=OUT/item['name']
    if not path.exists():
        missing.append(item['name'])
        continue
    with Image.open(path) as im:
        notes=[]
        if im.mode!='RGBA': notes.append('not-RGBA')
        if im.size!=(item['width'],item['height']): notes.append('wrong-size')
        if im.info.get('srgb')!=0: notes.append('missing-sRGB')
        if im.info.get('icc_profile'): notes.append('unexpected-ICC')
        alpha=im.convert('RGBA').getchannel('A')
        extremes=alpha.getextrema()
        bbox=alpha.getbbox()
        margin=None
        if item['transparent']:
            if extremes[0]!=0: notes.append('missing-transparent-background')
            if not bbox: notes.append('empty-image')
            elif item['name']!='PanelStripes.png':
                w,h=im.size
                margin=min(bbox[0]/w,bbox[1]/h,(w-bbox[2])/w,(h-bbox[3])/h)
                if margin<.06: notes.append('margin-under-six-percent')
        elif extremes[0]!=255:
            notes.append('not-opaque')
        record={'name':item['name'],'size':list(im.size),'mode':im.mode,'margin':margin,'issues':notes}
        records.append(record)
        if notes: issues.append(record)

qa=ROOT/'qa'
qa.mkdir(exist_ok=True)
font=ImageFont.truetype('C:/Windows/Fonts/arial.ttf',11)
icon_items=[i for i in items if i['width']==i['height'] and (OUT/i['name']).exists() and i['group'] not in ['A','B','C','L']]
cols=8;cell_w=160;cell_h=90
sheet=Image.new('RGB',(cols*cell_w,max(1,math.ceil(len(icon_items)/cols))*cell_h),'#2C3268')
draw=ImageDraw.Draw(sheet)
for n,item in enumerate(icon_items):
    x=n%cols*cell_w;y=n//cols*cell_h
    icon=Image.open(OUT/item['name']).convert('RGBA').resize((48,48),Image.Resampling.LANCZOS)
    sheet.paste(icon,(x+(cell_w-48)//2,y+4),icon)
    label=item['name'].removesuffix('.png')
    draw.text((x+4,y+60),label,fill='#EBF0FF',font=font)
sheet.save(qa/'icons-at-48px.jpg',quality=94)

report={'expected':len(items),'present':len(records),'missing':missing,'issues':issues,'records':records}
(qa/'delivery-check.json').write_text(json.dumps(report,indent=2),encoding='utf-8')
print(json.dumps({'expected':len(items),'present':len(records),'missing_count':len(missing),'issues':issues,'review_sheets':contact_sheets(items)},indent=2))
