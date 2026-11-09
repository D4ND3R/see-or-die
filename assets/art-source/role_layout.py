"""Measure face anchors for consistent portrait scale; only exports layout metadata."""
import json
from collections import deque
from PIL import Image, ImageDraw, ImageFont
from export_assets import ROOT

items=[i for i in json.loads((ROOT/'catalog.json').read_text(encoding='utf-8')) if i['group']=='C']
anchors={}
debug=Image.new('RGB',(5*224,3*250),'#2C3268')
font=ImageFont.truetype('C:/Windows/Fonts/arial.ttf',12)
for index,item in enumerate(items):
    original=Image.open(item['source']).convert('RGBA')
    im=original.resize((256,256))
    pixels=list(im.getdata())
    mask=[]
    for r,g,b,a in pixels:
        if item['name']=='RoleInfected.png':
            mask.append(a>128 and r>155 and g>165 and b>120 and r/g>.69)
        else:
            mask.append(a>128 and r>155 and g>115 and b<205 and r>g*.95 and g>b*1.06)
    candidates=[]
    for start in range(256*256):
        if not mask[start]: continue
        mask[start]=False
        queue=deque([start]);points=[]
        while queue:
            p=queue.popleft();x=p%256;y=p//256;points.append((x,y))
            for nx,ny in ((x-1,y),(x+1,y),(x,y-1),(x,y+1)):
                if 0<=nx<256 and 0<=ny<256:
                    q=ny*256+nx
                    if mask[q]:mask[q]=False;queue.append(q)
        if len(points)<300: continue
        cx=sum(p[0] for p in points)/len(points)/256
        cy=sum(p[1] for p in points)/len(points)/256
        if .30<cx<.70 and .25<cy<.65:
            candidates.append((len(points)*(1-abs(cx-.5)),points))
    if not candidates: raise ValueError(item['name'])
    points=max(candidates,key=lambda v:v[0])[1]
    box=(min(x for x,y in points),min(y for x,y in points),max(x for x,y in points)+1,max(y for x,y in points)+1)
    sx,sy=original.width/256,original.height/256
    box=[box[0]*sx,box[1]*sy,box[2]*sx,box[3]*sy]
    anchors[item['name']]={'faceBox':box,'sourceSize':list(original.size)}
    thumb=original.copy();thumb.thumbnail((210,210))
    cx=index%5*224;cy=index//5*250
    debug.paste(thumb,(cx+(224-thumb.width)//2,cy),thumb)
    draw=ImageDraw.Draw(debug)
    k=thumb.width/original.width
    ox=cx+(224-thumb.width)//2
    draw.rectangle((ox+box[0]*k,cy+box[1]*k,ox+box[2]*k,cy+box[3]*k),outline='#FF00FF',width=2)
    draw.text((cx+4,cy+220),item['name'],fill='white',font=font)
(ROOT/'qa'/'role-anchors.json').write_text(json.dumps(anchors,indent=2),encoding='utf-8')
debug.save(ROOT/'qa'/'role-anchors.jpg',quality=94)
print(json.dumps({k:v['faceBox'] for k,v in anchors.items()},indent=2))

geometry=[]
for item in items:
    im=Image.open(item['source']).convert('RGBA')
    geometry.append((im.getchannel('A').getbbox(), anchors[item['name']]['faceBox']))

def limit_at(chin):
    limit=400
    for box,face in geometry:
        width=face[2]-face[0];cx=(face[0]+face[2])/2;bottom=face[3]
        limits=((449/(cx-box[0])),(449/(box[2]-cx)),((chin-63)/(bottom-box[1])),((961-chin)/(box[3]-bottom)))
        limit=min(limit,min(limits)*width)
    return limit

chin=max(range(380,651),key=limit_at)
face_width=limit_at(chin)*.98
layout={}
aligned=Image.new('RGB',(5*224,3*250),'#2C3268')
for index,item in enumerate(items):
    im=Image.open(item['source']).convert('RGBA')
    box=im.getchannel('A').getbbox();face=anchors[item['name']]['faceBox']
    scale=face_width/(face[2]-face[0])
    x=round(512-((face[0]+face[2])/2-box[0])*scale)
    y=round(chin-(face[3]-box[1])*scale)
    w=round((box[2]-box[0])*scale);h=round((box[3]-box[1])*scale)
    canvas=Image.new('RGBA',(1024,1024))
    canvas.alpha_composite(im.crop(box).resize((w,h),Image.Resampling.LANCZOS),(x,y))
    canvas.thumbnail((210,210))
    ox=index%5*224;oy=index//5*250
    aligned.paste(canvas,(ox+7,oy),canvas)
    ImageDraw.Draw(aligned).text((ox+4,oy+220),item['name'],fill='white',font=font)
    layout[item['name']]={'crop':list(box),'size':[w,h],'position':[x,y]}
aligned.save(ROOT/'qa'/'C-aligned.jpg',quality=94)
(ROOT/'qa'/'role-layout-proposed.json').write_text(json.dumps(layout,indent=2),encoding='utf-8')
print(json.dumps({'chin_y':chin,'face_width':face_width}))
