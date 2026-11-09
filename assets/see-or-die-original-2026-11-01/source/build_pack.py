"""Export the all-new SEE OR DIE art, create original UI vectors and 3D weapons.
Only reads this package's prompts and the new image-generation receipts.
"""
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont, ImageOps, PngImagePlugin
import json, math, shutil, hashlib, csv, html, zipfile, xml.etree.ElementTree as ET

ROOT = Path(__file__).resolve().parents[1]
FONT = "C:/Windows/Fonts/arialbd.ttf"
NAVY, TEAL, GOLD, CORAL, VIOLET, CREAM = "#182445","#20D9C2","#FFCC46","#FF6268","#9364FF","#FFF1CF"
CATALOG = []
SVG_TASKS = []
MODEL_SPECS = []

def record(group, key, size, alpha=True, origin="original-vector", **extra):
    item = dict(group=group,key=key,width=size[0],height=size[1],transparent=alpha,
                origin=origin,path=f"png/{group}/{key}.png",**extra)
    CATALOG.append(item)
    return item

def svg(key, body, size=(512,512), alpha=True):
    w,h=size
    source=ROOT/"source"/"vectors"/f"{key}.svg"
    source.parent.mkdir(parents=True,exist_ok=True)
    source.write_text(f'<svg xmlns="http://www.w3.org/2000/svg" width="{w}" height="{h}" viewBox="0 0 {w} {h}"><g stroke="{NAVY}" stroke-width="18" stroke-linejoin="round" stroke-linecap="round">{body}</g></svg>',encoding="utf-8")
    target=ROOT/"png"/"ui"/f"{key}.png"
    target.parent.mkdir(parents=True,exist_ok=True)
    SVG_TASKS.append(dict(source=str(source),target=str(target)))
    record("ui",key,size,alpha)

def path(d, fill=TEAL, stroke=NAVY, sw=18):
    return f'<path d="{d}" fill="{fill}" stroke="{stroke}" stroke-width="{sw}"/>'
def rect(x,y,w,h,r=24,fill=TEAL,sw=18):
    return f'<rect x="{x}" y="{y}" width="{w}" height="{h}" rx="{r}" fill="{fill}" stroke-width="{sw}"/>'
def circle(x,y,r,fill=TEAL,sw=18):
    return f'<circle cx="{x}" cy="{y}" r="{r}" fill="{fill}" stroke-width="{sw}"/>'

