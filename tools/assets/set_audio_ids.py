"""Guarda los IDs de los 5 audios subidos y regenera SoundLibrary.

Después de importar assets/audio/ en Studio (Asset Manager > Bulk Import) copia el ID
de cada audio (clic derecho > Copy Asset ID) y ejecuta:

    python -I tools/assets/set_audio_ids.py Sfx=<id> Music=<id> Stage1=<id> Stage2=<id> BossFight=<id>

  Sfx       = ECHO_SFX.wav         Music  = ECHO_Musica.mp3
  Stage1    = ECHO_Stage1.ogg      Stage2 = ECHO_Stage2.ogg      BossFight = ECHO_BossFight.ogg

Se pueden pasar solo algunos; los demás se conservan. Luego hay que subir
SoundLibrary a Studio (tools/push_to_studio.luau).
"""

import json
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import generate_modules  # noqa: E402

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
IDS_PATH = os.path.join(ROOT, "assets", "audio-ids.json")
VALID = {"Sfx", "Music", "Stage1", "Stage2", "BossFight"}


def main() -> None:
    data = {"comment": "IDs de Roblox de los audios de assets/audio (los usa generate_modules.py).", "files": {}}
    if os.path.exists(IDS_PATH):
        with open(IDS_PATH, encoding="utf-8") as handle:
            data = json.load(handle)
    for argument in sys.argv[1:]:
        key, _, value = argument.partition("=")
        value = value.strip().removeprefix("rbxassetid://")
        if key not in VALID or not value.isdigit():
            raise SystemExit(f"Argumento no válido: {argument} (usa Clave=número; claves: {', '.join(sorted(VALID))})")
        data["files"][key] = int(value)
    with open(IDS_PATH, "w", encoding="utf-8") as handle:
        json.dump(data, handle, indent=2, ensure_ascii=False)
    print("IDs:", data["files"])
    generate_modules.sound_library()


if __name__ == "__main__":
    main()
