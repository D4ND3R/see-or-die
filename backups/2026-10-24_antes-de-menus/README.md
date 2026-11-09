# Juego del ciego — código del place "Test" (R6)

Juego por rondas con **modos de juego votados**: en casi todos hay un **ciego** (ve el mundo a oscuras por ecolocalización) contra **supervivientes**. Incluye economía (monedas, victorias), tienda (diaria, giros, pases, monedas), habilidades por rareza, armas con skins y emotes. Este repositorio es un espejo de todos los scripts del place de Studio "Test" (placeId 125955100532426), de los assets y de las herramientas para sincronizarlos.

> **Backup previo a esta versión:** `backups/2026-10-24_antes-de-modos/` (copia del proyecto y el place exportado en `.rbxm` por servicio; `LEEME.md` explica cómo restaurar).
>
> **Verificación (2026-10-24, tercera tanda):**
> - `luau-lsp analyze`: sin errores en el código nuevo o modificado. Solo quedan los avisos antiguos de tipos de `VotationManager` y `ClickAnimationModule`.
> - **Probado en Studio (Play, un jugador):**
>   - Ronda completa: votación de mapa, **votación de modo en pantalla**, ronda, **cinemática de ganadores** y **tabla de resultados** (+105 monedas, victoria sumada), vuelta al lobby. Sin errores en consola.
>   - Modos Ceguera total, Infección, Clásico (como ciego y como superviviente), Rey (corona, rey ciego, puños) y Juggernaut (320 de vida, sus 3 habilidades propias).
>   - Equipos y grupos de colisión, monedas del mapa (21 al empezar, se recogen y suman), energía (3 s esprintando → 51/100; quieto vuelve a 100), espada y mina contra el muñeco.
>   - Lobby: inventario de habilidades (equipar/quitar, bloqueado en partida), armas y skins, emotes (rueda con G y animación), tienda diaria, **giro premium con ruleta** y compra de pases (simulados en Studio).
>   - Música de respaldo sonando (biblioteca de Roblox) mientras no subas tus canciones.
> - **Pendiente:** probar con varios jugadores (*Test › Clients and Servers*); crear los pases y productos en el Creator Dashboard y pasarme sus IDs; subir los 5 audios.

---

## 1. Controles

| Acción | Teclado | Mando | Móvil |
|---|---|---|---|
| Correr (gasta energía) | **Shift** (mantener) | L3 | botón «Sprint» |
| **Dash** (energía + 3 s) | **E** | B | botón «Dash» |
| Shift Lock propio | **Ctrl** (pulsar) | R3 | botón «Lock» |
| **Habilidades de tu rol** (2, o 3 con el pase) | **Q, R, T** | X, R1, L1 | botones con su nombre |
| Autodestrucción | mantener su tecla 5 s | — | — |
| **Silbar** (supervivientes) | F | Y | botón «Silbar» |
| **Rueda de emotes** | **G** (1-4 para elegir) | cruceta abajo | — |
| Atacar / disparar | clic | — | toque |
| Lista de jugadores | Tab | — | — |
| Habilidades, Armas, Emotes, Tienda | botones de la izquierda (solo en el lobby) | — | — |

## 2. Ronda y modos de juego

`waiting` → `intermission` (votas el **mapa** pisando las plataformas) → `modevote` (votas el **modo** en pantalla: 3 al azar entre los que admiten ese número de jugadores) → `ingame` → `gameover` (cinemática + resultados) → lobby. El voto de un VIP vale doble en las dos votaciones.

| Modo | Mín. | Reglas | Gana |
|---|---|---|---|
| **Clásico** | 2 | 1 ciego con su arma; supervivientes sin armas | El ciego si no queda nadie; los supervivientes vivos al acabar el tiempo |
| **Infección** | 3 | Quien cae ante el ciego vuelve como ciego (2 ciegos con 8+ jugadores). Los ciegos van en equipo | Los ciegos si no queda nadie; los supervivientes vivos al final |
| **Juggernaut** | 3 | El ciego tiene 200 + 120 de vida por superviviente y 3 habilidades propias más fuertes; los supervivientes llevan su arma | Los supervivientes si lo derrotan; el juggernaut si los elimina o se acaba el tiempo |
| **Ceguera total** | 3 | Todos ciegos, todos contra todos, con arma y habilidades | El último en pie (con tiempo agotado, más eliminaciones) |
| **Rey** | 3 | Un rey ciego al azar. Nadie hace daño: todos llevan puños que empujan; golpear al rey roba la corona (3 s de inmunidad) | Quien sea rey al acabar el tiempo |
| **Pilla-pilla** *(nuevo)* | 3 | El ciego la lleva con los puños; si golpea a alguien, se intercambian (3 s sin poder devolverla) | Todos menos quien la lleve al final |
| **Guerra de ciegos** *(nuevo)* | 4 | Dos equipos (rojo/azul), todos ciegos con arma; ves a tus compañeros en verde | El equipo que quede en pie (con tiempo agotado, el que tenga más vivos) |

