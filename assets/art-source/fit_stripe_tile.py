"""Select whole repeat periods from generated stripes; preview only until reviewed."""
import json
from pathlib import Path
import numpy as np
from PIL import Image
root=Path(__file__).resolve().parent
source=json.loads((root/'sources'/'asset-PanelStripes.json').read_text())['PanelStripes.png']
im=Image.open(source).convert('RGBA')
arr=np.asarray(im.getchannel('A').resize((512,512),Image.Resampling.LANCZOS),dtype=np.float32)
scores=[]
for side in range(330,512):
    for start in range(0,512-side,2):
        end=start+side-1
        a=arr[start:start+side,start];b=arr[start:start+side,end]
        c=arr[start,start:start+side];d=arr[end,start:start+side]
        score=float(np.abs(a-b).mean()+np.abs(c-d).mean())
        scores.append((score,start,side))
score,start,side=min(scores)
scale=im.width/512
box=[round(start*scale),round(start*scale),round((start+side)*scale),round((start+side)*scale)]
tile=im.crop(box).resize((256,256),Image.Resampling.LANCZOS)
bg=Image.new('RGBA',(768,768),'#2C3268')
for x in range(3):
    for y in range(3):
        bg.alpha_composite(tile,(x*256,y*256))
bg.convert('RGB').save(root/'qa'/'stripe-fit-proposed.jpg',quality=95)
layout={'source':source,'crop':box,'edge_score':score,'operation':'Square crop selecting complete periods of the generated pattern, then resample to delivery size.'}
(root/'qa'/'stripe-fit-proposed.json').write_text(json.dumps(layout,indent=2),encoding='utf-8')
print(json.dumps(layout))
