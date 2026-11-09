"""Export original generated artwork to the delivery sizes and verify PNG metadata."""
import argparse
import json
import math
from pathlib import Path
from PIL import Image, ImageOps, ImageDraw, ImageFont, PngImagePlugin

ROOT = Path(__file__).resolve().parent
OUT = ROOT.parent / 'images' / 'nuevos'
RESAMPLE = Image.Resampling.LANCZOS

def export_asset(item):
    source = Path(item['source'])
    if not source.exists():
        return {'name': item['name'], 'status': 'missing-source'}
    im = Image.open(source).convert('RGBA')
    size = (item['width'], item['height'])
    if item['transparent']:
        alpha = im.getchannel('A')
        if alpha.getextrema()[0] == 255:
            return {'name': item['name'], 'status': 'missing-alpha'}
        bbox = alpha.getbbox()
        if not bbox:
            return {'name': item['name'], 'status': 'empty'}
        visible = im.crop(bbox)
        inner = (size[0]-2*math.ceil(size[0]*.06), size[1]-2*math.ceil(size[1]*.06))
        visible.thumbnail(inner, RESAMPLE)
        # Permit proportional downscaling or upscaling to keep each family's visual size consistent.
        ratio = min(inner[0] / (bbox[2]-bbox[0]), inner[1] / (bbox[3]-bbox[1]))
        visible = im.crop(bbox).resize((max(1,round((bbox[2]-bbox[0])*ratio)),max(1,round((bbox[3]-bbox[1])*ratio))), RESAMPLE)
        final = Image.new('RGBA', size, (0,0,0,0))
        final.alpha_composite(visible, ((size[0]-visible.width)//2, (size[1]-visible.height)//2))
    else:
        final = ImageOps.fit(im, size, method=RESAMPLE, centering=(.5,.5))
        if final.getchannel('A').getextrema()[0] != 255:
            bg = Image.new('RGBA',size,'#2C3268')
            bg.alpha_composite(final)
            final = bg
    OUT.mkdir(parents=True,exist_ok=True)
    if item['name']=='PanelStripes.png':
        # Fit a whole number of the generated stripe periods before resampling.
        tile_layout_path=ROOT/'stripe-layout.json'
        if tile_layout_path.exists():
            tile_layout=json.loads(tile_layout_path.read_text(encoding='utf-8'))
            final=im.crop(tuple(tile_layout['crop'])).resize(size,RESAMPLE)
        else:
            final=im.resize(size,RESAMPLE)
    layout_path=ROOT/'role-layout.json'
    if item['group']=='C' and layout_path.exists():
        layout=json.loads(layout_path.read_text(encoding='utf-8'))[item['name']]
        final=Image.new('RGBA',size,(0,0,0,0))
        portrait=im.crop(tuple(layout['crop'])).resize(tuple(layout['size']),RESAMPLE)
        final.alpha_composite(portrait,tuple(layout['position']))
    dest = OUT / item['name']
    pnginfo=PngImagePlugin.PngInfo()
    pnginfo.add(b'sRGB', b'\x00')
    final.save(dest, 'PNG', optimize=True, pnginfo=pnginfo, icc_profile=None)
    bbox = final.getchannel('A').getbbox()
    margin = min(bbox[0]/size[0],bbox[1]/size[1],(size[0]-bbox[2])/size[0],(size[1]-bbox[3])/size[1]) if item['transparent'] else None
    return {'name':item['name'], 'status':'ok', 'size':list(final.size), 'mode':final.mode, 'alpha_extrema':list(final.getchannel('A').getextrema()), 'margin':margin}

def contact_sheets(items):
    groups = sorted(set(i['group'] for i in items))
    sheets = []
    font = ImageFont.truetype('C:/Windows/Fonts/arial.ttf',14)
    for group in groups:
        files = [i for i in items if i['group']==group and (OUT/i['name']).exists()]
        if not files: continue
        cols = 5
        w,h = 224,220
        sheet=Image.new('RGB',(cols*w,((len(files)+cols-1)//cols)*h),'#2C3268')
        draw=ImageDraw.Draw(sheet)
        for index,item in enumerate(files):
            x=(index%cols)*w; y=(index//cols)*h
            im=Image.open(OUT/item['name']).convert('RGBA')
            im.thumbnail((w-24,h-42),RESAMPLE)
            sheet.paste(im,(x+(w-im.width)//2,y+(h-36-im.height)//2),im)
            draw.text((x+8,y+h-27),item['name'],fill='#EBF0FF',font=font)
        target=ROOT/'qa'/f'{group}.jpg'
        target.parent.mkdir(parents=True,exist_ok=True)
        sheet.save(target,quality=92)
        sheets.append(str(target))
    return sheets

if __name__=='__main__':
    parser=argparse.ArgumentParser()
    parser.add_argument('--name')
    parser.add_argument('--source')
    parser.add_argument('--roles',action='store_true')
    options=parser.parse_args()
    items=json.loads((ROOT/'catalog.json').read_text(encoding='utf-8'))
    sources={}
    for source_map in sorted((ROOT/'sources').glob('*.json')):
        sources.update(json.loads(source_map.read_text(encoding='utf-8')))
    for item in items:
        if item['name'] in sources:
            item['source']=sources[item['name']]
    if options.roles:
        items=[i for i in items if i['group']=='C']
    if options.name:
        item=next(i for i in items if i['name']==options.name)
        item['source']=options.source
        (ROOT/'sources').mkdir(exist_ok=True)
        (ROOT/'sources'/('asset-'+Path(options.name).stem+'.json')).write_text(json.dumps({options.name:options.source}),encoding='utf-8')
        print(json.dumps(export_asset(item)))
        raise SystemExit(0)
    report=[export_asset(i) for i in items if i.get('source')]
    (ROOT/'qa'/'report.json').write_text(json.dumps(report,indent=2),encoding='utf-8')
    print(json.dumps({'exported':sum(i['status']=='ok' for i in report),'issues':[i for i in report if i['status']!='ok'],'sheets':contact_sheets(items)},indent=2))