- **Daño entre compañeros:** desactivado salvo en los modos donde todos son rivales (`DamageService`, reglas por modo en `GameModes/<Modo>`).
- **Colisiones:** grupos `Team_<equipo>` (`TeamService`). Los del mismo bando se atraviesan; en los equipos que sí se atacan (Rey, Aspirantes, Todos contra todos) chocan.
- **El ciego es más rápido:** ×1,15 en Clásico, Infección, Rey y Pilla-pilla; ×1,05 el juggernaut (atributo `RoleSpeedMultiplier`).
- **Silbido obligatorio** cada 10 s para los supervivientes (también los aspirantes del Rey). Con Fantasma no silban.
- **Fin de ronda:** una cortina cruza la pantalla de quien jugaba o miraba, la cámara recorre el escenario `Workspace › WinnerStage` con los ganadores celebrando (copias de sus personajes) y después sale la tabla: rol, tiempo vivo, eliminaciones, monedas recogidas, premios y total.

## 3. Economía y tienda

- **Monedas** (privadas: solo las ves tú): monedas por el mapa (5 cada una, reaparecen en otro sitio) y premios al terminar la ronda (participar 15, victoria 60, eliminación 15, 10 por minuto vivo, 4 por cada 10 s como rey). Multiplicadores: VIP ×1,2, pase Monedas ×2 y multiplicadores temporales comprados.
- **Victorias**: contador en tu pantalla y en la lista de jugadores para todos.
- **Tienda** (`ShopConfig`, `ShopService`):
  - **Diaria**: 6 ofertas iguales en todos los servidores, cambian a las 00:00 UTC. Común/Poco común solo con monedas (15 % de descuento), Raro/Épico con monedas o Robux, Legendario solo con Robux. Lo que también se vende en otro sitio (emotes del Pack) sale con el precio original tachado.
  - **Habilidades**: giro normal (500 monedas) y premium (Robux) de superviviente y de ciego.
  - **Skins**: giro normal (400 monedas) y premium (Robux).
  - **Probabilidades** normal: 50/30/14/5/1 %; premium: 0/30/38/22/10 %. Si te sale algo que ya tienes, recibes monedas.
  - **Pases**: VIP (voto doble, nombre dorado sobre el personaje y en la lista, +20 % de monedas, skin VIP Dorado, etiqueta [VIP] en el chat), 3 Habilidades, Doble capacidad de emotes, Pack de emotes y **Monedas ×2** (añadido).
  - **Monedas**: paquetes de 500 a 10.000 y multiplicadores ×2 15 min, ×2 1 h, ×3 30 min.
- Todo se guarda en el DataStore `PlayerData_v1` (`DataService`; los datos de la versión anterior se convierten solos y conservas lo que tenías equipado).

## 4. Habilidades (por rareza)

Cada jugador lleva **2 habilidades por rol** a la partida (3 con el pase) y solo puede cambiarlas en el lobby. En el inventario solo se ven las que tienes. El dash ya no es una habilidad y el eco tampoco (el ciego lo hace solo).

| Rareza | Superviviente | Ciego |
|---|---|---|
| Común | Señuelo · Supersalto | Embestida · Mina (40 de daño, máx. 3) |
| Poco común | Sigilo · Adrenalina (+35 % y energía infinita) · Vendaje (+35 de vida) | Grito (−40 % de velocidad 3 s a 30 studs) · Pisotón (empuja y 10 de daño) |
| Raro | Gancho (hasta 90 studs) · Parpadeo (24 studs) | Visión total |
| Épico | Escudo (inmune 5 s, barrera azul que ve también el ciego) · Parry | Autodestrucción (mantener 5 s: 75 de daño alrededor) |
| Legendario | Fantasma (indetectable para el ciego 6 s, +20 % de velocidad) | Terminator (marca en rojo a todos los enemigos 15 s; lo ven todos) |
| Juggernaut | — | Carga brutal · Terremoto · Rugido (las da el modo) |

