# Juego del ciego — código del place "Test" (R6)

Juego por rondas: un **ciego** (cazador, ve el mundo a oscuras por ecolocalización) contra **supervivientes**. Este repositorio es un espejo de todos los scripts del place de Studio "Test" (placeId 125955100532426), de los assets de los packs y de las herramientas para sincronizarlos.

> **Verificación (2026-10-24, segunda tanda):**
> - `luau-lsp analyze`: sin errores en el código nuevo o modificado. Siguen los avisos de tipos estrictos en `VotationManager` y `ClickAnimationModule`, que no se han tocado.
> - **Probado en Studio (Play, un jugador):**
>   - GUIs creadas en StarterGui y funcionando.
>   - Dash con E: unos 22 studs en vez de 11.
>   - Correr con Shift girando a los lados y Shift Lock con Ctrl.
>   - Eco del ciego con Q.
>   - Silbido obligatorio: el servidor silba solo cada 10 s y silbar con F reinicia la cuenta.
>   - Señuelo, escudo y adrenalina: se activan y caducan.
>   - Inventario: bloqueado en partida; en el lobby se equipa y se guarda.
>   - Fin de ronda con anuncio.
>   - VFX clonados desde `ReplicatedStorage › Assets › VFX`.
>   - Reproducción por regiones (`PlaybackRegion`), probada con un sonido público.
> - **Pendiente:**
>   - **Subir los 5 audios** (apartado 6); hasta entonces solo suenan los sonidos públicos de reserva.
>   - Probar con varios jugadores (*Test › Clients and Servers*).
>   - Probar el escudo bloqueando un golpe real de otro jugador.

---

## 1. Controles

| Acción | Teclado | Mando | Móvil |
|---|---|---|---|
| Correr | **Shift** (mantener) | L3 (alternar) | botón «Sprint» |
| Shift Lock propio | **Ctrl** (pulsar) | R3 | botón «Lock» |
| Caminar | Alt (mantener) | stick poco inclinado | joystick poco inclinado |
| **Habilidad general** (Dash por defecto) | **E** | B | botón con su nombre |
| **Habilidad de tu rol** (solo en partida) | **Q** | X | botón con su nombre |
| **Silbar** (4 s; no el ciego) | F | Y | botón «Silbar» |
| **Inventario** | G o el botón de la izquierda | — | botón |
| Atacar con el arma | clic | — | toque |
| Lista de jugadores | Tab | — | — |

**Por qué cambió correr:** con Ctrl, Studio se quedaba las combinaciones Ctrl+A, Ctrl+D y Ctrl+S (seleccionar todo, duplicar, guardar). El juego no recibía la tecla de girar y Studio robaba el foco, así que después ni te movías. Con las teclas simuladas el código funcionaba bien; el fallo venía de Studio. Ahora Ctrl solo se pulsa para el Shift Lock.

## 2. Mecánicas

### Habilidades e inventario
Hay tres inventarios (`AbilitiesConfig`) y se equipa una habilidad de cada uno. **Solo se cambian en el lobby**: en partida el panel se abre en modo lectura con un candado. Lo comprueba `LoadoutService` en el servidor y se guarda en el DataStore `PlayerData_v1`.

| Inventario | Tecla | Habilidades |
|---|---|---|
| Generales (todos, también en el lobby) | E | **Dash** (10 s) · **Supersalto** (14 s) · **Adrenalina** (+35 % de velocidad 4 s, sin ruido, 20 s) |
| Supervivientes | Q | **Señuelo** (silbido falso donde apuntas, hasta 45 studs, 18 s) · **Sigilo** (6 s sin huellas ni pasos, 25 s) · **Escudo** (bloquea el siguiente golpe en 4 s, 30 s) |
| Ciego | Q | **Eco** (onda de 85 studs, 6 s) · **Visión total** (contorno de todos a menos de 140 studs durante 3 s, 30 s) · **Embestida** (impulso enorme hacia delante, 12 s) |

