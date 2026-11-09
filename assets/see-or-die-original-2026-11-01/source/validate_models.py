"""Independent structural checks for original OBJ and native Roblox exports."""
from pathlib import Path
import math, json, xml.etree.ElementTree as ET

ROOT=Path(__file__).resolve().parents[1]
checks=[]
for p in sorted((ROOT/'models/obj').glob('*.obj')):
    verts=[]; faces=[]; issues=[]
    for line in p.read_text(encoding='utf-8').splitlines():
        if line.startswith('v '): verts.append(tuple(map(float,line.split()[1:])))
        if line.startswith('f '): faces.append(tuple(int(x.split('/')[0])-1 for x in line.split()[1:]))
    if not verts or not faces: issues.append('empty-mesh')
    if not all(math.isfinite(v) for row in verts for v in row): issues.append('non-finite')
    for face in faces:
        if len(face)!=3 or any(i<0 or i>=len(verts) for i in face):
            issues.append('invalid-face');continue
        a,b,c=[verts[i] for i in face]
        u=[b[i]-a[i] for i in range(3)];v=[c[i]-a[i] for i in range(3)]
        cross=[u[1]*v[2]-u[2]*v[1],u[2]*v[0]-u[0]*v[2],u[0]*v[1]-u[1]*v[0]]
        if sum(n*n for n in cross)<1e-14:issues.append('degenerate-triangle')
    if not p.with_suffix('.mtl').exists():issues.append('missing-material')
    checks.append(dict(file=str(p.relative_to(ROOT)),vertices=len(verts),triangles=len(faces),issues=sorted(set(issues))))

for p in sorted((ROOT/'models/roblox').rglob('*.rbxmx')):
    tree=ET.parse(p); refs={i.attrib['referent'] for i in tree.findall('.//Item')};issues=[]
    root_item=tree.find('./Item')
    parts=[i for i in tree.findall('.//Item') if i.attrib['class'] in ('Part','WedgePart')]
    if not parts:issues.append('empty-model')
    names=[i.find('./Properties/string[@name="Name"]').text for i in parts]
    if names.count('Handle')!=1:issues.append('handle')
    for ref in tree.findall('.//Ref'):
        if ref.text not in refs and ref.text!='null':issues.append('broken-reference')
    for part in parts:
        pr=part.find('Properties')
        sz=pr.find('Vector3[@name="size"]')
        if any(float(v.text)<=0 for v in sz):issues.append('nonpositive-size')
        if pr.find('bool[@name="CanCollide"]').text!='false':issues.append('collision')
        if pr.find('Color3uint8[@name="Color3uint8"]') is None:issues.append('missing-color')
        if root_item.attrib['class']=='Tool' and pr.find('bool[@name="Anchored"]').text!='false':issues.append('anchored-tool')
    if root_item.attrib['class']=='Tool' and len(tree.findall('.//Item[@class="WeldConstraint"]'))!=len(parts)-1:issues.append('weld-count')
    checks.append(dict(file=str(p.relative_to(ROOT)),parts=len(parts),issues=sorted(set(issues))))

report=dict(files=len(checks),issues=[c for c in checks if c['issues']],records=checks,
            scope='Local format, geometry, references and physics flags; not an in-Studio gameplay test.')
(ROOT/'previews/models-validation.json').write_text(json.dumps(report,indent=2),encoding='utf-8')
print(json.dumps(dict(files=report['files'],issues=report['issues']),indent=2))
raise SystemExit(bool(report['issues']))
