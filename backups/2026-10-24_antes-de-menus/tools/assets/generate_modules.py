"""Genera los ModuleScripts de datos a partir de los archivos de assets/:

  assets/asset-ids.json       -> src/ReplicatedStorage/Shared/Modules/AssetIds.lua
  assets/audio/layout.json    -> src/ReplicatedStorage/Shared/Modules/SoundLibrary.lua
  + assets/audio-ids.json     (IDs de los 5 audios subidos; opcional hasta subirlos)
  tools/assets/vfx-presets.json (solo los 15 de UI) -> .../Modules/UiEffectData.lua

No edites esos .lua a mano: cambia el JSON y vuelve a ejecutar
    python -I tools/assets/generate_modules.py
Los VFX de juego no se generan aquí: tools/ui/build_ui.luau los construye como
instancias en ReplicatedStorage > Assets > VFX para poder editarlos en Studio.
"""

import json
import os

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
MODULES = os.path.join(ROOT, "src", "ReplicatedStorage", "Shared", "Modules")


def lua(value, indent=0):
    pad = "\t" * indent
    if value is None:
        return "nil"
    if isinstance(value, bool):
        return "true" if value else "false"
    if isinstance(value, (int, float)):
        text = repr(round(value, 4)) if isinstance(value, float) else str(value)
        return text
    if isinstance(value, str):
        return json.dumps(value, ensure_ascii=False)
    if isinstance(value, list):
        if all(not isinstance(item, (dict, list)) for item in value):
            return "{ " + ", ".join(lua(item) for item in value) + " }"
        inner = ",\n".join(pad + "\t" + lua(item, indent + 1) for item in value)
        return "{\n" + inner + ",\n" + pad + "}"
    if isinstance(value, dict):
        if not value:
            return "{}"
        lines = []
        for key, item in value.items():
            name = key if key.isidentifier() else "[" + json.dumps(key) + "]"
            lines.append(f"{pad}\t{name} = {lua(item, indent + 1)},")
        return "{\n" + "\n".join(lines) + "\n" + pad + "}"
    raise TypeError(type(value))


def header(name: str, description: str) -> str:
    return (
        "--!strict\n"
        "--[[\n"
        f"\t{name}\n"
        "\tTipo: ModuleScript\n"
        f"\tRuta: ReplicatedStorage > Shared > Modules > {name}\n\n"
        f"\t{description}\n\n"
        "\tGENERADO por tools/assets/generate_modules.py: no lo edites a mano.\n"
        "]]\n\n"
    )


def write(name: str, text: str) -> None:
    path = os.path.join(MODULES, name + ".lua")
    with open(path, "w", encoding="utf-8", newline="\n") as handle:
        handle.write(text)
    print("escrito", os.path.relpath(path, ROOT))


def asset_ids() -> None:
    with open(os.path.join(ROOT, "assets", "asset-ids.json"), encoding="utf-8") as handle:
        data = json.load(handle)
    images = {key: f"rbxassetid://{value}" for key, value in data["images"].items()}
    textures = {key: f"rbxassetid://{value}" for key, value in data["vfxTextures"].items()}
    text = header(
        "AssetIds",
        "Imágenes subidas a Roblox desde los packs (Full.zip y Free Icon Pack).\n"
        "\tImages: iconos y piezas de interfaz. VfxTextures: texturas de partículas.",
    )
    text += "local AssetIds = {}\n\n"
    text += "AssetIds.Images = " + lua(images) + "\n\n"
    text += "AssetIds.VfxTextures = " + lua(textures) + "\n\n"
    text += "return AssetIds\n"
    write("AssetIds", text)


def sound_library() -> None:
    with open(os.path.join(ROOT, "assets", "audio", "layout.json"), encoding="utf-8") as handle:
        layout = json.load(handle)
    ids_path = os.path.join(ROOT, "assets", "audio-ids.json")
    ids = {}
    if os.path.exists(ids_path):
        with open(ids_path, encoding="utf-8") as handle:
            ids = json.load(handle).get("files", {})

    files = {}
    for key, info in layout["files"].items():
        asset = ids.get(key)
        files[key] = {
            "Id": f"rbxassetid://{asset}" if asset else "",
            "Upload": info["file"],
            "Length": info["length"],
        }
    sfx = {}
    for key, info in layout["sfx"].items():
        entry = {"File": "Sfx", "Start": info["start"], "Length": info["length"]}
        if info.get("looped"):
            entry["Looped"] = True
        sfx[key] = entry
    music = {}
    for key, info in layout["music"].items():
        music[key] = {"File": "Music", "Start": info["start"], "Length": info["length"], "Title": info["title"]}
    for key, info in layout["external"].items():
        music[key] = {"File": key, "Start": 0, "Length": info["length"], "Title": info["title"]}

    text = header(
        "SoundLibrary",
        "Dónde está cada sonido. Todo el audio va en 5 archivos (Files); cada efecto o\n"
        "\tcanción es un trozo de uno de ellos y se reproduce con Sound.PlaybackRegion.\n"
        "\tVolúmenes, listas de reproducción y grupos están en AudioConfig.\n\n"
        "\tFiles.<x>.Id vacío = ese archivo aún no está subido (no suena, sin errores).\n"
        "\tPara rellenarlo: assets/audio-ids.json y volver a generar.",
    )
    text += "local SoundLibrary = {}\n\n"
    text += "SoundLibrary.Files = " + lua(files) + "\n\n"
    text += "SoundLibrary.Sfx = " + lua(sfx) + "\n\n"
    text += "SoundLibrary.Music = " + lua(music) + "\n\n"
    text += "return SoundLibrary\n"
    write("SoundLibrary", text)


def ui_effect_data() -> None:
    with open(os.path.join(ROOT, "tools", "assets", "vfx-presets.json"), encoding="utf-8") as handle:
        presets = json.load(handle)["presets"]
    effects = {}
    for preset in presets:
        if preset["target"] != "ui":
            continue
        layers = []
        for layer in preset["layers"]:
            item = {
                "Texture": layer["texture"],
                "Count": layer["count"],
                "Delay": layer["delay"],
                "Life": layer["life"],
                "Size": layer["size"],
                "Transparency": layer["transparency"],
                "Speed": layer["speed"],
                "Spread": layer["spread"],
                "Rotation": layer["rotation"],
                "RotSpeed": layer["rotSpeed"],
                "Acceleration": layer["acceleration"][:2],
                "Drag": layer["drag"],
                "Offset": layer["offset"][:2],
            }
            if layer.get("color"):
                item["Color"] = layer["color"]
            if layer.get("bakedColor"):
                item["BakedColor"] = True
            layers.append(item)
        effects[preset["id"]] = {
            "Title": preset["title"],
            "Duration": preset["duration"],
            "Primary": preset["primary"],
            "Secondary": preset.get("secondary") or "#FFF3D9",
            "Scale": preset.get("screenScale") or 22,
            "Layers": layers,
        }
    text = header(
        "UiEffectData",
        "Presets de partículas para la interfaz (pack ECHO, 15 efectos). Los dibuja\n"
        "\tUiVfxController con ImageLabels: los ParticleEmitter no funcionan en un ScreenGui.\n"
        "\tSize/Transparency: curvas {tiempo 0–1, valor}. Size y Speed en unidades de Scale px.",
    )
    text = text.replace("--!strict\n", "--!nocheck\n", 1)
    text += "return " + lua(effects) + "\n"
    write("UiEffectData", text)


if __name__ == "__main__":
    asset_ids()
    sound_library()
    ui_effect_data()
