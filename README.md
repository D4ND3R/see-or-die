# SEE OR DIE — código del place "Test" (R6)

Juego por rondas con **modos de juego votados**: en casi todos hay un **ciego** (ve el mundo a oscuras por ecolocalización) contra **supervivientes**. Incluye economía (monedas, victorias), tienda (diaria, giros, pases, monedas), habilidades por rareza, armas con skins y emotes. Este repositorio es un espejo de todos los scripts del place de Studio "Test" (placeId 125955100532426), de los assets y de las herramientas para sincronizarlos.

> **Backups:** `backups/2026-10-24_antes-de-menus/` (antes de esta versión) y `backups/2026-10-24_antes-de-modos/` (la anterior). Copia del proyecto y el place exportado en `.rbxm` por servicio; `LEEME.md` explica cómo restaurar.
>
> **Verificación (2026-10-25, séptima tanda: carpeta Settings, anti-trampas, correcciones, tablas globales, reloj, botón del arma y crecimiento centrado):**
> - `luau-lsp analyze`: sin errores ni avisos nuevos en todo `src` (quedan los antiguos de `VotationManager`, `ClickAnimationModule` y `LoadCharacter`).
> - **Probado en Studio (Play, un jugador):**
>   - `ReplicatedStorage › Settings` con las 18 configuraciones; ningún script de Studio usa ya las rutas viejas.
>   - Sin barra de energía; habilidades en vertical a la derecha; botón del arma abajo a la izquierda: la tecla C saca la espada (borde dorado).
>   - Reloj: la manecilla marca 124° a los 62 s de una ronda de 180 s; el sector de color es el tiempo que queda (comprobado a 124° y 250°).
>   - Al crecer, el centro no se mueve (botón ✕ anclado a la derecha: 0,15 px; mosaico del MENU: 0 px).
>   - LEADERBOARDS desde STATS con datos reales del OrderedDataStore (#1 D4ND3R, 9 victorias, tu fila resaltada).
>   - Tienda: las tarjetas de pases, giros y paquetes son instancias de Studio; Q/E cambian de pestaña sin hacer dash.
>   - Corrección: con la votación abierta, ponerse «Not playing» la cierra (y quita el desenfoque y el voto).
>   - Anti-trampas: correr, saltar y hacer dash no suman puntos; un teletransporte de 120 studs desde el cliente se detecta y te devuelve a tu sitio; flotar 4 s en el aire se detecta y te baja al suelo.
>   - Engranaje nuevo en los 7 sitios donde estaba la tuerca; 5 emisores de remolino borrados.
> - **Sin probar (hace falta más de un jugador o el juego publicado):** expulsiones reales (en Studio solo se registran), quien abandona la partida sin ver la cinemática.
>
> **Verificación (2026-10-25, sexta tanda: inglés, nueva distribución, hotbar, ragdoll, transiciones y animaciones):**
> - `luau-lsp analyze`: sin errores en lo nuevo o modificado (quedan los avisos antiguos de `VotationManager` y los de `LoadCharacter`).
> - **Probado en Studio (Play, un jugador):**
>   - Menú principal con logo y personajes a la izquierda y botones a la derecha; PLAY → la cámara vuela por encima de los árboles (cima a 266 studs, copas a 260) hasta detrás del personaje y el HUD entra después.
>   - Barra izquierda MENU (M) / SHOP (B) y botones pequeños; monedas y victorias arriba en el centro con +; paneles con Volver naranja ◀ y Cerrar rojo ✕; tienda con Q/E.
>   - Votación de modo en cartas sobre el fondo desenfocado → cortina «GET READY!» → carga → cortina «GO!» → partida (registro: de 12,0 s a 16,1 s).
>   - Hotbar: el arma o los puños salen en 3D dentro de su ranura, suben con borde dorado al sacarlos (tecla 1) y aparece su nombre.
>   - Muerte: ragdoll (5 rótulas, grupo «Ragdoll») y, en el lobby, cortina «OUCH!» a los 1,6 s que se quita al reaparecer. «Go to lobby» en partida: cortina «BACK TO THE LOBBY» y vuelta al lobby.
>   - Ningún texto en español en las instancias de StarterGui, ReplicatedFirst, ReplicatedStorage, Workspace ni ServerStorage.
> - **Sin probar (hace falta más de un jugador):** el empujón del ragdoll según quién te mata y la cortina de muerte en los modos con reaparición.
>
> **Verificación (2026-10-25, quinta tanda: botón de Ajustes, vacío/limbo y efectos de la interfaz):**
> - `luau-lsp analyze`: sin errores en lo modificado.
> - **Probado en Studio (Play, un jugador):**
>   - Botón «Ajustes» en la barra lateral, en el lobby y en partida; la barra se encoge sola si no cabe (0,93 en la ventana de Studio).
>   - Partículas de los botones dentro de su propio GUI, justo sobre el botón; el panel MENÚ ya no lanza partículas en el centro.
>   - Caída al vacío en **Rey** (reaparece en el mapa a los 2 s) y en **Clásico** (muere a los 0,6 s, queda eliminado y reaparece en el lobby a los 4,6 s).
>   - Aviso «Stuck» del cliente: el servidor lo mata y reaparece.
>
> **Verificación (2026-10-24, cuarta tanda: menús, pantallas de carga y arreglos):**
> - `luau-lsp analyze`: sin errores en el código nuevo o modificado (solo los avisos antiguos de `VotationManager` y `ClickAnimationModule`).
> - **Probado en Studio (Play, un jugador):** pantalla de carga → menú principal → Ajustes (se aplican y se guardan) → JUGAR (vuelve el HUD) → votación de modo (salen modos distintos) → **pantalla de carga de la partida** con el jugador congelado en el mapa → ronda → **caída al vacío** (muere al instante, queda eliminado y reaparece en el lobby) → **«Ir al lobby»** (dos pulsaciones) → fin de ronda con la oscuridad del ciego quitada → vuelta al lobby. MENÚ → Habilidades → Volver; candados en partida. Sin errores en consola.
> - **Sin probar (hace falta más de un jugador):** espectear, robar la corona y que el rey se vaya, pilla-pilla, infección y colisiones entre compañeros.

---

## 1. Controles

| Acción | Teclado | Mando | Móvil |
|---|---|---|---|
| Correr | **Shift** (mantener) | L3 | botón «Sprint» |
| **Dash** (3 s de enfriamiento) | **E** | B | botón «Dash» |
| Shift Lock propio | **Ctrl** (pulsar) | R3 | botón «Lock» |
| **Habilidades de tu rol** (2, o 3 con el pase) | **Q, R, T** | X, R1, L1 | botones con su nombre |
| Autodestrucción | mantener su tecla 5 s | — | — |
| **Silbar** (supervivientes) | F | Y | botón «Silbar» |
| **Rueda de emotes** | **G** (1-4 para elegir) | cruceta abajo | — |
| Atacar / disparar | clic | — | toque |
| Lista de jugadores | Tab | — | — |
| **Sacar / guardar el arma** (o los puños) | **C** o el botón de abajo a la izquierda | cruceta ← | toque en el botón |
| **MENU** (Abilities, Weapons, Emotes, Shop, Passes, Coins, Stats, Settings, Credits) | **M** o el mosaico MENU de la izquierda | — | mosaico |
| **SHOP** (solo en el lobby) | **B** o el mosaico SHOP; dentro, **Q / E** cambian de pestaña | — | mosaico |
| Comprar monedas | botón **+** junto a las monedas (solo en el lobby) | — | botón |
| **Playing / Not playing** | botón pequeño de la izquierda (solo en el lobby): con «Not playing» no entras en las rondas | — | — |
| **Spectate** | botón pequeño «Spectate» (en el lobby mientras se juega); ← → cambian de jugador | cruceta | botones |
| **Go to lobby** | botón pequeño en partida (pulsar dos veces) | — | — |
| **Settings** | botón pequeño de la izquierda (siempre), o desde el MENU y el menú principal | — | — |

Con un panel abierto, el teclado no lanza habilidades ni el dash (Q/E son de la tienda).

## 2. Ronda y modos de juego

Al entrar: **pantalla de carga** (precarga de imágenes, sonidos y animaciones) → **menú principal** (JUGAR, AJUSTES, CRÉDITOS). Mientras estás en el menú principal no te meten en las rondas.

`waiting` → `intermission` (votas el **mapa** pisando las plataformas) → `modevote` (votas el **modo** en pantalla: 3 al azar) → **`loading`** (todos ya están en el mapa, **congelados**, con una pantalla de carga hasta que sus clientes confirman que tienen el mapa entero, máx. `MATCH_LOADING_TIMEOUT` = 15 s) → `ingame` → `gameover` (cinemática + resultados) → lobby. El voto de un VIP vale doble en las dos votaciones.

**Todos los modos funcionan desde 2 jugadores** (antes casi todos pedían 3 o 4: por eso en el juego publicado solo salía Clásico).

| Modo | Mín. | Reglas | Gana |
|---|---|---|---|
| **Clásico** | 2 | 1 ciego con su arma; supervivientes sin armas | El ciego si no queda nadie; los supervivientes vivos al acabar el tiempo |
| **Infección** | 2 | Quien cae ante el ciego vuelve como ciego (2 ciegos con 8+ jugadores). Los ciegos van en equipo | Los ciegos si no queda nadie; los supervivientes vivos al final |
| **Juggernaut** | 2 | El ciego tiene 200 + 120 de vida por superviviente y 3 habilidades propias más fuertes; los supervivientes llevan su arma | Los supervivientes si lo derrotan; el juggernaut si los elimina o se acaba el tiempo |
| **Ceguera total** | 2 | Todos ciegos, todos contra todos, con arma y habilidades | El último en pie (con tiempo agotado, más eliminaciones) |
| **Rey** | 2 | Un rey ciego al azar. Nadie hace daño: todos llevan puños que empujan; golpear al rey roba la corona (3 s de inmunidad) | Quien sea rey al acabar el tiempo |
| **Pilla-pilla** | 2 | El ciego la lleva con los puños; si golpea a alguien, se intercambian (3 s sin poder devolverla) | Todos menos quien la lleve al final |
| **Guerra de ciegos** | 2 | Dos equipos (rojo/azul), todos ciegos con arma; ves a tus compañeros en verde | El equipo que quede en pie (con tiempo agotado, el que tenga más vivos) |

- **Daño entre compañeros:** desactivado salvo en los modos donde todos son rivales (`DamageService`, reglas por modo en `GameModes/<Modo>`).
- **Colisiones:** grupos `Team_<equipo>` (`TeamService`). Los del mismo bando se atraviesan; en los equipos que sí se atacan (Rey, Aspirantes, Todos contra todos) chocan.
- **El ciego es más rápido:** ×1,15 en Clásico, Infección, Rey y Pilla-pilla; ×1,05 el juggernaut (atributo `RoleSpeedMultiplier`).
- **Silbido obligatorio** cada 10 s para los supervivientes (también los aspirantes del Rey). Con Fantasma no silban.
- **Ir al lobby:** en partida sale el botón; cuenta como eliminado, no puedes ganar ni cobras el premio de participar. Si se va el rey o quien la lleva, pasa a otro; si solo queda uno, la ronda acaba.
- **Fin de ronda:** se quita la oscuridad del ciego (para que vea su victoria); una cortina cruza la pantalla de quien jugaba o miraba, la cámara recorre el escenario `Workspace › WinnerStage` con los ganadores celebrando (copias de sus personajes) y después sale la tabla: rol, tiempo vivo, eliminaciones, monedas recogidas, premios y total.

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
| Poco común | Sigilo · Adrenalina (+35 % de velocidad) · Vendaje (+35 de vida) | Grito (−40 % de velocidad 3 s a 30 studs) · Pisotón (empuja y 10 de daño) |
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

- **Sin energía**: se quitó la barra de energía; esprintar no gasta nada. Solo las habilidades y el dash tienen enfriamiento.
- **Vacío y limbo** (`SafetyService` + `SafetyClient`):
  - Quien cae 40 studs por debajo del mapa (o del lobby) muere al instante, así siempre se trata como una muerte normal. Se mira en cada frame y nunca por debajo de −1000 (Roblox borra las piezas a −2000).
  - Un personaje vivo sin `HumanoidRootPart` durante 1 s muere.
  - Si en la pantalla del jugador el personaje cayó o perdió las piezas pero el servidor aún lo da por vivo, el cliente avisa (`RoundRemote` «Stuck») y muere también en el servidor.
  - Si alguien pasa **6 s** sin personaje vivo, se le elimina de la ronda y se le da uno nuevo.
  - Cada paso de la muerte va protegido: aunque falle uno, la reaparición se programa igual.
  - Los modos que reaparecen (Rey, Pilla-pilla, Infección) ya no devuelven a nadie al mapa si la ronda ha terminado.
- **Mapas:** todas sus piezas están ancladas y con colisión (salvo las invisibles y los marcadores de aparición). Se colocan lejos del lobby (`MAP_POSITION` en `RoundModule`, x = 2500) y se desactivó `StreamingEnabled` (con streaming el mapa podía no haber llegado al cliente al teletransportarte).
- **Eco del ciego** (`BlindVision`): ahora nace del **suelo del mapa** bajo el ciego (raycast de 500 studs) y el disco queda justo bajo la superficie, así que no tapa lo que hay debajo al saltar. Compañeros de equipo siempre visibles en verde; los fantasmas no aparecen.
- **Etiquetas sobre la cabeza** (`NameTagClient` + plantilla `ReplicatedStorage › Assets › UI › NameTag`): nombre, equipo con su color e icono, victorias y VIP en dorado. En partida las de los enemigos no atraviesan paredes; el ciego no ve ninguna.
- **Lista de jugadores**: secciones por equipo del modo, Espectadores, Lobby y No juegan, con victorias.
- **Al tocar cualquier botón** (`UiVfxController.AutoBind` + `BindButton`): se aplasta y rebota, sale un **anillo** que se expande desde su borde con **destellos alrededor** (`UiVfxController.Ring`) y **siempre suena algo**: si el script del botón no pone su propio sonido en ese momento, suena el clic (`UIPress`). Al pasar el ratón crece y suena un clic suave.
  - Antes el foco y los paneles no sonaban: sus sonidos solo existían en el pack sin subir. Ahora tienen sonidos públicos de reserva (`AudioConfig.Fallbacks`: «Cartoon Pop», «Whoosh»…).
  - Los efectos se dibujan dentro del mismo ScreenGui que el botón, así que salen justo sobre él y se ocultan con él; si el botón no se ve, no salen.
- **Animaciones** (`UiAnimator` + `UiAnimClient`): se configuran con **atributos en Studio**, sin tocar scripts:
  - `Anim` = `Bob`, `Float`, `Wiggle`, `Breathe`, `Spin`, `Shine`, `Glow` (se pueden juntar con comas), con `AnimSpeed` y `AnimAmount`.
  - `Entrance` = `Left`, `Right`, `Top`, `Bottom` o `Pop` (con `EntranceDelay`): entra así cada vez que su GUI se enciende.
  - Ya puestos: iconos que se menean (mosaicos, monedas, victorias), brillos que cruzan MENU, SHOP, PLAY, EQUIP y los mosaicos del MENU, personajes del menú principal flotando, el HUD entrando desde los bordes, paneles que se abren con rebote y cuyas tarjetas aparecen una tras otra, contadores de votos que rebotan, el botón del arma al sacarla, el reloj en los últimos segundos.
- **Botón del arma** (`WeaponSlotClient`, `HudGui › WeaponSlot`, abajo a la izquierda; sustituye a la mochila de Roblox, que queda apagada siempre): mismo estilo que los botones de habilidad. Tecla **C** para sacarla o guardarla; borde del color de la rareza (dorado en la mano), sombra de enfriamiento y su nombre. Cómo se ve lo dicen los atributos `Item*` de la Tool (`WeaponService`).
- **Barra de habilidades en vertical** abajo a la derecha (cuadrícula de una columna).
- **Reloj de la ronda** (`RoundGui › Top › Timer › Clock`, donde estaba la barra del tiempo): la manecilla da **una vuelta entera en lo que dura la fase** (votaciones, carga, partida, final) y el sector de color es el tiempo que queda (verde → amarillo → rojo); el texto del tiempo sigue al lado. El servidor publica `PhaseDuration` y `PhaseEndsAt` en el Workspace.
- **Crecer desde el centro**: al pasar el ratón o pulsar, todo crece desde su centro (`UiVfxController.ScaleTo`). Roblox escala desde el AnchorPoint, así que en los elementos sueltos se compensa la posición; las listas de botones pasaron a cuadrículas (en una cuadrícula se crece desde el centro de la celda sin empujar a los vecinos). Si aún queda algún botón dentro de una lista, en vez de crecer se ladea un poco.
- **Sin remolinos**: se quitó la textura de remolino de todos los efectos (interfaz y juego) y el efecto circular al pasar el ratón.
- **Engranaje** en vez de la tuerca para los ajustes (`IconSettings` = `IconGear`, dibujado con `tools/assets/draw_icons_v4.ps1`).
- **Anti-trampas** (`AntiCheatService`, ajustes en `Settings › AntiCheatConfig`): no se fía del cliente; mide en el servidor la velocidad, los saltos de posición, el tiempo en el aire, la velocidad de subida y si atraviesas paredes ancladas, y cuántas veces por segundo disparas cada RemoteEvent (y limita los RemoteFunction). Cada infracción suma puntos que se perdonan con el tiempo; primero **te devuelve a tu última posición válida** y solo con muchos puntos **expulsa**. Sin bans permanentes (el temporal está apagado). Las ventanas en las que el servidor te mueve (dash, empujones, teletransportes, gancho: atributos `DashStamp`, `TeleportedAt`, `MovementGraceUntil`), el ragdoll y el congelado no cuentan. En Studio solo registra. Daño, enfriamientos, monedas y compras ya los decide el servidor. No se puede impedir lo que es solo visual en el cliente (p. ej. quitarse la oscuridad del ciego).
- **Correcciones** (`CorrectionService` en el servidor + `CorrectionController` en el cliente): si dejas de cumplir lo que hacía falta para algo, se cancela. Ya incluye: al ponerte «Not playing» (o volver al menú) se borra tu voto del mapa y del modo y se cierra la votación (quien no juega ni la ve: el estado dice «YOU'RE NOT PLAYING»); quien sale con «Back to lobby» no ve la cinemática ni la tabla de los ganadores; un emote se corta si te congelan o aturden. Para añadir más: `CorrectionService.Begin(...)` / `CorrectionController.Guard(...)`.
- **Tablas globales** (`GlobalStatsService` + `LeaderboardClient`, `Settings › LeaderboardsConfig`): victorias, eliminaciones, monedas ganadas y rondas jugadas de todos los servidores (OrderedDataStore). Se abren desde el mosaico **STATS** del MENU; cada fila con puesto (oro, plata, bronce), cara, nombre y valor; tu fila resaltada y tu propio valor abajo.
- **Ragdoll** (`RagdollService`): al morir el cuerpo se desploma con rótulas en cuello, hombros y caderas, sale despedido desde quien te mató y no estorba a los vivos (grupo de colisión `Ragdoll`). También el muñeco de pruebas de Studio.
- **Pantallas de transición** (`TransitionController` + `TransitionClient`, GUI `TransitionGui`): una cortina inclinada con rayas y el logo tapa la pantalla:
  - al entrar en la partida («GET READY!», la quita la pantalla de carga) y al empezar la ronda («GO!»),
  - al volver al lobby al acabar la ronda y con «Go to lobby» («BACK TO THE LOBBY»),
  - al morir: primero se ve el ragdoll 1,6 s y después la cortina («ELIMINATED!» u «OUCH!») hasta que reapareces.
  Nunca se queda puesta: se quita sola como mucho a los 10 s (20 s si la pide el servidor).
- **Menú principal → PLAY**: el menú sale deslizándose y la cámara **vuela en curva por encima de árboles y tejados** (mide su altura con rayos) hasta detrás de tu personaje (`CameraController.BlendFrom`); el HUD entra al llegar.

## 7. Audio y música

- **La música no sonaba porque tus canciones no están subidas.** Mientras tanto suena música con licencia de la biblioteca de Roblox (`AudioConfig.Music.FallbackPlaylists`: DistroKid y APM, válida en cualquier experiencia). En cuanto subas tus audios, suenan los tuyos.
- Los sonidos que no venían en los packs (explosión, escopeta, moneda, gancho, parry, mina, ruleta…) usan sonidos públicos (`AudioConfig.Fallbacks`).
- Para subir tus 5 audios: Studio › **Window › Asset Manager › Bulk Import** con los archivos de `assets/audio/`, copia cada ID y ejecuta `python -I tools/assets/set_audio_ids.py Sfx=<id> Music=<id> Stage1=<id> Stage2=<id> BossFight=<id>` (o pásame los IDs).

## 8. Interfaz y mundo editables en Studio

Todo son instancias: los scripts solo cambian textos, imágenes, visibilidad y tamaños.

**Distribución** (referencias de Super Bomb Survival y Untitled Tag Game, carpeta `references/`): mosaicos grandes **MENU** y **SHOP** con su tecla a la izquierda y botones pequeños debajo; monedas y victorias arriba en el centro con el estado de la ronda debajo; el reloj de la ronda donde pusiste el temporizador (arriba a la izquierda); vida abajo en el centro; botón del arma abajo a la izquierda; habilidades en vertical abajo a la derecha; jugadores arriba a la derecha; votación de modo en **cartas** sobre el fondo desenfocado; menú principal con el logo y los personajes a la izquierda y los botones grandes a la derecha.

**Estilo de los paneles**: fondo azul marino con rayas, cabecera con **Volver** naranja ◀ (al MENU), título con migas (`MENU ▶ ABILITIES`, `SHOP ▶ PASSES`) y **Cerrar** rojo ✕ (símbolos dibujados con `tools/assets/draw_glyphs.ps1`); cuadrículas sobre fondo melocotón con tarjetas que llevan la rareza arriba a la izquierda; columna de detalles con el botón verde EQUIPAR; botones de color abajo para saltar a otra sección. **Barra de vida** inclinada como la referencia (corazón y número en el centro), dibujadas con `tools/assets/draw_hud_images.ps1`.

| Dónde | Qué |
|---|---|
| `ReplicatedFirst › LoadingGui` + `LoadingScreen` | pantalla de carga al entrar |
| `StarterGui › MainMenuGui` | menú principal (Left › Title, Subtitle, Buttons › Play/Settings/Credits, Players, Version · Blind · Survivor). Pon una parte llamada `Workspace › MenuCamera` para elegir el plano; si no, la cámara gira sobre el lobby |
| `StarterGui › MenuGui` | Menu (MenuButton y ShopButton grandes con su tecla, y **Row** con ParticipateButton, SettingsButton, SpectateButton y LobbyButton) y **Hub** (panel MENU con los mosaicos). En pantallas bajas `MenuClient` encoge la barra con el UIScale `FitScale` |
| `StarterGui › HudGui` | AbilityBar, ForcedWhistle, HealthBar / StaminaBar, StatusBar, **Currency** (Coins con Icon, Amount, Boost y el botón **Plus**; Wins), Popups, Toasts |
| `StarterGui › HudGui › WeaponSlot` | botón del arma (copia de un botón de habilidad + UIStroke «Equipped») |
| `StarterGui › LeaderboardGui` | Panel (Tabs con un botón por tabla: atributo BoardId · List · Footer › Status, Mine) y Templates › Row (Rank, Avatar, Name, Value, Highlight) |
| `StarterGui › TransitionGui` | Wipe (cortina inclinada: Stripes, EdgeA, EdgeB) y Content (Icon, Logo, Text, Sub) |
| `StarterGui › InventoryGui` | Habilidades: Tabs (Superviviente/Ciego), Sections (Equipped Q/R/T, List), Details, PassPromo, atajos |
| `StarterGui › ArmoryGui` · `EmotesGui` · `ShopGui` | Armas/skins · emotes (rueda 1 y 2) y la rueda de G · tienda con pestañas de color |
| `StarterGui › SettingsGui` · `CreditsGui` | Ajustes (filas desde `SettingsConfig`) · Créditos (`CreditsConfig`) |
| `StarterGui › MatchLoadingGui` · `SpectateGui` | carga al empezar la partida · barra de espectear |
| `StarterGui › ModeVoteGui` | votación del modo: Shade, Panel (Title, TimerBox, Options, Hint) y la carta ModeCard (Inset, Icon, Name, Description, Votes, CountTop, CountBottom) |
| `StarterGui › ResultsGui` | Transition, Letterbox (cinemática) y Summary (tabla) |
| `StarterGui › RoundGui` | Top (Status, Mode, Timer › Clock: Face, Sector › Left/Right › Disc, Ticks, HandPivot › Hand, Cap · TimeLabel) y Announcement |
| `StarterGui › ShopGui › Pages` | las tarjetas de giros (Abilities, Skins), pases (Passes) y paquetes (Currency) son instancias con los atributos SpinId / PassId / ProductId: cambia su texto, icono y orden aquí; el precio sale de `Settings › ShopConfig` |
| `StarterGui › PlayerListGui`, `SoundIndicatorGui`, `UiEffectsGui`, `CustomMovementCrosshair` | como antes |
| `ReplicatedStorage › Assets` | UI › NameTag, Coin, Mine, Crown, Rocket, VFX |
| `ServerStorage › Weapons` | Espada, Baston, Puno, Martillo, Escopeta, Bazuca |
| `Workspace › WinnerStage` | escenario de ganadores |

**Ajustes** (se guardan con el jugador): volumen de música y de efectos, sensibilidad de cámara, campo de visión, esprint alternado, efectos de cámara, efectos visuales y efectos de la interfaz.

Los crea `tools/ui/run.luau` (kit + `build_ui`, `build_ui_shop`, `build_ui_round`, `build_ui_menus`, `build_ui_v3`, `build_ui_v4`, `tools/world/build_world`). Nunca sobrescribe lo que ya existe salvo que lo pidas en su tabla de regenerar (`HudBars = true` cambia solo las barras). `build_ui_v3` crea HotbarGui y TransitionGui y **reorganiza** los GUIs que ya existen sin rehacerlos (cambia posiciones, tamaños y colores; conserva nombres, textos y tus cambios); cada GUI queda con el atributo `LayoutVersion = 3` y no se vuelve a tocar (bórralo para repetirlo). `build_ui_v4` hace lo mismo con `LayoutVersion = 4` (botón del arma, reloj, cuadrículas, tarjetas fijas de la tienda, LeaderboardGui, engranaje, sin remolinos).

## 9. Pendiente de tu parte (placeholders)

Todo el arte 2D que falta (logo, iconos propios de habilidades, modos, armas, skins, emotes, tienda, fondos…) está pedido en **`prompt.md`**, listo para pegárselo a una IA de diseño. Deja los PNG en `assets/images/nuevos/` con los nombres de sus tablas y yo los subo y los conecto.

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
| **Nombre de la experiencia** en Roblox | Studio › Home › **Game Settings › Basic Info › Name** («See or Die»; se guarda en la web al pulsar Save) | sigue llamándose «Test» |
| Logo | `MainMenuGui › Left › Title` y `LoadingGui › Title` | texto «SEE OR DIE» |
| Nombres de los pases y productos en la web | Creator Dashboard (si estaban en español) | — |
| Plano del menú principal | una parte `Workspace › MenuCamera` | cámara girando sobre el lobby |
| Créditos (testers, etc.) | `CreditsConfig` | relleno |

## 10. Arquitectura

```
Servidor                                          Clientes
───────────────────────────────────────────────   ───────────────────────────────────────────
Main → AntiCheatService, TeamService,            CustomMovementController (cámara, Shift Lock,
       RagdollService, DataService, LoadoutService, movimiento, animación, dash,
       ShopService, WeaponService, AbilityService,  vuelo de entrada de la cámara)
       GlobalStatsService, RoundModule            AbilitiesClient (E, Q/R/T, F, HUD vertical)
                                                  WeaponSlotClient (arma, C) · UiAnimClient
                                                  TransitionClient (cortinas) · TransitionController
                                                  LeaderboardClient ◄─ StatsRemote (RF)
                                                  CorrectionController (cancela lo que ya no vale)
RoundModule ─ GameModes/<Modo> (reglas)           HudClient (vida, monedas, avisos)
  ├─ CorrectionService (votos, cinemática)
  ├─ SafetyService (vacío y limbo)                LoadingScreen · MainMenuClient · MenuClient
  │                                               SettingsClient · CreditsClient · SpectateClient
  │                                               MatchLoadingClient · GuiVisibilityController
  │                                               SafetyClient (aviso de caída/limbo)
  ├─ ModeVoteService ── RoundRemote ───────────►  ModeVoteClient · CutsceneClient · RoundGuiScript
  ├─ VotationManager, MapManager, CoinService     InventoryClient · ArmoryClient · EmotesClient
  ├─ RoundStats, CutsceneService                  ShopClient (tienda, ruleta)
  └─ DamageService (reglas, escudo, parry, bajas) NameTagClient · WorldFxClient · PlayerListClient
DataService ── DataRemote (perfil privado) ─────►  DataController (copia del perfil)
LoadoutService ◄─ LoadoutRemote (RF) · ShopService ◄─ ShopRemote (RF)
AbilityService ◄─ AbilityRemote · WeaponService ◄─ WeaponRemote ─► WeaponClient (trazadoras)
NoiseService ── NoiseRemote ─► NoiseClient · EffectService ── EffectRemote ─► EffectsClient
```

**Todas las configuraciones que se pueden cambiar están en `ReplicatedStorage › Settings`** (en el disco, `src/ReplicatedStorage/Settings/`):

| Módulo | Qué cambias ahí |
|---|---|
| `AnimationsConfig` | **todas las animaciones**: andar y correr, dash, golpes de cada arma (clips), emotes y celebraciones de los ganadores (IDs). Cambia el nombre del clip o el `rbxassetid://` y listo |
| `RoundConfig` | tiempos de cada fase, mínimo de jugadores, prueba en solitario y modo forzado (antes en `Main`) |
| `MovementConfig` | velocidades, dash, cámara, Shift Lock |
| `AbilitiesConfig` · `RarityConfig` | habilidades · rarezas (colores, nombres) |
| `ModesConfig` | modos y equipos (lo que se ve); las reglas siguen en `ServerScriptService › Server › Modules › GameModes` |
| `ShopConfig` | tienda, precios, giros, pases, productos, premios |
| `WeaponsConfig` · `SkinsConfig` · `EmotesConfig` | armas · skins · emotes |
| `GameplayConfig` | silbido, ruidos, huellas, visión del ciego |
| `AudioConfig` · `EffectsConfig` | audio y sonidos de reserva · efectos |
| `PlayerSettingsConfig` · `TipsConfig` · `CreditsConfig` | ajustes del jugador (antes `SettingsConfig`) · consejos · créditos |
| `AntiCheatConfig` · `LeaderboardsConfig` | anti-trampas · tablas globales |
| Generados (no editar): `AssetIds`, `SoundLibrary`, `UiEffectData` | `tools/assets/generate_modules.py` |

## 11. Sincronizar con Studio

1. `python tools/studio_sync_server.py` sirve la carpeta en `127.0.0.1:34873`.
2. Scripts: en Studio (modo Edit) ejecuta `tools/push_to_studio.luau` (p. ej. con `execute_luau` del MCP). Activa `HttpEnabled` solo mientras sincroniza.
3. Interfaz y mundo: `loadstring(HttpService:GetAsync(".../tools/ui/run.luau"))()({ "ui", "shop", "round", "menus", "v3", "v4", "world" }, {})`.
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
| 11 | Uno juega y otro está en el lobby | El del lobby ve «Espectear»; ← → cambian de jugador; al acabar la ronda se sale solo |
| 12 | Empezar partida con 2+ jugadores | Pantalla de carga hasta que todos tienen el mapa; nadie se mueve ni se cae |
| 13 | Caerse del mapa (en Clásico, Rey, Pilla-pilla e Infección; también justo antes de que acabe la ronda) | Muere al instante y no se queda en el limbo: en Clásico vuelve al lobby a los 4 s; en los modos con reaparición vuelve al mapa a los 2 s; si la ronda ya acabó, aparece en el lobby |
| 14 | «Go to lobby» siendo el rey | La corona pasa a otro; si solo queda uno, gana |
| 15 | Matar a alguien con la espada | Su cuerpo se desploma y sale despedido hacia atrás; los vivos lo atraviesan |
| 16 | Morir en Rey o Pilla-pilla | Se ve el cuerpo, la cortina tapa la pantalla y se quita al reaparecer en el mapa |
| 17 | Entrar en partida y volver al lobby | Cortina antes de ir al mapa y antes de volver; nunca se queda puesta |
| 18 | Tocar botones en móvil | Todos suenan y sacan el anillo con destellos |
| 19 | Votar y ponerse «Not playing» | Se cierra la votación y el voto no cuenta |
| 20 | «Back to lobby» a mitad de partida | No ve la cinemática ni la tabla de los ganadores |
| 21 | Jugar varias rondas normales con 3-4 personas | El anti-trampas no expulsa a nadie (mirad la consola del servidor: «[AntiCheat]») |
| 22 | Abrir STATS tras jugar | Las tablas muestran a todos los que han jugado |

## 13. Limitaciones

- Las poses procedurales no se ven en el servidor; las hitboxes usan el HumanoidRootPart.
- Más de 31 Highlights no se dibujan (marcas de Terminator, escudos y contornos comparten el límite).
- Las partículas y las etiquetas no se ven con la oscuridad del ciego (solo los Highlights): es intencionado.
- `MovementSanity` solo registra avisos (`Server.Action = "Log"`).
- La tienda diaria usa un producto por precio: si alguien paga cuando la oferta ya cambió, recibe monedas a cambio.
- Licencias: música externa CC0 (Juhani Junkala), 19 texturas CC0 de Kenney, *Free Icon Pack* (gvesster; crédito opcional, sin reventa), música de respaldo de la biblioteca de Roblox; el resto del pack ECHO lo entregaste tú.
