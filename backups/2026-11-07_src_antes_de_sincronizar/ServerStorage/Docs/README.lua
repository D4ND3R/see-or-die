--[=[
================================================================================
	SEE OR DIE — README
	Ruta: ServerStorage > Docs > README   (ModuleScript que no hace nada: solo documentación)
================================================================================

QUÉ ES
	Juego de rondas: un jugador (o un equipo) está CIEGO y caza a los SUPERVIVIENTES
	guiándose por el ruido (pasos, silbato, habilidades). 7 modos (Classic, Infection,
	Juggernaut, PureBlindness, King, Tag, TeamBlindness), mínimo 2 jugadores.

CICLO DE UNA RONDA  (ServerScriptService > Server > Modules > RoundModule)
	waiting       esperando jugadores (MIN_PLAYERS)
	intermission  descanso en el lobby                 RoundConfig.INTERMISSION_TIME (60 s)
	mapvote       votación del mapa en las plataformas  RoundConfig.MAP_VOTE_TIME     (20 s)
	modevote      votación del modo con cartas          RoundConfig.MODE_VOTE_TIME
	loading       en el mapa, congelados hasta que todos lo cargan
	ingame        la partida                            RoundConfig.ROUND_TIME
	gameover      cinemática de ganadores + tabla        CUTSCENE_TIME / WINNING_TIME
	El estado se publica en workspace (atributos RoundStatus, PhaseDuration,
	PhaseEndsAt, RoundMode...) y por RoundGuiRemote.

DÓNDE ESTÁ CADA COSA
	ReplicatedStorage > Settings     TODOS los ajustes editables (*Config). Cambia aquí
	                                  tiempos, precios, habilidades, armas, modos, códigos,
	                                  recompensas, anti-trampas...
	ReplicatedStorage > Shared
	   Controllers                    módulos del cliente (paneles, sonido, VFX, input...)
	   Modules                        AssetIds (ids de imágenes; comentario "Free Icon Pack"
	                                  = arte bueno, "PLACEHOLDER" = pendiente), SoundLibrary...
	   Remotes                        RemoteEvents / RemoteFunctions
	ServerScriptService > Server
	   Main                           arranca todos los servicios
	   Modules                        servicios del servidor (Round, Data, Shop, Ability,
	                                  Weapon, Reward/Codes, AntiCheat, ClientIntegrity...)
	StarterPlayer > StarterPlayerScripts > Client     un LocalScript por sistema (*Client)
	StarterGui                       TODAS las interfaces, como instancias editables.
	                                  Los scripts solo rellenan textos/imágenes; nunca crean
	                                  la UI.
	ServerStorage > Maps             mapas (se clonan en x = 2500, lejos del lobby)

INTERFAZ
	· 100 % en Scale (sin scripts que reescalen). Para que algo no se deforme se usa
	  UIAspectRatioConstraint; elige DominantAxis = Height si el elemento debe caber en
	  alto (p. ej. la barra de la izquierda, MenuGui > Menu: 50 % del alto).
	· Paneles: PanelController.Register/Open/Close. Un botón con el atributo
	  OpensPanel = "Nombre" abre ese panel solo.
	· Animaciones por atributos: Anim (Shine...), Entrance (Left/Right/Top/Bottom).
	· Texto para el jugador en INGLÉS; comentarios del código en español.

SISTEMAS PRINCIPALES
	Datos         DataService (perfil: monedas, victorias, objetos, ajustes)
	Tienda        ShopService + ShopConfig (pases/productos: pon sus Id reales; 0 = simulado en Studio)
	Códigos       RewardService + RewardsConfig.Codes; se canjean en el menú principal
	              (CODES) y en partida (MENU > CODES)
	Créditos      solo en el menú principal (CreditsConfig)
	Emotes        EmotesClient; botón en la barra de la izquierda (tecla G)
	Anti-trampas  AntiCheatService (movimiento y spam de remotes, en el servidor) +
	              ClientIntegrityService / IntegrityClient (latido y cambios en el cliente).
	              En Studio solo avisa por consola; ajustes en AntiCheatConfig.

COMBATE CUERPO A CUERPO (MeleeService + MeleeClient, ajustes en Settings > MeleeConfig)
	Todas las armas cuerpo a cuerpo (puños, espada, bastón, martillo) usan el mismo sistema:
	el de los puños de Rufus14 (ServerStorage > new > Fists) adaptado al juego. Animación por
	soldaduras (poses en Shared > Modules > MeleePoses), hitbox por rayos en el cliente que el
	servidor valida, daño por DamageService, bloqueo (X/L2), contraataque (V), patada (Z) y
	patada fuerte (Y); en móvil salen botones. Al equipar se apagan los Motor6D de cuello,
	hombros y RootJoint (y Humanoid.RequiresNeck, si no el personaje muere) y vuelven al
	soltar el arma. Para un arma nueva: Kind = "Melee" en WeaponsConfig y su entrada en
	MeleeConfig.Weapons (daño, alcance, HitParts y qué golpes encadena).
	RPG: ServerStorage > Weapons > Bazuca (Kind "Tool": lleva sus propios scripts; sin su
	interfaz, el daño pasa por DamageService y hace ruido). La bazuca antigua está de copia en
	ServerStorage > new > Bazuca_Old.

EMOTES (Settings > EmotesConfig)
	Los emotes son instancias Animation en ReplicatedStorage > Shared > Animations > Emotes
	(publicadas en el grupo IFD Studios). Los reproduce el Animator del jugador
	(AnimatorModule.PlayLocalEmote) y se replican solos; EmoteService los valida (atributos
	EmoteClip/EmoteSpeed/EmoteStamp). Para añadir uno: publica la animación en el grupo, crea
	una Animation con ese ID en esa carpeta y una línea en EmotesConfig (Clip = "Emotes/<nombre>").
	Iconos: tu personaje haciendo el baile (Shared > Controllers > EmotePreviewController).

CONSOLA DE ADMIN (Cmdr)
	F2 o "/cmdr" en el chat. Permisos en Settings > AdminConfig (rango del grupo o UserId →
	nivel 1 Moderator, 2 Admin, 3 Owner; en Studio todos son Owner). Escribe "help" para ver
	los comandos. Propios del juego (Server > AdminCommands): ban, banid, unban, warn,
	acscore, acreset, acexempt, aclog, acflag, respawn, freeze, heal, info, givecoins,
	givewins, giveitem, givepass, boost, weapon, skipphase, nextmode, roundinfo, shutdown,
	setadmin. Además los de Cmdr (kick, kill, tp, bring, to, announce...).
	Unido al anti-trampas: los admins conectados ven en pantalla sus avisos, los baneos usan
	la API de baneos de Roblox (no funciona en Studio sin publicar) y los teletransportes de
	los comandos no cuentan como trampa.
	Para añadir un comando: copia un par <nombre> + <nombre>Server en AdminCommands.

EN DIRECTO EN TODOS LOS SERVIDORES (LiveOpsService, comandos de nivel 2 "LiveOps")
	globalannounce "texto" [segundos]   banner para todos los jugadores de TODOS los servidores
	                                    (StarterGui > AnnouncementGui, editable) + chat. El texto
	                                    pasa por el filtro de Roblox.
	addcode CODIGO monedas [horas] [usosMax] [multiplicador] [minutos]
	removecode CODIGO                   también desactiva los de RewardsConfig.Codes
	listcodes
	Los códigos se guardan en el DataStore "LiveOps_v1" y se avisa al resto de servidores por
	MessagingService (recargan al momento y, por si acaso, cada 2 minutos). Los usos máximos
	son globales. Necesita el juego publicado y, para probar en Studio, "Enable Studio Access
	to API Services" (Game Settings > Security). OJO: en Studio con eso activado se tocan los
	datos REALES del juego.

TEXTOS
	LuckiestGuy dibuja las letras ~11.5 % del alto por encima del centro. Cada texto con esa
	fuente lleva un UIPadding (arriba +0.115, abajo -0.115; atributo FontYFix) que lo
	centra. Si creas un texto nuevo con LuckiestGuy, copia uno existente o añade ese padding.

PROBAR EN STUDIO
	RoundConfig.STUDIO_SOLO_TEST = true  → ronda con 1 jugador y un muñeco
	RoundConfig.FORCE_MODE = "Classic"   → salta la votación de modo
	Baja INTERMISSION_TIME / MAP_VOTE_TIME para probar más rápido (¡devuélvelos!).

PUBLICAR
	Archivo > Publicar en Roblox. Los cambios en Studio no llegan al juego hasta publicar.
]=]

