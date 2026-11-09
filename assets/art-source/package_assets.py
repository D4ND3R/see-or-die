"""Package the checked delivery without original generations or QA previews."""
from pathlib import Path
import json
import zipfile
import hashlib
root=Path(__file__).resolve().parent
folder=root.parent/'images'/'nuevos'
report=json.loads((root/'qa'/'delivery-check.json').read_text(encoding='utf-8'))
assert report['present']==153 and not report['missing'] and not report['issues']
items=json.loads((root/'catalog.json').read_text(encoding='utf-8'))
archive=root.parent/'SEE_OR_DIE_2D_Assets.zip'
if archive.exists():
    raise SystemExit('Archive already exists; review it before replacing.')
with zipfile.ZipFile(archive,'x',compression=zipfile.ZIP_DEFLATED,compresslevel=6) as z:
    for item in items:
        z.write(folder/item['name'],item['name'])
    z.write(folder/'LEEME.md','LEEME.md')
with zipfile.ZipFile(archive) as z:
    assert z.testzip() is None
    assert len([n for n in z.namelist() if n.endswith('.png')])==153
info={'archive':str(archive),'png_count':153,'bytes':archive.stat().st_size,'sha256':hashlib.sha256(archive.read_bytes()).hexdigest(),'zip_verified':True}
(root/'qa'/'package-check.json').write_text(json.dumps(info,indent=2),encoding='utf-8')
print(json.dumps(info))
