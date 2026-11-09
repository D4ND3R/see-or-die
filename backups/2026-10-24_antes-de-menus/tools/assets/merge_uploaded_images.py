"""Añade a assets/asset-ids.json las imágenes subidas con la herramienta upload_image del MCP.

Uso: python -I tools/assets/merge_uploaded_images.py <resultado.json>
El JSON es el que devuelve upload_image: {"http://127.0.0.1:34873/assets/images/X.png": "rbxassetid://123", ...}
Después hay que regenerar AssetIds con tools/assets/generate_modules.py.
"""

import json
import os
import sys

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
IDS_PATH = os.path.join(ROOT, "assets", "asset-ids.json")


def main() -> None:
    with open(sys.argv[1], encoding="utf-8") as handle:
        uploaded = json.load(handle)
    with open(IDS_PATH, encoding="utf-8") as handle:
        data = json.load(handle)
    added = 0
    for url, asset in uploaded.items():
        name = os.path.splitext(os.path.basename(url))[0]
        value = str(asset).removeprefix("rbxassetid://")
        if not value.isdigit():
            raise SystemExit(f"ID no válido para {name}: {asset}")
        data["images"][name] = int(value)
        added += 1
    with open(IDS_PATH, "w", encoding="utf-8") as handle:
        json.dump(data, handle, indent=2, ensure_ascii=False)
        handle.write("\n")
    print(f"{added} imágenes añadidas; total {len(data['images'])}")


if __name__ == "__main__":
    main()