**Parry:** acierta si el golpe cuerpo a cuerpo llega en el primer medio segundo (aturde al atacante 2,5 s y te da velocidad); si te golpean en el segundo siguiente, recibes el daño y quedas inmovilizado 1,5 s.

De serie tienes Señuelo, Supersalto, Embestida y Mina; el resto sale en los giros y en la tienda diaria.

## 5. Armas, skins y emotes

- **Armas** (`WeaponsConfig`): Puño limpio (de serie), Espada (de serie), Bastón, **Martillo** (añadido: 45 de daño y gran empujón), **Escopeta** (6 perdigones de 9), **Bazuca** (cohete que explota). Las escopetas y bazucas apuntan con la cámara; el servidor decide los impactos. Solo se ven las que tienes y se equipa una (en el lobby). Las recibes en los modos que dan arma.
- **Skins** (`SkinsConfig`, `SkinApplier`): valen para **todas** las armas. Original (de serie), Madera, Carbón, Hielo, Chicle, Neón, Lava, **Salchicha** (tu arma en versión salchicha, del mismo largo y con mostaza), Galaxia, Oro, Diamante, Arcoíris (cambia de color) y VIP Dorado. Con skin, los puños llevan guantes.
- **Emotes** (`EmotesConfig`): animaciones R6 de Roblox (se ven en todos los clientes). De serie: Saludar, Señalar, Reír, Animar; bailes en la tienda y en el Pack de emotes. Se colocan en la rueda (4 huecos, 8 con el pase) y se usan con G; se cortan al moverte o atacar.

## 6. Resto de mecánicas

- **Energía** (`MovementConfig.Stamina`): esprintar gasta 16/s y el dash 20; agotada no esprintas hasta tener 20, y solo se recupera quieto (28/s tras medio segundo).
- **Eco del ciego** (`BlindVision`): ahora nace del **suelo del mapa** bajo el ciego (raycast de 500 studs) y el disco queda justo bajo la superficie, así que no tapa lo que hay debajo al saltar. Compañeros de equipo siempre visibles en verde; los fantasmas no aparecen.
- **Etiquetas sobre la cabeza** (`NameTagClient` + plantilla `ReplicatedStorage › Assets › UI › NameTag`): nombre, equipo con su color e icono, victorias y VIP en dorado. En partida las de los enemigos no atraviesan paredes; el ciego no ve ninguna.
- **Lista de jugadores**: secciones por equipo del modo, Espectadores, Lobby y No juegan, con victorias.
- **Efectos al tocar la interfaz**: todos los botones tienen partículas y sonido (`UiVfxController.AutoBind`).

## 7. Audio y música

- **La música no sonaba porque tus canciones no están subidas.** Mientras tanto suena música con licencia de la biblioteca de Roblox (`AudioConfig.Music.FallbackPlaylists`: DistroKid y APM, válida en cualquier experiencia). En cuanto subas tus audios, suenan los tuyos.
- Los sonidos que no venían en los packs (explosión, escopeta, moneda, gancho, parry, mina, ruleta…) usan sonidos públicos (`AudioConfig.Fallbacks`).
- Para subir tus 5 audios: Studio › **Window › Asset Manager › Bulk Import** con los archivos de `assets/audio/`, copia cada ID y ejecuta `python -I tools/assets/set_audio_ids.py Sfx=<id> Music=<id> Stage1=<id> Stage2=<id> BossFight=<id>` (o pásame los IDs).

## 8. Interfaz y mundo editables en Studio

Todo son instancias: los scripts solo cambian textos, imágenes, visibilidad y tamaños.

