"""Empaqueta el audio del pack ECHO en pocos archivos para subir a Roblox.

Roblox reproduce un trozo de un audio con Sound.PlaybackRegion, así que en vez de
subir ~50 archivos se suben 5:
  · ECHO_SFX.wav             todos los efectos usados, uno detrás de otro (mono, sin pérdida)
  · ECHO_Musica.wav          las 6 canciones originales (se convierte a MP3 con encode_mp3.ps1)
  · ECHO_Stage1.ogg, ECHO_Stage2.ogg, ECHO_BossFight.ogg   (CC0, sin modificar)

Escribe assets/audio/ y assets/audio/layout.json (inicio/fin de cada sonido), que
usa tools/assets/generate_modules.py para crear el módulo SoundLibrary.

Uso:  python -I tools/assets/build_audio.py <ruta a echo-reviewed>
"""

import json
import os
import shutil
import sys
import wave

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
OUT = os.path.join(ROOT, "assets", "audio")

SFX_GAP = 0.35  # segundos de silencio entre efectos (evita que una región pise a la siguiente)
MUSIC_GAP = 1.0

# clave en SoundLibrary -> archivo dentro de audio/sfx
SFX = {
    "Whistle": "rounds-rewards/whistle_call.wav",
    "WhistleWarning": "rounds-rewards/whistle_warning.wav",
    "Decoy": "rounds-rewards/whistle_reply.wav",
    "Dash": "movement-abilities/dash_whoosh.wav",
    "Leap": "movement-abilities/spring_boing.wav",
    "Adrenaline": "movement-abilities/energy_pickup.wav",
    "StealthOn": "movement-abilities/shadow_vanish.wav",
    "StealthOff": "movement-abilities/shadow_appear.wav",
    "ShieldOn": "movement-abilities/shield_on.wav",
    "ShieldBreak": "movement-abilities/shield_break.wav",
    "Echo": "rounds-rewards/sonar_ping.wav",
    "Reveal": "rounds-rewards/blind_reveal.wav",
    "Lunge": "rounds-rewards/blind_rage.wav",
    "BlindVision": "rounds-rewards/blind_vision.wav",
    "SwordSwing1": "combat/katana_swing_01.wav",
    "SwordSwing2": "combat/katana_swing_02.wav",
    "SwordHit": "combat/katana_hit.wav",
    "StaffSwing": "combat/branch_swing.wav",
    "StaffHit": "combat/staff_hit.wav",
    "FootstepStone1": "movement-abilities/footstep_stone_01.wav",
    "FootstepStone2": "movement-abilities/footstep_stone_02.wav",
    "FootstepGrass": "movement-abilities/footstep_grass_01.wav",
    "FootstepWood": "movement-abilities/footstep_wood_01.wav",
    "Jump": "movement-abilities/jump.wav",
    "LandSoft": "movement-abilities/land_soft.wav",
    "LandHard": "movement-abilities/land_hard.wav",
    "Elimination": "rounds-rewards/elimination.wav",
    "SpawnArrival": "rounds-rewards/spawn_arrival.wav",
    "RoundStart": "rounds-rewards/round_start.wav",
    "RoundEnd": "rounds-rewards/round_end.wav",
    "CountdownBeep": "rounds-rewards/countdown_beep.wav",
    "Victory": "rounds-rewards/victory_sting.wav",
    "Defeat": "rounds-rewards/defeat_sting.wav",
    "MapVote": "rounds-rewards/map_vote.wav",
    "UIHover": "ui/ui_hover.wav",
    "UIPress": "ui/ui_press.wav",
    "UIPanelOpen": "ui/ui_panel_open.wav",
    "UIPanelClose": "ui/ui_panel_close.wav",
    "UITab": "ui/ui_tab.wav",
    "UIEquip": "ui/ui_purchase.wav",
    "UIDenied": "ui/ui_denied.wav",
    "UIReady": "ui/ui_ready.wav",
    "UICountdown": "ui/ui_countdown.wav",
    "UIRound": "ui/ui_round.wav",
    "UIHealth": "ui/ui_health.wav",
    "LobbyAmbience": "ambience/lobby_toys_loop.wav",
    "MapAmbience": "ambience/wind_loop.wav",
}
LOOPED_SFX = {"LobbyAmbience", "MapAmbience"}

