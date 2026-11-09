"""Bundle the complete, locally validated art with its editable sources."""
from pathlib import Path
import json, zipfile

ROOT=Path(__file__).resolve().parents[1]
visual=json.loads((ROOT/'previews/validation.json').read_text(encoding='utf-8'))
models=json.loads((ROOT/'previews/models-validation.json').read_text(encoding='utf-8'))
assert visual['expected']==113 and visual['present']==113, 'PNG delivery is incomplete'
assert not visual['issues'], 'PNG validation has open issues'
assert models['files']==15 and not models['issues'], 'Model validation has open issues'
assert len(list((ROOT/'source/originals').glob('*.png')))==88, 'Original generated art is incomplete'

archive=ROOT.parent/'SEE_OR_DIE_PAQUETE_VISUAL_NUEVO_2026-11-01.zip'
files=[p for p in ROOT.rglob('*') if p.is_file() and '__pycache__' not in p.parts]
with zipfile.ZipFile(archive,'w',compression=zipfile.ZIP_DEFLATED,compresslevel=6) as z:
    for p in sorted(files):z.write(p,arcname=(Path(ROOT.name)/p.relative_to(ROOT)).as_posix())
with zipfile.ZipFile(archive) as z:
    assert z.testzip() is None, 'Archive integrity failed'
    pngs=[n for n in z.namelist() if '/png/' in n and n.endswith('.png')]
    assert len(pngs)==113
print(json.dumps(dict(archive=str(archive),files=len(files),pngs=len(pngs),bytes=archive.stat().st_size),indent=2))
