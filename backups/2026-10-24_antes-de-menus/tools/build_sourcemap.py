"""Genera sourcemap.json (formato Rojo) a partir de tools/studio-manifest.json.

luau-lsp lo usa para resolver require(...) y las rutas de instancias al analizar:
    python tools/build_sourcemap.py
    luau-lsp analyze --definitions=<globalTypes.d.luau> --sourcemap=sourcemap.json src
"""

import json
import os

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
SERVICES = {
    "ReplicatedStorage", "ServerScriptService", "ServerStorage", "StarterPlayer",
    "StarterGui", "Workspace", "Players", "Lighting",
}
SERVICE_CHILD_CLASSES = {
    ("StarterPlayer", "StarterPlayerScripts"): "StarterPlayerScripts",
    ("StarterPlayer", "StarterCharacterScripts"): "StarterCharacterScripts",
}


def main() -> None:
    with open(os.path.join(ROOT, "tools", "studio-manifest.json"), encoding="utf-8") as handle:
        manifest = json.load(handle)

    root = {"name": "Game", "className": "DataModel", "children": []}

    def node_for(path: list[str], leaf_class: str) -> dict:
        current = root
        for depth, name in enumerate(path):
            children = current.setdefault("children", [])
            found = next((child for child in children if child["name"] == name), None)
            if found is None:
                if depth == len(path) - 1:
                    class_name = leaf_class
                elif depth == 0 and name in SERVICES:
                    class_name = name
                else:
                    class_name = SERVICE_CHILD_CLASSES.get((path[0], name), "Folder")
                found = {"name": name, "className": class_name, "children": []}
                children.append(found)
            elif depth == len(path) - 1:
                found["className"] = leaf_class
            current = found
        return current

    for entry in manifest["scripts"]:
        node = node_for(entry["path"], entry["class"])
        node["filePaths"] = [entry["file"]]
    for entry in manifest.get("instances", []):
        node_for(entry["path"], entry["class"])

    with open(os.path.join(ROOT, "sourcemap.json"), "w", encoding="utf-8") as handle:
        json.dump(root, handle, indent=1)
    print("sourcemap.json generado")


if __name__ == "__main__":
    main()