Cada habilidad se aplica al instante en el cliente (`AbilitiesClient`). El servidor (`AbilityService`) valida que esté equipada, que sea de tu rol y su cooldown. Después pone los atributos que hagan falta (`DashStamp`, `MovementSpeedMultiplier`, `Stealth`, `ShieldUntil`) y emite los ruidos y los efectos. Las habilidades del ciego también suenan para los supervivientes, con indicador de dirección.

### Silbido obligatorio
Los supervivientes en partida tienen el atributo `WhistleDeadline`. Si pasan 10 s sin silbar, **el servidor silba por ellos**; silbar con F reinicia la cuenta. El HUD muestra «SILBIDO EN Xs» y avisa con sonido y latido en los últimos 3 s. El ciego no está obligado. Se ajusta en `GameplayConfig.Whistle` (`ForcedInterval`, `ForcedRoles`, `WarningTime`).

### Dash
Es más fuerte: 95 studs/s durante 0,3 s y fuerza ×2500 (`MovementConfig.Dash`). La física sigue en `DashController`, que ahora sirve para cualquier impulso: el dash, el supersalto (con velocidad vertical) y la embestida (solo hacia delante).

### Resto
- **Visión del ciego** (`BlindVision`): oscuridad total, un eco pasivo cada 3 s y el eco fuerte o la visión total como habilidades. Contornos de jugadores por eco, por ruido o por cercanía. Todo son Highlights (con la oscuridad no se ve nada más; como mucho 31 a la vez).
- **Huellas y pasos** (`FootprintClient`): cada huella suena como un paso según el suelo (piedra, hierba, madera), así que el ciego oye por dónde va la gente. Con Sigilo no hay huellas ni pasos.
- **Ruidos** (`NoiseService` → `NoiseClient`): sonido 3D, efecto e indicador alrededor del centro de la pantalla que gira con la cámara. El señuelo no tiene autor: el ciego no ve a nadie allí.
- **Armas:**
  - Espada para el ciego (34 de daño) y Bastón para los supervivientes (12).
  - Cada golpe tiene su sonido y su efecto de corte, y al acertar se ve el impacto.
  - El escudo bloquea el golpe y se rompe con su efecto.
  - Las armas llevan icono en la barra de herramientas.
- **Barra de vida propia** con aviso de vida baja (sustituye a la de Roblox).
- **Lista de jugadores** por equipos, con icono por sección.
- **Rondas:**
  - Banner de estado arriba, con su barra de tiempo.
  - Anuncio de tu rol al empezar y del ganador al terminar, con victoria o derrota.
  - Pitidos en la cuenta atrás.
  - Efecto al llegar al mapa y al ser eliminado.

## 3. Audio, música y efectos

Todos los recursos salen de los dos zips (`Full.zip` → `echo-reviewed`, y *Free Icon Pack 3.0.1*):

| Controlador (`ReplicatedStorage › Shared › Controllers`) | Qué hace |
|---|---|
| `MusicController` | Banda sonora con fundidos y listas por situación (`AudioConfig.Music.Playlists`): **Lobby** (Whistlewood Plaza, Pick a Playground, One More Round, Stage 1), **Superviviente** (Hide & Giggle, Footsteps in the Fog, Stage 2), **Ciego** (Eyes Wide Open, Footsteps in the Fog) y **Final**, los últimos 30 s (Boss Fight). Además, ambiente de lobby o de mapa. |
| `SfxController` | 47 efectos del pack (habilidades, armas, pasos, rondas, interfaz) en 2D o 3D, con grupos de sonido. |
| `VfxController` | 35 efectos de partículas del pack, como plantillas editables en `ReplicatedStorage › Assets › VFX › Gameplay`. |
| `UiVfxController` | 15 efectos de partículas para la interfaz (foco y pulsación de botones, abrir y cerrar panel, pestaña, equipar, denegado, habilidad lista, cuenta atrás, banner, vida baja, recompensa), más rebote, sacudida y latido. |

Los botones de **música** y **sonido** del menú de la izquierda silencian los grupos `Music` y `SFX`/`UI`/`Ambience` de `SoundService` y se guardan con el jugador.