def make_ui():
    # Clean stretchable surfaces; text is supplied by the game.
    svg("CardSlate",rect(36,46,440,420,64,NAVY,0)+rect(36,30,440,420,64,"#384B75")+path("M76 105 Q76 65 120 65 H390", "none","#7183A8",12))
    svg("StripSlate",path("M54 32 H970 L940 164 H24 Z","#384B75")+path("M90 58 H918","none","#7183A8",10),(1024,192))
    for key,fill in [("HudHealthFrame","#384B75"),("HudHealthFill",CORAL),("BarTimeFrame","#384B75"),("BarTimeFill",TEAL)]:
        size=(1024,128) if key.startswith("Hud") else (1024,96)
        w,h=size
        # Identical silhouette between each frame/fill pair, leaving outer transparent margin.
        outline=f"M40 14 H1004 L984 {h-14} H20 Z"
        if key.endswith("Frame"):
            body=path(outline,"none",NAVY,24)+path(outline,"none",CREAM,6)
        else:
            body=path(outline,fill,sw=12)
        if key.endswith("Fill"):
            body+=path(f"M48 30 H984","none",CREAM,8)
        svg(key,body,size)
    svg("ClockFace",circle(256,270,216,NAVY,0)+circle(256,250,216,CREAM)+circle(256,250,184,"#E2F4ED",0)+circle(256,250,14,GOLD,0))
    ticks=""
    for i in range(12):
        a=math.radians(i*30-90)
        r1,r2=(157,178) if i%3 else (146,178)
        ticks+=path(f"M{256+r1*math.cos(a):.2f} {250+r1*math.sin(a):.2f} L{256+r2*math.cos(a):.2f} {250+r2*math.sin(a):.2f}","none",NAVY,12 if i%3 else 16)
    svg("ClockTicks",ticks)
    svg("GlyphBack",path("M172 44 L76 128 L172 212 V157 H224 V99 H172 Z",CREAM,sw=14),(256,256))
    svg("IconArrow",path("M256 60 L424 394 L256 326 L88 394 Z",GOLD,sw=22))
    svg("ButtonBack",rect(30,38,452,188,50,NAVY,0)+rect(30,22,452,188,50,CORAL)+path("M290 65 L202 116 L290 167 Z",CREAM,sw=14),(512,256))
    svg("ButtonConfirm",rect(28,42,712,184,48,NAVY,0)+rect(28,24,712,184,48,TEAL)+path("M70 62 H682","none",CREAM,9),(768,256))
    svg("PanelResults",rect(42,56,940,670,64,NAVY,0)+rect(42,34,940,670,64,"#384B75")+rect(68,60,888,618,46,"#26385C",10)+path("M110 94 H914","none","#7183A8",12),(1024,768))
    svg("IconBlindfold",path("M74 174 Q256 108 438 174 L418 320 Q256 368 94 320 Z",VIOLET)+path("M100 202 Q256 152 412 202","none","#C7A8FF",16)+path("M96 290 L48 378 L118 342 M416 290 L464 378 L394 342",CORAL))
    svg("IconCamera",rect(64,150,384,252,48,TEAL)+path("M158 150 L183 104 H322 L348 150 Z",GOLD)+circle(256,272,85,NAVY)+circle(256,272,53,VIOLET)+circle(236,252,16,CREAM,0)+rect(368,180,38,25,9,CORAL,0))
    svg("IconVision",path("M48 256 Q256 34 464 256 Q256 478 48 256 Z",CREAM)+circle(256,256,98,TEAL)+circle(256,256,47,NAVY,0)+circle(229,225,18,CREAM,0))
    svg("IconSonar",circle(256,256,190,"#26385C")+circle(256,256,136,"none",12)+circle(256,256,76,"none",12)+path("M256 256 L372 110 L416 210 Z",TEAL,TEAL,0)+circle(256,256,21,GOLD,0)+circle(158,309,17,CORAL,0))
    svg("IconShadow",path("M256 70 Q92 96 92 292 V406 L160 364 L211 420 L256 376 L307 420 L358 364 L420 406 V292 Q420 96 256 70 Z",VIOLET)+path("M158 220 L221 240 M354 220 L291 240","none",CREAM,20))
    svg("IconMountains",path("M46 422 L195 100 L284 286 L347 160 L466 422 Z",TEAL)+path("M144 210 L195 100 L249 212 L205 192 L180 228 Z",CREAM)+path("M308 244 L347 160 L390 252 L350 234 Z",GOLD))
    svg("IconBoombox",rect(52,174,408,246,35,TEAL)+path("M156 174 V102 H356 V174","none",GOLD,26)+circle(155,292,67,VIOLET)+circle(357,292,67,CORAL)+circle(155,292,27,NAVY,0)+circle(357,292,27,NAVY,0)+rect(214,202,83,44,8,GOLD,8)+path("M236 318 H276","none",CREAM,16))
    svg("IconPistol",path("M66 176 H400 V264 H278 L248 392 H156 L178 264 H66 Z",TEAL)+rect(84,156,320,42,10,NAVY,0)+path("M184 276 L165 360 H222 L243 276 Z",CORAL)+path("M278 270 V312 H318 V264","none",GOLD,14))

