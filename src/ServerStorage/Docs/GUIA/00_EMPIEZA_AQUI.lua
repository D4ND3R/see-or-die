--[==[
================================================================================
	GUÍA DE SEE OR DIE — 00 · EMPIEZA AQUÍ
	Ruta: ServerStorage > Docs > GUIA > 00_EMPIEZA_AQUI
	(Estos ModuleScripts no hacen nada en el juego: solo se leen.)
	Escrita el 2026-11-07 leyendo el código que hay en Studio.
================================================================================

QUÉ ES ESTA GUÍA
	Una explicación de TODO el juego, escrita para entenderla (no solo para buscar
	nombres). Cada parte cuenta un sistema de principio a fin:
	  · qué hace y para qué sirve,
	  · en qué scripts vive,
	  · por dónde viaja la información (de tu tecla al servidor y de vuelta),
	  · qué puedes cambiar sin romper nada y dónde.

	En ServerStorage > Docs hay más documentos. Para qué sirve cada uno:
	  GUIA        (esta) para APRENDER cómo funciona algo. La primera vez, en orden.
	  FRAMEWORK   resumen técnico, una ficha por script (para recordar rápido).
	  Reference   catálogo generado de CADA script y CADA función, con a qué llama,
	              qué remotos usa y qué atributos toca (para buscar un nombre concreto).
	  README      qué es el juego y dónde está cada cosa (versión corta).
	  AGENTS      reglas para asistentes de IA (también te sirven a ti).

CÓMO LEERLA
	1. La primera vez: 01 → 02 → 03 → 04. Con esas cuatro entiendes el 80 % del juego.
	2. Después, la parte del sistema que vayas a tocar.
	3. Antes de añadir algo, mira 15_Recetas: puede que ya esté el paso a paso.
	4. Si algo falla, 16_Problemas_y_pruebas.
	5. ¿Una palabra rara (Status, ctx, remoto, atributo, snapshot...)? 17_Glosario.

	Cómo se escribe aquí:
	  A > B > C         ruta en el Explorador de Studio (A contiene a B, B contiene a C)
	  Script.Función    una función de un script, p. ej. DamageService.Apply
	  "Texto"           un valor tal cual: un nombre, un atributo, una acción de un remoto
	  →                 "y entonces" / "llama a" / "le manda a"
	  (servidor)        corre en el servidor de Roblox
	  (cliente)         corre en el dispositivo de cada jugador (PC, móvil, consola)

ÍNDICE
	00_EMPIEZA_AQUI             esta página: índice, mapa y "¿dónde toco para...?"
	01_El_juego_en_palabras     lo que vive un jugador de principio a fin y qué script
	                            hay detrás de cada cosa que ve
	02_Conceptos_de_Roblox      lo mínimo de Roblox que necesitas (servidor y cliente,
	                            tipos de script, remotos, atributos...) con ejemplos
	                            sacados de ESTE juego
	03_Como_arranca_todo        qué pasa al abrir un servidor y al entrar un jugador
	04_La_ronda_paso_a_paso     el bucle de rondas: votos, carga, partida, muertes,
	                            revivir, final y vuelta al lobby
	05_Modos_de_juego           los 7 modos y cómo se programa uno
	06_Combate_y_dano           daño, armas, cuerpo a cuerpo, RPG, hitbox con lag,
	                            atrapar y ragdoll
	07_Habilidades_ruido_vision habilidades, dash, slide, silbido, ruidos,
	                            sound-o-meter, visión del ciego y huellas
	08_Movimiento_camara_anim   andar, correr, Shift Lock, cámara, primera persona y
	                            animaciones
	09_Datos_tienda_premios     datos guardados, monedas, tienda, giros, pases, compras
	                            con Robux, recompensas, códigos, logros y clasificaciones
	10_Interfaz                 cómo está hecha la UI y cómo se programa (paneles, HUD,
	                            animaciones, efectos de botones, transiciones)
	11_Movil_y_mando            controles táctiles y de consola
	12_Admin_y_eventos          consola de admin (Cmdr), cómo es un comando y los eventos
	                            que llegan a todos los servidores
	13_Seguridad                anti-trampas, integridad del cliente, correcciones y la
	                            red de seguridad para que nadie se quede "en el limbo"
	14_Sonido_y_efectos         música, sonidos, partículas, rocas, explosiones
	15_Recetas                  paso a paso (con código) para añadir cosas nuevas
	16_Problemas_y_pruebas      cómo probar en Studio y qué hacer cuando algo falla
	17_Glosario                 cada atributo, remoto y palabra rara, explicado

EL JUEGO EN 30 SEGUNDOS
	SEE OR DIE es un juego por rondas. En casi todos los modos un jugador es el CIEGO:
	ve la pantalla negra y solo "ve" con ecos y ruidos. Los demás son SUPERVIVIENTES:
	ven normal, pero cada ruido que hacen (correr, el dash, las habilidades y el
	silbido obligatorio cada 30 s) le dice al ciego dónde están.
	Entre ronda y ronda estás en el LOBBY: tienda, inventario, emotes, premios
	diarios, clasificaciones...

	Una ronda: descanso en el lobby → se vota el mapa (pisando unas plataformas) → se
	vota el modo (cartas en pantalla) → todos aparecen congelados en el mapa mientras
	lo cargan → partida (3 minutos) → cinemática de los ganadores y tabla de premios →
	vuelta al lobby. Y otra vez.

LAS 5 IDEAS QUE EXPLICAN TODO EL CÓDIGO
	1. EL SERVIDOR MANDA. El daño, las monedas, las compras, los cooldowns y quién
	   gana los decide el servidor. El cliente (el dispositivo del jugador) solo PIDE
	   cosas y ENSEÑA lo que pasa. Así nadie puede hacer trampas cambiando su cliente.
	2. LOS AJUSTES VAN APARTE. Cualquier número (tiempos, daño, precios, teclas) está
	   en ReplicatedStorage > Settings. Los scripts solo los leen. Cambiar cómo se
	   juega casi siempre es cambiar un *Config, sin tocar la lógica.
	3. UN SERVICIO POR SISTEMA. En el servidor hay un ModuleScript por sistema
	   (RoundModule, DamageService, ShopService...). En el cliente, un LocalScript por
	   pantalla o sistema (ShopClient, HudClient...). Suelen ir por parejas con el mismo
	   nombre: ShopService (servidor) ↔ ShopClient (cliente).
	4. EL ESTADO SE VE EN ATRIBUTOS. El servidor escribe atributos (Status, Role,
	   RoundStatus...) en el jugador, en su personaje o en el Workspace, y los clientes
	   reaccionan cuando cambian. Si quieres saber en qué estado está algo, dale a Play
	   y mira sus atributos en la ventana Propiedades.
	5. LA UI ESTÁ HECHA A MANO EN STUDIO (StarterGui). Los scripts nunca la crean: solo
	   cambian textos, imágenes y Visible. Puedes moverla, cambiar colores y tamaños
	   sin tocar código, siempre que no cambies los NOMBRES que buscan los scripts.

MAPA DEL PROYECTO EN STUDIO   (qué hay en cada carpeta; los detalles en cada parte)

	ServerScriptService
	  Server
	    Main                 arranca todos los servicios, en orden (parte 03)
	    Modules              los servicios del servidor, uno por sistema
	      RoundModule        el bucle de rondas: el corazón del juego (parte 04)
	      GameModes          los 7 modos: Classic, Infection, King... (parte 05)
	      DamageService, MeleeService, WeaponService...   combate (parte 06)
	      AbilityService, NoiseService, NoiseMeterService... (parte 07)
	      DataService, ShopService, RewardService...       datos y tienda (parte 09)
	      AntiCheatService, SafetyService...                seguridad (parte 13)
	    AdminCommands        los comandos de la consola de admin (parte 12)
	    AdminTypes           tipos de argumento de esos comandos
	  Cmdr                   la librería de la consola de admin (de terceros: no tocar)

	ReplicatedStorage        lo ven el servidor Y todos los clientes
	  Settings               TODOS los ajustes (*Config). Aquí se cambia el juego.
	  Shared
	    Modules              módulos que usan los dos lados (AssetIds, BlindVision...)
	    Controllers          módulos solo del cliente (sonido, paneles, efectos...)
	    Remotes              los "cables" entre cliente y servidor (parte 02)
	    Animations           todas las animaciones (instancias Animation)
	  Assets                 plantillas: moneda (Coin), corona (Crown), mina, cohete,
	                         efectos de partículas (VFX), la mira de los puños (MeleeGui)
	  RPG_GlobalFX           remoto de los efectos del RPG y de las explosiones
	  EchoFXPack             pack de efectos de terceros (no tocar)

	ServerStorage            solo lo ve el servidor (los jugadores no lo descargan)
	  Maps                   los mapas (se copian al Workspace al empezar cada ronda)
	  Weapons                las armas (Tools) que se entregan en la partida
	  Tutorial               la isla del tutorial (se pone en el Workspace al usarla)
	  Docs                   esta guía, FRAMEWORK, Reference, README y AGENTS
	  AnimationSources       las fuentes editables de las animaciones
	  OldAssets, new, work, UiBackups, UIBackup_Hybrid, EchoBackup_..., WeaponModels,
	  LowPolyPixelPack, RBX_ANIMSAVES, Brushtool2_Plugin_Storage
	                         copias, restos y material de trabajo (el juego no los usa)

	StarterPlayer
	  StarterPlayerScripts
	    CustomMovementController   movimiento, cámara y animación del jugador (parte 08)
	    Client                     un LocalScript por sistema del cliente
	  StarterCharacterScripts
	    Animate              vacío A PROPÓSITO (así Roblox no pone su Animate)

	StarterGui               TODAS las pantallas: HudGui, ShopGui, MenuGui... (parte 10)
	ReplicatedFirst          la pantalla de carga inicial (lo primero que se ejecuta)
	Workspace                el lobby: Lobby, MapChoose (votación de mapa),
	                         RoundSpawns (LobbySpawn), RewardBooths (grupo e
	                         invitaciones), Leaderboards (tableros), WinnerStage
	                         (escenario de la cinemática) y, durante la ronda, el mapa
	SoundService             grupos de sonido: Music, Ambience, SFX, UI

¿DÓNDE TOCO PARA...?   (lo más común; el paso a paso está en 15_Recetas)
	Duración de las fases de la ronda       Settings > RoundConfig
	Mínimo de jugadores                     Settings > RoundConfig > MIN_PLAYERS
	Probar solo en Studio                   Settings > RoundConfig (STUDIO_SOLO_TEST,
	                                        STUDIO_SOLO_ROLE, FORCE_MODE)
	Nombre, texto y color de un modo        Settings > ModesConfig
	Reglas de un modo                       Server > Modules > GameModes > <Modo>
	Daño y golpes de un arma cuerpo a cuerpo Settings > MeleeConfig > Weapons
	Teclas del combate cuerpo a cuerpo      Settings > MeleeConfig > Keys
	Escopeta y datos de cada arma           Settings > WeaponsConfig
	El RPG                                  ServerStorage > Weapons > Bazuca > Script (CONFIG)
	Una habilidad (cooldown, fuerza...)     Settings > AbilitiesConfig
	Qué hace una habilidad (código)         AbilityService (HANDLERS, servidor) y
	                                        AbilitiesClient (HANDLERS, cliente)
	Teclas de moverse, dash, slide, Shift Lock  Settings > MovementConfig > Keys
	Velocidades, cámara, primera persona    Settings > MovementConfig
	Animaciones                             Settings > AnimationsConfig
	Ruidos (alcance, color, cuánto revelan) Settings > GameplayConfig > Noises
	El silbido obligatorio                  Settings > GameplayConfig > Whistle
	Lo que ve el ciego                      Settings > GameplayConfig > BlindVision
	El sound-o-meter                        Settings > GameplayConfig > NoiseMeter
	Precios, giros, pases y productos       Settings > ShopConfig
	Monedas por ronda y del mapa            Settings > ShopConfig > Economy
	Recompensas diarias, grupo, códigos     Settings > RewardsConfig
	Logros                                  Settings > BadgesConfig
	Quién es admin y qué puede hacer        Settings > AdminConfig
	El anti-trampas                         Settings > AntiCheatConfig
	Música, volúmenes y pasos               Settings > AudioConfig
	Efectos que manda el servidor           Settings > EffectsConfig
	Emotes                                  Settings > EmotesConfig
	Skins de armas                          Settings > SkinsConfig
	Rarezas y colores de tarjetas           Settings > RarityConfig
	Ajustes del jugador (panel SETTINGS)    Settings > PlayerSettingsConfig
	Pasos del tutorial                      Settings > TutorialConfig
	Tablas de clasificación                 Settings > LeaderboardsConfig
	Consejos de las pantallas de carga      Settings > TipsConfig
	Créditos                                Settings > CreditsConfig
	Imágenes (ids)                          Shared > Modules > AssetIds
	El aspecto de cualquier pantalla        StarterGui > <la pantalla> (a mano)
	Un mapa nuevo                           ServerStorage > Maps (receta en la parte 15)

REGLAS DE ORO (para no romper nada)
	1. Studio es la fuente de verdad. La carpeta src/ del ordenador es una copia y
	   puede estar desactualizada: no la uses para saber cómo está el juego.
	2. Antes de cambiar el NOMBRE de una pantalla, botón o carpeta, busca quién la usa:
	   Ctrl+Shift+F en Studio busca un texto en todos los scripts.
	3. Números nuevos → a un *Config, no dentro de la lógica.
	4. Nunca te fíes del cliente: si algo da monedas, daño o ventaja, se decide en el
	   servidor (parte 13).
	5. Texto que ve el jugador en INGLÉS; comentarios del código en español.
	6. Prueba en Play y mira la ventana Output antes de publicar. Publicar: Archivo >
	   Publicar en Roblox. Hasta que publicas, los jugadores no ven ningún cambio.
	7. No cambies los IDs de pases, productos ni logros: están creados en el Creator
	   Dashboard y la gente ya ha pagado por algunos.
	8. El juego está en privado (solo el grupo con permiso). No cambies el acceso.
]==]

return nil