MUSIC = {
    "WhistlewoodPlaza": ("01-whistlewood-plaza.wav", "Whistlewood Plaza"),
    "PickAPlayground": ("02-pick-a-playground.wav", "Pick a Playground"),
    "HideAndGiggle": ("03-hide-and-giggle.wav", "Hide & Giggle"),
    "FootstepsInTheFog": ("04-footsteps-in-the-fog.wav", "Footsteps in the Fog"),
    "EyesWideOpen": ("05-eyes-wide-open.wav", "Eyes Wide Open"),
    "OneMoreRound": ("06-one-more-round.wav", "One More Round"),
}
EXTERNAL = {
    "Stage1": ("01-stage-1.ogg", "ECHO_Stage1.ogg", "Stage 1 (Juhani Junkala, CC0)", 41.14),
    "Stage2": ("02-stage-2.ogg", "ECHO_Stage2.ogg", "Stage 2 (Juhani Junkala, CC0)", 56.10),
    "BossFight": ("03-boss-fight.ogg", "ECHO_BossFight.ogg", "Boss Fight (Juhani Junkala, CC0)", 71.72),
}


def read_frames(path: str, channels: int) -> bytes:
    with wave.open(path, "rb") as handle:
        assert handle.getframerate() == 44100, path
        assert handle.getsampwidth() == 2, path
        assert handle.getnchannels() == channels, path
        return handle.readframes(handle.getnframes())


def build_atlas(items, source_dir: str, channels: int, gap: float, target: str):
    frame_bytes = 2 * channels
    silence = b"\x00" * int(44100 * gap) * frame_bytes
    layout = {}
    cursor = 0
    with wave.open(target, "wb") as out:
        out.setnchannels(channels)
        out.setsampwidth(2)
        out.setframerate(44100)
        out.writeframes(silence)
        cursor += len(silence)
        for key, relative in items:
            frames = read_frames(os.path.join(source_dir, relative), channels)
            start = cursor / frame_bytes / 44100
            out.writeframes(frames)
            cursor += len(frames)
            layout[key] = {"start": round(start, 4), "length": round(len(frames) / frame_bytes / 44100, 4)}
            out.writeframes(silence)
            cursor += len(silence)
    return layout, cursor / frame_bytes / 44100


def main() -> None:
    echo = os.path.abspath(sys.argv[1])
    os.makedirs(OUT, exist_ok=True)

    sfx_layout, sfx_length = build_atlas(
        list(SFX.items()), os.path.join(echo, "audio", "sfx"), 1, SFX_GAP, os.path.join(OUT, "ECHO_SFX.wav")
    )
    for key in LOOPED_SFX:
        sfx_layout[key]["looped"] = True

    music_layout, music_length = build_atlas(
        [(key, file) for key, (file, _) in MUSIC.items()],
        os.path.join(echo, "audio", "music"), 2, MUSIC_GAP, os.path.join(OUT, "ECHO_Musica.wav"),
    )
    for key, (_, title) in MUSIC.items():
        music_layout[key]["title"] = title

    external = {}
    for key, (source, target, title, length) in EXTERNAL.items():
        shutil.copyfile(os.path.join(echo, "music-external", source), os.path.join(OUT, target))
        external[key] = {"file": target, "title": title, "length": length}
    shutil.copyfile(os.path.join(echo, "music-external", "AUTHOR-INFO.txt"), os.path.join(OUT, "AUTHOR-INFO-Juhani-Junkala.txt"))

    layout = {
        "comment": "Generado por tools/assets/build_audio.py. Tiempos en segundos dentro de cada archivo.",
        "files": {
            "Sfx": {"file": "ECHO_SFX.wav", "length": round(sfx_length, 3)},
            "Music": {"file": "ECHO_Musica.mp3", "length": round(music_length, 3)},
            **{key: {"file": value["file"], "length": value["length"]} for key, value in external.items()},
        },
        "sfx": sfx_layout,
        "music": music_layout,
        "external": external,
    }
    with open(os.path.join(OUT, "layout.json"), "w", encoding="utf-8") as handle:
        json.dump(layout, handle, indent=2, ensure_ascii=False)
    print(f"SFX: {len(sfx_layout)} efectos, {sfx_length:.1f} s")
    print(f"Música: {len(music_layout)} pistas, {music_length:.1f} s")


if __name__ == "__main__":
    main()