def export_generated():
    prompts=json.loads((ROOT/"source/prompts.json").read_text(encoding="utf-8"))["assets"]
    prompts+=json.loads((ROOT/"source/character-prompts.json").read_text(encoding="utf-8"))
    for item in prompts:
        meta=record(item["group"],item["key"],(item["width"],item["height"]),item["transparent"],"imagegen-built-in")
        raw=ROOT/"source"/"originals"/f'{item["key"]}.png'
        if not raw.exists():
            receipt=ROOT/"source"/"generated"/f'{item["key"]}.json'
            if not receipt.exists():
                meta["status"]="pending-generation"; continue
            source=Path(json.loads(receipt.read_text(encoding="utf-8"))["source"])
            if not source.exists():
                meta["status"]="missing-generated-source"; continue
            raw.parent.mkdir(parents=True,exist_ok=True)
            shutil.copy2(source,raw)
        im=Image.open(raw).convert("RGBA")
        size=(item["width"],item["height"])
        if item["transparent"]:
            if im.getchannel("A").getextrema()[0]==255:
                meta["status"]="missing-transparency"; continue
            box=im.getchannel("A").getbbox()
            if not box:
                meta["status"]="empty-generated-art"; continue
            crop=im.crop(box)
            ratio=min(size[0]*.82/crop.width,size[1]*.82/crop.height)
            crop=crop.resize((round(crop.width*ratio),round(crop.height*ratio)),Image.Resampling.LANCZOS)
            out=Image.new("RGBA",size)
            out.alpha_composite(crop,((size[0]-crop.width)//2,(size[1]-crop.height)//2))
        else:
            out=ImageOps.fit(im,size,Image.Resampling.LANCZOS)
            if out.getchannel("A").getextrema()[0]<255:
                bg=Image.new("RGBA",size,NAVY); bg.alpha_composite(out); out=bg
        target=ROOT/meta["path"]; target.parent.mkdir(parents=True,exist_ok=True)
        info=PngImagePlugin.PngInfo(); info.add(b"sRGB",b"\x00")
        out.save(target,pnginfo=info,optimize=True)
        meta["status"]="ready"
    # Compatibility filenames derived only from the new originals, without old resources.
    aliases={"IconKatana":"WeaponSword","IconStaff":"WeaponStaff","IconMace":"WeaponHammer","IconFists":"WeaponFists"}
    by_key={i["key"]:i for i in CATALOG}
    for alias,key in aliases.items():
        source=by_key[key]
        item=record("ui",alias,(source["width"],source["height"]),True,"new-art-alias",alias_of=key)
        if (ROOT/source["path"]).exists():
            target=ROOT/item["path"];target.parent.mkdir(parents=True,exist_ok=True)
            shutil.copy2(ROOT/source["path"],target)

def rotate(v,angles):
    x,y,z=v
    ax,ay,az=[math.radians(a) for a in angles]
    y,z=y*math.cos(ax)-z*math.sin(ax),y*math.sin(ax)+z*math.cos(ax)
    x,z=x*math.cos(ay)+z*math.sin(ay),-x*math.sin(ay)+z*math.cos(ay)
    x,y=x*math.cos(az)-y*math.sin(az),x*math.sin(az)+y*math.cos(az)
    return x,y,z

def box(name,size,pos,color,rot=(0,0,0),shape="Block"):
    return dict(name=name,size=size,pos=pos,color=color,rot=rot,shape=shape)

def create_model_specs():
    sword=[box("Handle",(.28,1.15,.28),(0,0,0),TEAL),box("Pommel",(.48,.34,.42),(0,-.73,0),CORAL),
           box("Guard",(1.7,.25,.4),(0,.68,0),GOLD),box("Blade",(.66,2.7,.16),(0,2.15,0),"#A9E9F4"),
           box("BladePointLeft",(.16,.65,.33),(-.165,3.82,0),"#A9E9F4",(0,90,0),shape="Wedge"),
           box("BladePointRight",(.16,.65,.33),(.165,3.82,0),"#A9E9F4",(0,-90,0),shape="Wedge"),
           box("BladeRidge",(.16,2.55,.08),(0,2.15,-.11),CREAM)]
    for y in [-.4,-.13,.14,.41]: sword.append(box("GripBand",(.31,.09,.31),(0,y,0),NAVY))
    staff=[box("Handle",(.26,1.2,.26),(0,0,0),TEAL),box("Shaft",(.22,5.2,.22),(0,.5,0),NAVY),
           box("LowerCap",(.36,.25,.36),(0,-2.2,0),GOLD),box("UpperCap",(.46,.3,.46),(0,3.12,0),GOLD),
           box("CrystalLeft",(.38,.68,.32),(-.16,3.6,0),CORAL,(0,90,0),shape="Wedge"),
           box("CrystalRight",(.38,.68,.32),(.16,3.6,0),GOLD,(0,-90,0),shape="Wedge")]
    for y in [-.52,-.26,0,.26,.52]: staff.append(box("GripRing",(.3,.08,.3),(0,y,0),GOLD))
    hammer=[box("Handle",(.32,2.5,.32),(0,.45,0),NAVY),box("Pommel",(.48,.3,.48),(0,-.94,0),GOLD),
            box("Head",(2.8,1.3,1.05),(0,2.25,0),TEAL),
            box("LeftCap",(.25,1.48,1.2),(-1.5,2.25,0),GOLD),
            box("RightCap",(.25,1.48,1.2),(1.5,2.25,0),GOLD),
            box("Face",(.95,.65,.13),(0,2.25,-.59),CORAL),
            box("HeadBand",(.38,1.4,1.12),(0,2.25,0),NAVY)]
    for y in [-.6,-.3,0,.3,.6]: hammer.append(box("GripWrap",(.37,.13,.37),(0,y,0),CORAL))
    shotgun=[box("Handle",(.35,1.05,.5),(0,0,0),NAVY,(15,0,0)),
             box("Receiver",(.85,.68,1.25),(0,.65,-.15),TEAL),
             box("Stock",(.72,.62,1.25),(0,.58,.99),CORAL,(10,0,0)),
             box("Butt",(.88,.85,.22),(0,.48,1.63),NAVY),
             box("LeftBarrel",(.36,.36,2.3),(-.24,.84,-1.75),NAVY,shape="Cylinder"),
             box("RightBarrel",(.36,.36,2.3),(.24,.84,-1.75),NAVY,shape="Cylinder"),
             box("LeftMuzzleRing",(.47,.47,.22),(-.24,.84,-2.83),GOLD,shape="Cylinder"),
             box("RightMuzzleRing",(.47,.47,.22),(.24,.84,-2.83),GOLD,shape="Cylinder"),
             box("LeftMuzzleOpening",(.31,.31,.025),(-.24,.84,-2.955),NAVY,shape="Cylinder"),
             box("RightMuzzleOpening",(.31,.31,.025),(.24,.84,-2.955),NAVY,shape="Cylinder"),
             box("Pump",(.88,.5,.65),(0,.4,-1.45),CORAL),
             box("Sight",(.12,.18,.2),(0,1.08,-2.47),GOLD),
             box("TriggerGuard",(.16,.34,.44),(0,.04,-.57),GOLD)]
    rpg=[box("Handle",(.34,1.0,.4),(0,0,0),NAVY),box("Tube",(1.0,1.0,3.8),(0,.95,-.3),TEAL,shape="Cylinder"),
         box("RearRing",(1.25,1.25,.3),(0,.95,1.6),GOLD,shape="Cylinder"),box("Muzzle",(1.35,1.35,.35),(0,.95,-2.24),GOLD,shape="Cylinder"),
         box("MuzzleDark",(.95,.95,.04),(0,.95,-2.44),NAVY,shape="Cylinder"),box("RocketTip",(.6,.6,.8),(0,.95,-2.82),CORAL,(90,0,0),shape="Wedge"),
         box("Sight",(.15,.6,.2),(0,1.62,-.5),NAVY),box("Scope",(.42,.42,.8),(0,1.94,-.55),VIOLET)]
    return [("Sword","Espada",sword),("Staff","Baston",staff),("Hammer","Martillo",hammer),("Shotgun","Shotgun",shotgun),("RPG","RPG",rpg)]

def hexrgb(c): return tuple(int(c[i:i+2],16)/255 for i in (1,3,5))

def component_geometry(p):
    sx,sy,sz=[a/2 for a in p["size"]]
    if p["shape"]=="Cylinder":
        n=16
        vertices=[(sx*math.cos(2*math.pi*i/n),sy*math.sin(2*math.pi*i/n),z) for z in (-sz,sz) for i in range(n)]
        faces=[tuple(reversed(range(n))),tuple(range(n,2*n))]
        faces += [(i,(i+1)%n,(i+1)%n+n,i+n) for i in range(n)]
    elif p["shape"]=="Wedge":
        vertices=[(-sx,-sy,-sz),(sx,-sy,-sz),(-sx,-sy,sz),(sx,-sy,sz),(-sx,sy,sz),(sx,sy,sz)]
        faces=[(0,1,3,2),(2,3,5,4),(0,2,4),(1,5,3),(0,4,5,1)]
    else:
        # A narrow bevel creates a real low-poly chamfer on every edge.
        b=min(sx,sy,sz)*.18
        signs=[(-1,-1), (1,-1),(1,1),(-1,1)]
        vertices=[]
        # 8-point chamfered cross-section, with the top/bottom inset.
        ring=[(-sx+b,-sz),(sx-b,-sz),(sx,-sz+b),(sx,sz-b),(sx-b,sz),(-sx+b,sz),(-sx,sz-b),(-sx,-sz+b)]
        for y in [-sy,-sy+b,sy-b,sy]:
            shrink=b if abs(y)==sy else 0
            vertices += [(x-math.copysign(shrink,x),y,z-math.copysign(shrink,z)) for x,z in ring]
        faces=[tuple(reversed(range(8))),tuple(range(24,32))]
        for j in range(3):
            for i in range(8): faces.append((j*8+i,j*8+(i+1)%8,(j+1)*8+(i+1)%8,(j+1)*8+i))
    verts=[]
    for v in vertices:
        r=rotate(v,p["rot"]); verts.append(tuple(r[i]+p["pos"][i] for i in range(3)))
    return verts,faces

def write_obj(name,parts):
    directory=ROOT/"models"/"obj";directory.mkdir(parents=True,exist_ok=True)
    colors=list(dict.fromkeys(p["color"] for p in parts))
    mats={c:"color_"+c[1:] for c in colors}
    mtl=[]
    for c in colors:
        r,g,b=hexrgb(c);mtl+=["newmtl "+mats[c],f"Kd {r:.5f} {g:.5f} {b:.5f}","Ka 0.1 0.1 0.1","Ks 0.05 0.05 0.05","Ns 12",""]
    (directory/f"{name}.mtl").write_text("\n".join(mtl),encoding="utf-8")
    lines=[f"# Original SEE OR DIE cartoon {name}",f"mtllib {name}.mtl"]
    offset=1
    for n,p in enumerate(parts):
        verts,faces=component_geometry(p)
        lines += [f"o {p['name']}_{n}",f"usemtl {mats[p['color']]}"]
        lines += ["v "+" ".join(f"{a:.6f}" for a in v) for v in verts]
        for f in faces:
            # Triangulate for portable import.
            for j in range(1,len(f)-1): lines.append("f "+" ".join(str(offset+i) for i in (f[0],f[j],f[j+1])))
        offset+=len(verts)
    (directory/f"{name}.obj").write_text("\n".join(lines),encoding="utf-8")

def xml_property(parent,typ,name,value):
    e=ET.SubElement(parent,typ,{"name":name}); e.text=str(value); return e

def xml_vector(parent,name,values):
    e=ET.SubElement(parent,"Vector3",{"name":name})
    for k,v in zip("XYZ",values):ET.SubElement(e,k).text=str(v)

def add_xml_model(parent,name,parts,tool=False):
    inst=ET.SubElement(parent,"Item",{"class":"Tool" if tool else "Model","referent":f"RBX_{name}"})
    props=ET.SubElement(inst,"Properties");xml_property(props,"string","Name",name)
    if tool:
        xml_property(props,"bool","RequiresHandle","true");xml_property(props,"bool","CanBeDropped","false")
    for index,p in enumerate(parts):
        ref=f"RBX_{name}_{index}"
        item=ET.SubElement(inst,"Item",{"class":"WedgePart" if p["shape"]=="Wedge" else "Part","referent":ref})
        pr=ET.SubElement(item,"Properties")
        xml_property(pr,"string","Name",p["name"])
        native_size=p["size"]
        native_rot=p["rot"]
        if p["shape"]=="Cylinder":
            native_size=(p["size"][2],p["size"][1],p["size"][0])
            native_rot=(p["rot"][0],p["rot"][1]+90,p["rot"][2])
            xml_property(pr,"token","shape","2")
        xml_vector(pr,"size",native_size)
        cf=ET.SubElement(pr,"CoordinateFrame",{"name":"CFrame"})
        for key,v in zip(("X","Y","Z"),p["pos"]):ET.SubElement(cf,key).text=str(v)
        cols=[rotate(v,native_rot) for v in [(1,0,0),(0,1,0),(0,0,1)]]
        for row in range(3):
            for col in range(3):ET.SubElement(cf,f"R{row}{col}").text=str(cols[col][row])
        red,green,blue=[round(v*255) for v in hexrgb(p["color"])]
        xml_property(pr,"Color3uint8","Color3uint8",(255<<24)|(red<<16)|(green<<8)|blue)
        xml_property(pr,"bool","Anchored","false" if tool else "true")
        xml_property(pr,"bool","CanCollide","false");xml_property(pr,"bool","CanTouch","false")
        xml_property(pr,"bool","Massless","true")
        xml_property(pr,"token","Material","272") # SmoothPlastic
        xml_property(pr,"token","TopSurface","0");xml_property(pr,"token","BottomSurface","0")
        if tool and index:
            weld=ET.SubElement(item,"Item",{"class":"WeldConstraint","referent":f"RBX_{name}_w{index}"})
            wp=ET.SubElement(weld,"Properties")
            xml_property(wp,"string","Name","VisualWeld")
            xml_property(wp,"Ref","Part0",f"RBX_{name}_0");xml_property(wp,"Ref","Part1",ref)
    return inst

def write_rbxmx(name,game_key,parts):
    for istool,sub,name_ in [(False,"models",name),(True,"tools",game_key)]:
        root=ET.Element("roblox",{"version":"4"})
        add_xml_model(root,name_,parts,istool)
        dest=ROOT/"models"/"roblox"/sub/f"{name_}.rbxmx";dest.parent.mkdir(parents=True,exist_ok=True)
        ET.indent(root)
        ET.ElementTree(root).write(dest,encoding="utf-8",xml_declaration=True)

def render_model(name,parts):
    size=800
    polys=[]
    for p in parts:
        verts,faces=component_geometry(p)
        rotated=[rotate(v,(14,-32,-18)) for v in verts]
        for face in faces:
            ps=[rotated[i] for i in face]
            u=[ps[1][i]-ps[0][i] for i in range(3)];v=[ps[2][i]-ps[0][i] for i in range(3)]
            normal=(u[1]*v[2]-u[2]*v[1],u[2]*v[0]-u[0]*v[2],u[0]*v[1]-u[1]*v[0])
            length=math.sqrt(sum(a*a for a in normal)) or 1
            light=max(.48,min(1.12,.8+sum(normal[i]/length*[-.3,.5,-.6][i] for i in range(3))*.28))
            color=tuple(min(255,round(c*255*light)) for c in hexrgb(p["color"]))
            polys.append((sum(v[2] for v in ps)/len(ps),[(v[0],-v[1]) for v in ps],color))
    pts=[pt for _,poly,_ in polys for pt in poly]
    xmin,xmax=min(p[0] for p in pts),max(p[0] for p in pts)
    ymin,ymax=min(p[1] for p in pts),max(p[1] for p in pts)
    scale=min(650/(xmax-xmin),650/(ymax-ymin))
    img=Image.new("RGB",(size,size),"#EBF2F1");d=ImageDraw.Draw(img)
    for _,poly,color in sorted(polys,reverse=True):
        xy=[(400+(x-(xmin+xmax)/2)*scale,380+(y-(ymin+ymax)/2)*scale) for x,y in poly]
        d.polygon(xy,fill=color,outline=NAVY,width=2)
    d.text((30,745),name,fill=NAVY,font=ImageFont.truetype(FONT,32))
    dest=ROOT/"previews"/"models"/f"{name}.jpg";dest.parent.mkdir(parents=True,exist_ok=True);img.save(dest,quality=92)

def make_models():
    global MODEL_SPECS
    MODEL_SPECS=create_model_specs()
    for name,game_key,parts in MODEL_SPECS:
        write_obj(name,parts);write_rbxmx(name,game_key,parts);render_model(name,parts)
    (ROOT/"source"/"models.json").write_text(json.dumps([dict(name=n,game_key=k,parts=p) for n,k,p in MODEL_SPECS],indent=2),encoding="utf-8")

def qa_and_gallery():
    issues=[]; records=[]
    for item in CATALOG:
        p=ROOT/item["path"]; row={"key":item["key"],"path":item["path"]}
        if not p.exists():row["issue"]=item.get("status","missing-file")
        else:
            with Image.open(p) as im:
                row.update(size=list(im.size),mode=im.mode,sha256=hashlib.sha256(p.read_bytes()).hexdigest())
                if im.size!=(item["width"],item["height"]):row["issue"]="size"
                if im.mode!="RGBA":row["issue"]="rgba"
                if item["transparent"] and im.getchannel("A").getextrema()[0]==255:row["issue"]="alpha"
                if not item["transparent"] and im.getchannel("A").getextrema()[0]<255:row["issue"]="opaque"
                row["bytes"]=p.stat().st_size
        if "issue" in row:issues.append(row)
        records.append(row)
    out=ROOT/"previews";out.mkdir(exist_ok=True)
    small_items=[i for i in CATALOG if i["transparent"] and i["width"]==i["height"] and i["group"] in ("abilities","weapons","skins","modes","passes","products") and (ROOT/i["path"]).exists()]
    if small_items:
        cellw,cellh,cols=160,100,8
        small=Image.new("RGB",(cellw*cols,math.ceil(len(small_items)/cols)*cellh),"#26385C");sd=ImageDraw.Draw(small)
        for n,item in enumerate(small_items):
            x,y=(n%cols)*cellw,(n//cols)*cellh
            icon=Image.open(ROOT/item["path"]).convert("RGBA").resize((48,48),Image.Resampling.LANCZOS)
            sd.rounded_rectangle((x+86,y+8,x+146,y+68),radius=10,fill="#EBF2F1")
            small.paste(icon,(x+15,y+14),icon);small.paste(icon,(x+92,y+14),icon)
            sd.text((x+5,y+78),item["key"],fill=CREAM,font=ImageFont.truetype(FONT,10))
        small.save(out/"icons-at-48px.jpg",quality=94)
    for group in sorted(set(i["group"] for i in CATALOG)):
        items=[i for i in CATALOG if i["group"]==group and (ROOT/i["path"]).exists()]
        if not items:continue
        cols=4;cw,ch=270,242;sheet=Image.new("RGB",(cols*cw,math.ceil(len(items)/cols)*ch),"#26385C");d=ImageDraw.Draw(sheet)
        for index,item in enumerate(items):
            x,y=index%cols*cw,index//cols*ch
            im=Image.open(ROOT/item["path"]).convert("RGBA");im.thumbnail((242,192),Image.Resampling.LANCZOS)
            sheet.paste(im,(x+(cw-im.width)//2,y+14+(192-im.height)//2),im)
            d.text((x+12,y+214),item["key"],fill=CREAM,font=ImageFont.truetype(FONT,14))
        sheet.save(out/f"{group}.jpg",quality=90)
    with (ROOT/"asset-map.csv").open("w",encoding="utf-8-sig",newline="") as f:
        writer=csv.writer(f);writer.writerow(["AssetKey","Category","PNG","Width","Height","RobloxAssetId"])
        for i in CATALOG:writer.writerow([i["key"],i["group"],i["path"],i["width"],i["height"],""])
    aliases={"AbilityLeap":"AbilitySuperJump","AbilityCharge":"AbilityBrutalCharge","AbilityQuake":"AbilityEarthquake",
             "WeaponBazooka":"WeaponRPG","SkinOriginal":"SkinDefault","SkinCoal":"SkinCharcoal",
             "ModeFreeForAll":"ModePureBlindness","ModeTeams":"ModeTeamBlindness"}
    mapping={i["key"]:i["path"] for i in CATALOG};mapping.update({k:mapping[v] for k,v in aliases.items() if v in mapping})
    (ROOT/"integration-map.json").write_text(json.dumps({"asset_paths":mapping,"aliases":aliases,
        "note":"Paths are local files, not Roblox asset IDs. Upload images before assigning rbxassetid IDs. No game script or published experience has been changed."},indent=2),encoding="utf-8")
    (ROOT/"manifest.json").write_text(json.dumps(CATALOG,indent=2),encoding="utf-8")
    report=dict(expected=len(CATALOG),present=sum((ROOT/i["path"]).exists() for i in CATALOG),issues=issues,records=records)
    (ROOT/"previews"/"validation.json").write_text(json.dumps(report,indent=2),encoding="utf-8")
    groups=[]
    for group in sorted(set(i["group"] for i in CATALOG)):
        cards=[]
        for item in [i for i in CATALOG if i["group"]==group]:
            exists=(ROOT/item["path"]).exists()
            cards.append(f'<figure><div class="image">{f"<img loading=lazy src={html.escape(item[chr(112)+chr(97)+chr(116)+chr(104)])}>" if exists else "<span>Pendiente</span>"}</div><figcaption>{html.escape(item["key"])}<small>{item["width"]} × {item["height"]}</small></figcaption></figure>')
        groups.append(f'<section id="{group}"><h2>{group}</h2><div class="grid">{"".join(cards)}</div></section>')
    models="".join(f'<figure><div class="image"><img src="previews/models/{name}.jpg"></div><figcaption>{name}<small><a href="models/obj/{name}.obj">OBJ</a> · <a href="models/roblox/models/{name}.rbxmx">Roblox Model</a> · <a href="models/roblox/tools/{key}.rbxmx">Tool</a></small></figcaption></figure>' for name,key,_ in MODEL_SPECS)
    title="SEE OR DIE · Arte original"
    document=f'<!doctype html><html lang="es"><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>{title}</title><style>*{{box-sizing:border-box}}body{{margin:0;background:#101A30;color:#FFF1CF;font:16px system-ui}}header{{padding:55px 6vw 28px;border-bottom:1px solid #384B75}}h1{{font-size:clamp(32px,6vw,64px);margin:0 0 12px;letter-spacing:-.04em}}p{{max-width:760px;color:#AFC4D3;line-height:1.7}}nav{{display:flex;gap:18px;flex-wrap:wrap;margin-top:24px}}a{{color:#20D9C2}}main{{padding:20px 6vw 60px}}h2{{text-transform:uppercase;color:#FFCC46;letter-spacing:.15em;font-size:20px;margin-top:50px}}.grid{{display:grid;grid-template-columns:repeat(auto-fill,minmax(200px,1fr));gap:18px}}figure{{margin:0;border:1px solid #384B75;border-radius:18px;overflow:hidden;background:#1B2B45}}.image{{height:220px;background:repeating-conic-gradient(#334563 0% 25%,#2B3C57 0% 50%) 0 0/24px 24px;display:flex;align-items:center;justify-content:center;padding:15px}}img{{width:100%;height:100%;object-fit:contain}}figcaption{{padding:15px;font-weight:700;overflow-wrap:anywhere}}small{{display:block;color:#AFC4D3;font-weight:400;margin-top:7px}}button{{background:#20D9C2;color:#182445;border:0;border-radius:10px;padding:10px 16px;font-weight:800;cursor:pointer}}.light .image{{background:#EBF2F1}}.plain .image{{background:#26385C}}</style><header><h1>SEE OR DIE</h1><p>Paquete visual creado desde cero. Turquesa, coral y oro; contornos azul oscuro y siluetas claras. Cada PNG conserva su archivo original. Las piezas de interfaz incluyen SVG editable y las armas incluyen OBJ, MTL y modelos para Roblox.</p><button onclick="document.body.classList.toggle(\'light\')">Cambiar fondo de revisión</button><nav>{"".join(f"<a href=#{g}>{g}</a>" for g in sorted(set(i["group"] for i in CATALOG)))}<a href="#models">modelos 3D</a></nav></header><main>{"".join(groups)}<section id="models"><h2>Modelos 3D</h2><div class="grid">{models}</div></section></main></html>'
    (ROOT/"index.html").write_text(document,encoding="utf-8")
    print(json.dumps({"expected":report["expected"],"present":report["present"],"issue_count":len(issues),"non_pending_issues":[x for x in issues if x.get("issue") not in ("pending-generation","missing-file")]},indent=2))

def write_render_tasks():
    (ROOT/"source"/"svg-tasks.json").write_text(json.dumps(SVG_TASKS),encoding="utf-8")

if __name__=="__main__":
    import sys
    if "--qa-only" in sys.argv:
        CATALOG=json.loads((ROOT/"manifest.json").read_text(encoding="utf-8"))
        MODEL_SPECS=create_model_specs()
    else:
        make_ui();export_generated();make_models();write_render_tasks()
    qa_and_gallery()