**Un audio para muchos sonidos:** Roblox reproduce un trozo de un audio con `Sound.PlaybackRegion`, así que en vez de 56 archivos se suben 5:

| Archivo (`assets/audio/`) | Contenido |
|---|---|
| `ECHO_SFX.wav` | los 47 efectos, uno detrás de otro (58 s, sin pérdida) |
| `ECHO_Musica.mp3` | las 6 canciones originales (5,7 min, 7,9 MB) |
| `ECHO_Stage1.ogg`, `ECHO_Stage2.ogg`, `ECHO_BossFight.ogg` | las 3 canciones CC0 de Juhani Junkala, sin modificar |

Dónde empieza cada sonido lo dice `SoundLibrary`, que se genera desde `assets/audio/layout.json`. Volúmenes y listas están en `AudioConfig`. Mientras falte un archivo, sus sonidos no suenan; el silbido, el dash y las armas usan los sonidos públicos de antes.

## 4. Interfaz editable en Studio

Todas las GUIs son instancias de **StarterGui**. Los scripts solo cambian textos, imágenes, visibilidad y tamaños de relleno, así que puedes moverlas, cambiar colores o fuentes, o sustituir imágenes. Si renombras o borras un elemento, el script avisa en la consola.

| ScreenGui | Contenido |
|---|---|
| `HudGui` | `AbilityBar` (GeneralSlot, RoleSlot, WhistleSlot: Icon, Key, Label, Cooldown, Countdown), `ForcedWhistle`, `HealthBar` (Fill, Frame, Label) |
| `RoundGui` | `Top` (Status › Title, Timer › Fill/Frame/TimeLabel), `Announcement` (Character, Title, Subtitle) |
| `MenuGui` | `Menu` › InventoryButton (Label, Lock, Key), MusicButton, SoundButton |
| `InventoryGui` | `Panel` (Title, Close, Tabs › General/Survivor/Blind, Grid, Details, Notice) y `Templates › AbilityCard` |
| `SoundIndicatorGui` | `Container` y `Templates` › Indicator (Arrow), Label (Icon, Text) |
| `PlayerListGui` | `Container` y `Templates` › Section (Header › Icon/Title/Count, List), PlayerRow |
| `UiEffectsGui` | `Overlay` (donde se dibujan las partículas de la interfaz) |
| `CustomMovementCrosshair` | `Dot` (punto central del Shift Lock) |

`tools/ui/build_ui.luau` las crea si faltan y nunca toca las que ya existen, salvo las que pongas en su tabla `REBUILD`. También crea los SoundGroups y la librería de VFX.

## 5. Animaciones

Las animaciones de los modelos eran **KeyframeSequences** sin publicar; `KeyframeClip` las lee directamente y escribe `Motor6D.Transform`.

| Nombre en `ReplicatedStorage › Shared › Animations` | Origen | Uso |
|---|---|---|
| `Walk` | THE ANIMS › `Walk_Animation_V3` | caminar (7 studs por ciclo) |
| `Run` | BestRunAnimR6 › `Run3 [by Newb1e27]` | correr y esprintar |
| `RunAlt` | THE ANIMS › `Running_Animation` | alternativa: `Clips.Run.Name = "RunAlt"` |
| `DashForward`, `DashForwardAlt`, `DashBack`, `DashLeft`, `DashRight` | Dash pack | dash por dirección |
| `Attack1`…`Attack5` | Dash pack › `Combat` | golpes: Espada 1-2-3, Bastón 4-5 |

**Caminar hacia delante en todas las direcciones:** `MovementConfig.Animation.Clips.ForwardForAllDirections = true`. De lado y hacia atrás (con Shift Lock) se usa el clip frontal tal cual, sin la zancada lateral procedural ni el ciclo invertido. Ponlo a `false` para volver a lo anterior.

## 6. Subir el audio (falta)

Desde aquí solo se pueden subir imágenes: la API de Studio no permite crear audio a partir de un archivo. Para subir el audio:

1. En Studio: **Window › Asset Manager › Bulk Import** y elige los 5 archivos de `assets/audio/`. Como el place es del grupo, se suben a nombre del grupo.
2. Copia el ID de cada uno (clic derecho › *Copy Asset ID*).
3. Ejecuta:
   ```
   python -I tools/assets/set_audio_ids.py Sfx=<id> Music=<id> Stage1=<id> Stage2=<id> BossFight=<id>
   ```
   Si lo prefieres, pásame los IDs y lo hago yo.
4. Sube `SoundLibrary` a Studio (apartado 9).

Las 49 imágenes de la interfaz y las 22 texturas de partículas ya están subidas (cuenta holandaspeelman2). Sus IDs están en `assets/asset-ids.json`, de donde se genera `AssetIds`.

## 7. Arquitectura

```
Servidor                                     Clientes
───────────────────────────────────────────  ─────────────────────────────────────────────
Main → GameConfig, LoadoutService,           CustomMovementController (cámara, Shift Lock,
       AbilityService, RoundModule             movimiento, animación, DashController)
RoundModule ── PlayerManager ──atributos──►  AbilitiesClient (E/Q/F, HUD, silbido obligatorio)
  │            Role/Status/Alive/Blind       InventoryClient (inventario) · HudClient (vida,
  ├─ VotationManager, MapManager               música/sonido) · EffectsClient (efectos remotos,
  └─ WeaponService → WeaponModule/Hitbox       eliminaciones, saltos) · RoundGuiScript
LoadoutService ◄─ LoadoutRemote (RF) ───────  InventoryClient, HudClient
AbilityService ◄─ AbilityRemote ────────────  AbilitiesClient
  ├─ NoiseService ── NoiseRemote ──────────►  NoiseClient (sonido + efecto + indicador)
  └─ EffectService ─ EffectRemote ─────────►  EffectsClient
MovementSanity                               FootprintClient (huellas + pasos), WeaponClient,
                                             BlindVisionClient, PlayerListClient
```

| Configuración | Dónde |
|---|---|
| Movimiento, cámara, Shift Lock, física del dash, clips | `ReplicatedStorage › MovementShared › MovementConfig` |
| Habilidades e inventarios | `ReplicatedStorage › Shared › Modules › AbilitiesConfig` |
| Silbido (y obligatorio), ruidos, indicador, huellas, visión del ciego | `… › Modules › GameplayConfig` |
| Volúmenes, listas de música, pasos, sonidos de reserva | `… › Modules › AudioConfig` |
| Efectos que manda el servidor (VFX + sonido) | `… › Modules › EffectsConfig` |
| Armas | `… › Modules › WeaponsConfig` |
| Tiempos de ronda, mínimo de jugadores, arma por rol, prueba en solitario | `ServerScriptService › Server › Main` |
| Generados (no editar): `AssetIds`, `SoundLibrary`, `UiEffectData` | `tools/assets/generate_modules.py` |

## 8. Estructura en Studio

```
ReplicatedStorage
  MovementShared › MovementConfig
  Shared › Modules › GameplayConfig, AbilitiesConfig, AudioConfig, EffectsConfig, WeaponsConfig,
                     BlindVision, AssetIds, SoundLibrary, UiEffectData, ClickAnimationModule
  Shared › Controllers › SfxController, MusicController, VfxController, UiVfxController
  Shared › Remotes › ChangeStateRemote (RF), RoundGuiRemote, AbilityRemote, NoiseRemote,
                     EffectRemote, LoadoutRemote (RF)
  Shared › Animations › (KeyframeSequences)
  Assets › VFX › Gameplay › (35 efectos)
ServerScriptService
  MovementSanity · Server › Main
  Server › Modules › RoundModule, PlayerManager, GameConfig, GameState, MapManager,
                     VotationManager, AbilityService, LoadoutService, NoiseService,
                     EffectService, WeaponService, WeaponModule › HitboxModule
ServerStorage › Weapons › Espada, Baston · AnimationSources · Maps · RBX_ANIMSAVES
SoundService › Music, Ambience, SFX, UI (SoundGroups)
StarterPlayer (EnableMouseLockOption = false)
  StarterCharacterScripts › Animate (vacío)
  StarterPlayerScripts › CustomMovementController › Modules › (…)
  StarterPlayerScripts › Client › BlindVisionClient, AbilitiesClient, InventoryClient,
      HudClient, EffectsClient, NoiseClient, FootprintClient, WeaponClient,
      PlayerListClient, Client › RoundGuiScript
StarterGui › Gui (GuiManager, GeneralGui), HudGui, RoundGui, MenuGui, InventoryGui,
             SoundIndicatorGui, PlayerListGui, UiEffectsGui, CustomMovementCrosshair
```