| Dónde | Qué |
|---|---|
| `StarterGui › HudGui` | AbilityBar (DashSlot, Slot1-3, WhistleSlot), ForcedWhistle, HealthBar, StaminaBar, StatusBar, Currency (Coins, Wins), Popups, Toasts, Templates |
| `StarterGui › MenuGui` | Menu › InventoryButton, WeaponsButton, EmotesButton, ShopButton, Toggles (música, sonido) |
| `StarterGui › InventoryGui` | habilidades: Sections › Survivor/Blind (Equipped, List), Details, Notice |
| `StarterGui › ArmoryGui` | armas y skins: Tabs, Grid, Details |
| `StarterGui › EmotesGui` | Panel (Slots, Grid) y Wheel (rueda de G) |
| `StarterGui › ShopGui` | Panel (Tabs, Pages), Spin (ruleta y resultado), Templates |
| `StarterGui › ModeVoteGui` | votación del modo |
| `StarterGui › ResultsGui` | Transition, Letterbox (cinemática) y Summary (tabla) |
| `StarterGui › RoundGui`, `PlayerListGui`, `SoundIndicatorGui`, `UiEffectsGui`, `CustomMovementCrosshair` | como antes (RoundGui con el texto del modo, filas con victorias) |
| `ReplicatedStorage › Assets` | UI › NameTag, Coin, Mine, Crown, Rocket, VFX |
| `ServerStorage › Weapons` | Espada, Baston y las nuevas Puno, Martillo, Escopeta, Bazuca |
| `Workspace › WinnerStage` | escenario de ganadores (Pads › Pad1-8, CameraStart, CameraEnd) |

Los crea `tools/ui/run.luau` (kit + `build_ui`, `build_ui_shop`, `build_ui_round`, `tools/world/build_world`). Nunca sobrescribe lo que ya existe salvo que lo pidas en su tabla de regenerar.

## 9. Pendiente de tu parte (placeholders)

| Falta | Dónde se pone | Mientras tanto |
|---|---|---|
| IDs de los 5 **pases** | `ShopConfig.Gamepasses.<X>.Id` | en Studio se simula la compra; en el juego publicado «Próximamente» |
| IDs de los **productos** (monedas, multiplicadores, giros premium, precios de la tienda diaria Daily19…Daily199) | `ShopConfig.Products.<X>.Id` | igual |
| Tus **5 audios** | apartado 7 | música y sonidos de respaldo |
| Sonidos propios de: moneda, compra, ruleta, explosión, escopeta, bazuca, puñetazo, martillo, gancho, parpadeo, curación, parry, aturdido, mina, grito, pisotón, autodestrucción, Terminator, corona robada, infectado | `AudioConfig.Fallbacks` (o súbelos y los añado a SoundLibrary) | sonidos públicos |
| Animaciones de **puñetazo** (R6) | `WeaponsConfig.Puno.Clips` | se usan las del bastón |
| Animaciones de los emotes **Presumir, Sentarse, Girar** | `EmotesConfig` (`Animation`) | no salen en la tienda |
| **Iconos de skins** | `SkinsConfig` | icono del arma teñido |
| **Modelos** de Martillo, Escopeta, Bazuca, corona y moneda | `ServerStorage › Weapons`, `ReplicatedStorage › Assets` | piezas básicas |

## 10. Arquitectura

```
Servidor                                          Clientes
───────────────────────────────────────────────   ───────────────────────────────────────────
Main → TeamService, DataService, LoadoutService,  CustomMovementController (cámara, Shift Lock,
       ShopService, WeaponService, AbilityService,  movimiento + energía, animación, dash)
       RoundModule                                AbilitiesClient (E, Q/R/T, F, HUD)
RoundModule ─ GameModes/<Modo> (reglas)           HudClient (vida, energía, monedas, avisos, menú)
  ├─ ModeVoteService ── RoundRemote ───────────►  ModeVoteClient · CutsceneClient · RoundGuiScript
  ├─ VotationManager, MapManager, CoinService     InventoryClient · ArmoryClient · EmotesClient
  ├─ RoundStats, CutsceneService                  ShopClient (tienda, ruleta)
  └─ DamageService (reglas, escudo, parry, bajas) NameTagClient · WorldFxClient · PlayerListClient
DataService ── DataRemote (perfil privado) ─────►  DataController (copia del perfil)
LoadoutService ◄─ LoadoutRemote (RF) · ShopService ◄─ ShopRemote (RF)
AbilityService ◄─ AbilityRemote · WeaponService ◄─ WeaponRemote ─► WeaponClient (trazadoras)
NoiseService ── NoiseRemote ─► NoiseClient · EffectService ── EffectRemote ─► EffectsClient
```

