"""Preview opposite-edge continuity; these previews do not alter delivered textures."""
from pathlib import Path
import json
from PIL import Image, ImageChops, ImageStat, ImageDraw, ImageFont
root=Path(__file__).resolve().parent
out=root.parent/'images'/'nuevos'
sheet=Image.new('RGB',(1536,560),'#2C3268')
draw=ImageDraw.Draw(sheet)
font=ImageFont.truetype('C:/Windows/Fonts/arial.ttf',18)
metrics=[]
for col,name in enumerate(('PanelStripes.png','FloorLobby.png','PodiumTexture.png')):
    im=Image.open(out/name).convert('RGBA')
    tile=im.resize((256,256),Image.Resampling.LANCZOS)
    for y in range(2):
        for x in range(2):
            sheet.paste(tile,(col*512+x*256,y*256),tile)
    draw.text((col*512+12,526),name,fill='white',font=font)
    bg=Image.new('RGBA',im.size,'#2C3268'); bg.alpha_composite(im)
    rgb=bg.convert('RGB'); w,h=rgb.size
    opposite_x=ImageChops.difference(rgb.crop((0,0,1,h)),rgb.crop((w-1,0,w,h)))
    opposite_y=ImageChops.difference(rgb.crop((0,0,w,1)),rgb.crop((0,h-1,w,h)))
    metrics.append({'name':name,'edge_difference_horizontal':sum(ImageStat.Stat(opposite_x).mean)/3,'edge_difference_vertical':sum(ImageStat.Stat(opposite_y).mean)/3})
sheet.save(root/'qa'/'tile-repeats.jpg',quality=95)
(root/'qa'/'tile-edges.json').write_text(json.dumps(metrics,indent=2),encoding='utf-8')
print(json.dumps(metrics))