## 9. Sincronizar con Studio

La fuente de verdad es el place. `src/` es un espejo y `tools/studio-manifest.json` dice qué archivo va en cada instancia (`push: false` = solo espejo).

1. `python tools/studio_sync_server.py` sirve la carpeta en `127.0.0.1:34873`.
2. En Studio (modo Edit), ejecuta el contenido de `tools/push_to_studio.luau` (p. ej. con `execute_luau` del MCP). Activa `HttpService.HttpEnabled` solo mientras sincroniza y lo restaura.
3. GUIs, SoundGroups y VFX: ejecuta `tools/ui/build_ui.luau` de la misma forma. También funciona descargándolo con `HttpService` y `loadstring`.
4. Assets:
   - `tools/assets/prepare_images.ps1` redimensiona las imágenes (lista en `images.json`).
   - `build_audio.py` y `encode_mp3.ps1` arman los paquetes de audio.
   - `generate_modules.py` regenera los módulos de datos.
5. Análisis estático: `python tools/build_sourcemap.py` y luego `luau-lsp analyze --definitions=<globalTypes.d.luau> --sourcemap=sourcemap.json src`.

## 10. Pruebas recomendadas (varios jugadores)

| # | Prueba | Resultado esperado |
|---|---|---|
| 1 | Clients and Servers con 3 jugadores | Un ciego (oscuridad, Espada, Eco con Q) y dos supervivientes (Bastón, Señuelo con Q); anuncio de rol |
| 2 | Un superviviente no silba en 10 s | Silba solo; los demás oyen el silbido y ven el indicador; el ciego ve su contorno rojo |
| 3 | Superviviente camina cerca del ciego | El ciego ve huellas brillando y oye los pasos |
| 4 | Superviviente usa Sigilo y camina | Sin huellas ni pasos durante 6 s |
| 5 | Superviviente con Escudo recibe un espadazo | No pierde vida; se ve y se oye el escudo romperse |
| 6 | El ciego usa Visión total | Ve a todos a menos de 140 studs; los supervivientes oyen el sonido |
| 7 | Señuelo lejos del superviviente | Todos oyen un silbido allí; el ciego no ve a nadie |
| 8 | Inventario en partida y en el lobby | En partida candado y «BLOQUEADA»; en el lobby se equipa y se guarda al volver a entrar |
| 9 | Botones de música y sonido | Silencian al momento y se recuerdan |

## 11. Limitaciones

- Las poses procedurales no se ven en el servidor (`Motor6D.Transform` no se replica); las hitboxes usan el HumanoidRootPart.
- Más de 31 Highlights no se dibujan; el presupuesto de `GameplayConfig.BlindVision` ya lo respeta.
- Las partículas no se ven con la oscuridad del ciego (solo se ven los Highlights). Es intencionado: el ciego se guía por el sonido.
- `MovementSanity` solo registra avisos (`Server.Action = "Log"`).
- Emotes de chat no disponibles: el `Animate` de Roblox está desactivado.
- Licencias:
  - La música externa es CC0 (Juhani Junkala, `assets/audio/AUTHOR-INFO-Juhani-Junkala.txt`).
  - 19 texturas son CC0 de Kenney (`assets/vfx/LICENSE-Kenney.txt`).
  - El *Free Icon Pack* (gvesster) permite usarlo en juegos comerciales. El crédito a @gvesster es opcional y no se pueden revender los iconos.
  - El resto del pack ECHO (UI, SFX y canciones originales) es material que entregaste tú.