| Configuración | Dónde (`ReplicatedStorage › Shared › Modules`, salvo indicación) |
|---|---|
| Movimiento, energía, dash, cámara | `ReplicatedStorage › MovementShared › MovementConfig` |
| Habilidades | `AbilitiesConfig` · rarezas en `Rarity` |
| Modos y equipos (lo que se ve) | `ModesConfig` · reglas en `ServerScriptService › Server › Modules › GameModes` |
| Tienda, precios, giros, pases, productos, premios | `ShopConfig` |
| Armas · skins · emotes | `WeaponsConfig` · `SkinsConfig` · `EmotesConfig` |
| Silbido, ruidos, huellas, visión del ciego | `GameplayConfig` |
| Audio · efectos | `AudioConfig` · `EffectsConfig` |
| Tiempos, mínimo de jugadores, prueba en solitario, modo forzado | `ServerScriptService › Server › Main` |
| Generados (no editar): `AssetIds`, `SoundLibrary`, `UiEffectData` | `tools/assets/generate_modules.py` |

## 11. Sincronizar con Studio

1. `python tools/studio_sync_server.py` sirve la carpeta en `127.0.0.1:34873`.
2. Scripts: en Studio (modo Edit) ejecuta `tools/push_to_studio.luau` (p. ej. con `execute_luau` del MCP). Activa `HttpEnabled` solo mientras sincroniza.
3. Interfaz y mundo: `loadstring(HttpService:GetAsync(".../tools/ui/run.luau"))()({ "ui", "shop", "round", "world" }, {})`.
4. Imágenes nuevas: añádelas a `tools/assets/images.json`, `prepare_images.ps1 -OnlyMissing`, súbelas y fusiona los IDs con `merge_uploaded_images.py`; luego `generate_modules.py`.
5. Análisis: `python tools/build_sourcemap.py` y `luau-lsp analyze --definitions=<globalTypes.d.luau> --sourcemap=sourcemap.json src`.
6. **Guarda o publica el place** después: los cambios en Studio no se guardan solos.

## 12. Pruebas recomendadas (varios jugadores)

| # | Prueba | Esperado |
|---|---|---|
| 1 | 3-4 jugadores, votar modo | Gana el más votado (VIP cuenta doble); anuncio de rol según el modo |
| 2 | Clásico: dos supervivientes se cruzan | Se atraviesan; el ciego sí choca con ellos |
| 3 | Infección: el ciego elimina a alguien | Vuelve al mapa como ciego con su arma |
| 4 | Rey: golpear al rey | La corona pasa al atacante (y la ceguera); 3 s de inmunidad |
| 5 | Pilla-pilla | Golpe del ciego = intercambio; al final pierde quien la lleve |
| 6 | Guerra de ciegos | Los compañeros se ven en verde, no se dañan ni chocan |
| 7 | Parry contra un espadazo | Aturde al ciego y da velocidad; fallado, inmoviliza |
| 8 | Escudo, Terminator, mina, autodestrucción | Barrera visible para todos (también el ciego); marcas rojas; daño en área |
| 9 | Fin de ronda | Cinemática para jugadores y espectadores; tabla con datos de cada uno |
| 10 | Tienda con un producto real | Al crear los IDs, la compra entrega el objeto y se guarda |

## 13. Limitaciones

- Las poses procedurales no se ven en el servidor; las hitboxes usan el HumanoidRootPart.
- Más de 31 Highlights no se dibujan (marcas de Terminator, escudos y contornos comparten el límite).
- Las partículas y las etiquetas no se ven con la oscuridad del ciego (solo los Highlights): es intencionado.
- `MovementSanity` solo registra avisos (`Server.Action = "Log"`).
- La tienda diaria usa un producto por precio: si alguien paga cuando la oferta ya cambió, recibe monedas a cambio.
- Licencias: música externa CC0 (Juhani Junkala), 19 texturas CC0 de Kenney, *Free Icon Pack* (gvesster; crédito opcional, sin reventa), música de respaldo de la biblioteca de Roblox; el resto del pack ECHO lo entregaste tú.
