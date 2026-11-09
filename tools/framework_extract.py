"""Extrae de tools/studio_dump/ un resumen por script para escribir el FRAMEWORK:
cabecera, funciones (con el comentario que las precede), requires, remotos y atributos."""
import io, os, re, sys

DUMP = os.path.join(os.path.dirname(__file__), "studio_dump")
OUT = os.path.join(os.path.dirname(__file__), "framework_extract.txt")

header_re = re.compile(r"--\[(=*)\[(.*?)\]\1\]", re.S)
func_re = re.compile(r"^(local )?function ([\w\.:]+)\((.*?)\)", re.M)
req_re = re.compile(r'require\((?:[^()]|\([^()]*\))*?WaitForChild\("(\w+)"\)\)|require\([\w\.]*?(\w+)\)')
remote_re = re.compile(r'"(\w+Remote)"')
attr_re = re.compile(r'SetAttribute\("(\w+)"')

def summarize(path):
    src = io.open(path, encoding="utf8", errors="replace").read()
    lines = src.split("\n")
    name = os.path.basename(path)[:-4]
    head = header_re.search(src[:6000])
    header = head.group(2).strip() if head and head.start() < 400 else ""
    funcs = []
    for m in func_re.finditer(src):
        line_no = src[: m.start()].count("\n")
        comment = []
        k = line_no - 1
        while k >= 0 and lines[k].strip().startswith("--") and len(comment) < 3:
            comment.insert(0, lines[k].strip().lstrip("-").strip())
            k -= 1
        public = m.group(1) is None
        funcs.append(("  + " if public else "  - ") + m.group(2) + "(" + m.group(3)[:60] + ")" + ("  // " + " ".join(comment) if comment else ""))
    reqs = sorted({a or b for a, b in req_re.findall(src) if (a or b)})
    remotes = sorted(set(remote_re.findall(src)))
    attrs = sorted(set(attr_re.findall(src)))
    return "\n".join([
        "=" * 70,
        f"{name}  ({len(lines)} líneas)",
        "HEADER:\n" + header if header else "HEADER: (sin cabecera)",
        "REQUIRES: " + ", ".join(reqs),
        "REMOTES: " + ", ".join(remotes),
        "SETS ATTRS: " + ", ".join(attrs),
        "FUNCIONES:",
        *funcs,
    ])

parts = [summarize(os.path.join(DUMP, f)) for f in sorted(os.listdir(DUMP)) if f.endswith(".lua")]
io.open(OUT, "w", encoding="utf8").write("\n".join(parts))
print(len(parts), "scripts →", OUT)