return nil


TIENDA · ROLLS (2026-11-01)
  Todos los giros están en una sola pestaña ROLLS (ShopGui > Panel > Pages > Rolls > Grid):
  habilidades de superviviente y de ciego, armas, skins y emotes (normal con monedas y
  premium con Robux). Las tarjetas son instancias fijas de Studio (atributo SpinId); el
  script solo pone el precio. Datos en Settings > ShopConfig (Spins, SpinOrder.Rolls).
  Los emotes de los packs no salen en los giros.
  Packs de emotes: EmotePack (Party), EmotePack2 (Viral) y EmotePack3 (Legend), 4 emotes
  cada uno (campo Pack en EmotesConfig). DataService.ApplyPassPerks los entrega.


ANIMATORMODULE (2026-11-05, sustituye al animador híbrido/procedural)
  Las 82 animaciones se publicaron en el grupo IFD Studios y son instancias Animation en
  Shared > Animations (los KeyframeSequence originales, con su ID en el atributo
  PublishedId, están en ServerStorage > AnimationSources > KeyframeSequences).
  AnimatorModule las reproduce con el Animator de Roblox. Valores: "Carpeta/Nombre"
  (Animation) o "rbxassetid://…". Formato: Shared > Modules > AnimationSpec.

RESCATE DEL VACÍO (2026-11-01)
  En Tag, Rey e Infección caer al vacío no mata: el modo define Rescue(ctx, jugador) y
  RoundModule.onVoid lo devuelve al mapa (SafetyService pregunta antes de matar).

RPG Y EXPLOSIONES (2026-11-01)
  El servidor solo calcula trayectoria y daño; el cohete, la explosión y la sacudida los
  dibuja cada cliente (RPG_GlobalFX → ExplosionFxClient / Shared.Controllers.ExplosionFx).
