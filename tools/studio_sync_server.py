"""Servidor local para sincronizar scripts entre esta carpeta y Roblox Studio.

Uso:  python tools/studio_sync_server.py   (escucha en 127.0.0.1:34873)

- GET  /<ruta>          devuelve el archivo <ruta> relativo a la raíz del proyecto.
- POST /write?path=<r>  guarda el cuerpo de la petición en <ruta> (solo dentro de src/).
- POST /backup?path=<r> igual, pero solo dentro de backups/ (copias del place en .rbxm).

Studio lo usa desde la herramienta execute_luau del MCP (HttpService, activando
HttpEnabled solo durante la operación). Solo escucha en localhost.
"""

import http.server
import os
import urllib.parse

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
WRITE_ROOT = os.path.join(ROOT, "src")
BACKUP_ROOT = os.path.join(ROOT, "backups")
WRITE_ROOTS = {"/write": WRITE_ROOT, "/backup": BACKUP_ROOT}
PORT = 34873


def resolve(base: str, relative: str) -> str | None:
    path = os.path.abspath(os.path.join(base, relative.lstrip("/\\")))
    if os.path.commonpath([path, base]) != base:
        return None
    return path


class Handler(http.server.SimpleHTTPRequestHandler):
    def __init__(self, *args, **kwargs):
        super().__init__(*args, directory=ROOT, **kwargs)

    def do_POST(self):
        parsed = urllib.parse.urlparse(self.path)
        base = WRITE_ROOTS.get(parsed.path)
        if base is None:
            self.send_error(404)
            return
        query = urllib.parse.parse_qs(parsed.query)
        relative = (query.get("path") or [""])[0]
        target = resolve(base, relative)
        if not relative or target is None:
            self.send_error(400, "ruta no válida")
            return
        length = int(self.headers.get("Content-Length", "0"))
        body = self.rfile.read(length)
        os.makedirs(os.path.dirname(target), exist_ok=True)
        # append=1 añade al final (Studio solo puede enviar 1 MB por petición)
        mode = "ab" if (query.get("append") or ["0"])[0] == "1" else "wb"
        with open(target, mode) as handle:
            handle.write(body)
        self.send_response(200)
        self.end_headers()
        self.wfile.write(b"ok")


if __name__ == "__main__":
    server = http.server.ThreadingHTTPServer(("127.0.0.1", PORT), Handler)
    print(f"sirviendo {ROOT} en http://127.0.0.1:{PORT}")
    server.serve_forever()
