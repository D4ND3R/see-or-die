--[==[
================================================================================
	GUÍA DE SEE OR DIE — 01 · EL JUEGO EN PALABRAS
	Lo que vive un jugador de principio a fin y QUÉ SCRIPT hay detrás de cada cosa.
================================================================================

	Esta parte no explica código: te enseña qué pieza del juego hace cada cosa que
	ves en pantalla, para que sepas dónde mirar. Formato:

	  LO QUE VES                       → QUIÉN LO HACE (y dónde está su interfaz)

--------------------------------------------------------------------------------
1. ENTRAS AL JUEGO
--------------------------------------------------------------------------------
	Pantalla de carga con barra y consejos  → ReplicatedFirst > LoadingScreen
	                                          (UI: ReplicatedFirst > LoadingGui)
	  · Es lo primero que se ejecuta. Quita la pantalla de carga de Roblox, espera a
	    que llegue el juego y precarga imágenes, sonidos y animaciones.
	  · Al terminar pone el atributo "AssetsLoaded" en tu PlayerGui. Ese es el aviso
	    para que salga el menú principal.

	Mientras tanto, en el servidor:
	  · DataService carga tus datos guardados (monedas, objetos, ajustes...).
	  · RoundModule te da un personaje (lo carga a mano: Players.CharacterAutoLoads
	    está apagado) y te marca con el atributo "InMenu" = true. Con InMenu no cuentas
	    para las rondas y tu personaje está anclado (no se mueve).

--------------------------------------------------------------------------------
2. EL MENÚ PRINCIPAL
--------------------------------------------------------------------------------
	Título SEE OR DIE, botones PLAY,       → Client > MainMenuClient
	SETTINGS, CREDITS y la cámara dando      (UI: StarterGui > MainMenuGui)
	vueltas por el lobby
	Botón CODES (canjear un código)        → Client > CodesClient (UI: CodesGui)
	Panel de ajustes                        → Client > SettingsClient (UI: SettingsGui)
	Panel de créditos                       → Client > CreditsClient (UI: CreditsGui)

	Al pulsar PLAY:
	  1. El menú sale deslizándose y la cámara vuela en arco hasta detrás de tu
	     personaje (CameraController.BlendFrom).
	  2. Al llegar, tu cliente manda RoundRemote "Play". El servidor pone InMenu =
	     false, suelta tu personaje y desde ese momento cuentas para las rondas.
	  3. La primera vez te pregunta si quieres hacer el TUTORIAL → Client >
	     TutorialClient (UI: TutorialGui) + servidor TutorialService. Si dices que sí,
	     vas a una isla aparte (ServerStorage > Tutorial) con pasos guiados.

--------------------------------------------------------------------------------
3. EN EL LOBBY
--------------------------------------------------------------------------------
	Vida, monedas, victorias, avisos       → Client > HudClient (UI: HudGui)
	("Toasts") y el "+5" al ganar monedas
	Barra de la izquierda: MENU (M),       → Client > MenuClient (UI: MenuGui > Menu)
	SHOP (B), Playing / Not playing,
	Daily, Emotes, Settings, Spectate
	Flecha para esconder esa barra         → MenuClient (MenuGui > MenuToggle)
	Panel MENÚ con mosaicos                 → MenuClient (MenuGui > Hub)
	  Abilities  → InventoryClient (InventoryGui)   Weapons → ArmoryClient (ArmoryGui)
	  Emotes     → EmotesClient (EmotesGui)          Shop    → ShopClient (ShopGui)
	  Settings   → SettingsClient                    Codes   → CodesClient
	  STATS      → LeaderboardClient (LeaderboardGui)
	Tienda (Daily, Rolls, Passes, Currency) → Client > ShopClient (UI: ShopGui)
	                                          + servidor ShopService
	Recompensas diarias (botón Daily)      → Client > DailyRewardsClient
	                                          (UI: DailyRewardsGui) + RewardService
	Cabinas del grupo y de invitar amigos  → Client > SocialRewardsClient
	                                          (UI: GroupRewardsGui, InviteGui)
	                                          (Workspace > RewardBooths)
	Tableros de clasificación del lobby    → Client > LobbyLeaderboardClient
	                                          (Workspace > Leaderboards > Board_*)
	Rueda de emotes (G)                    → Client > EmotesClient (EmotesGui > Wheel)
	Lista de jugadores (Tab)               → Client > PlayerListClient (PlayerListGui)
	"Not playing" (no jugar las rondas)    → MenuClient → ChangeStateRemote →
	                                          PlayerManager (Status lobby ↔ noplay)
	Espectear una ronda desde el lobby     → Client > SpectateClient (SpectateGui)
	Arriba en el centro: estado de la      → Client > Client > RoundGuiScript
	ronda ("INTERMISSION"...) y el reloj      (UI: RoundGui > Top)

--------------------------------------------------------------------------------
4. LA RONDA, VISTA DESDE EL JUGADOR   (cómo funciona por dentro: parte 04)
--------------------------------------------------------------------------------
	a) Descanso. Arriba pone el estado y el reloj da una vuelta en lo que dura la
	   fase (60 s). Si no hay jugadores suficientes pone que se esperan jugadores.
	b) Votación del mapa. En el lobby hay tres plataformas (Workspace > MapChoose >
	   A, B, C) con un cartel que enseña un mapa. Te subes a una para votarlo.
	   Los carteles solo se encienden durante esta fase. Un VIP vota doble.
	   → servidor VotationManager.
	c) Votación del modo. Salen tres cartas en pantalla; pulsas una.
	   → servidor ModeVoteService + Client > ModeVoteClient (UI: ModeVoteGui).
	d) Una cortina cruza la pantalla ("GET READY!") y apareces en el mapa con una
	   pantalla de carga. Estás congelado hasta que todos han cargado el mapa.
	   → TransitionClient (TransitionGui), MatchLoadingClient (MatchLoadingGui).
	e) Empieza: en el centro sale en grande tu equipo ("YOU ARE ONE OF THE /
	   SURVIVORS"). → RoundGuiScript (RoundGui > TeamTitle).
	f) La partida (3 minutos). Lo que ves depende de tu papel:

	   SI ERES SUPERVIVIENTE
	   · Ves normal. Tienes el sound-o-meter arriba (cuánto ruido haces)
	     → NoiseMeterClient (HudGui > NoiseMeter) + servidor NoiseMeterService.
	   · Cada 30 s silbas solo (obligatorio). Antes sale una cuenta atrás en el HUD
	     → servidor AbilityService (silbido) + AbilitiesClient (HudGui > ForcedWhistle).
	   · Habilidades en Q, R, T; dash en E; slide en C → AbilitiesClient (HudGui >
	     AbilityBar) + servidor AbilityService.
	   · Monedas por el mapa: al tocarlas ganas monedas → servidor CoinService;
	     giran por WorldFxClient.
	   · En algunos modos tienes arma (tecla F) → WeaponSlotClient (HudGui >
	     WeaponSlot) + servidor WeaponService.

	   SI ERES EL CIEGO
	   · Todo negro. Cada 3 s sale un eco del suelo que dibuja el contorno de lo que
	     toca → BlindVisionClient + Shared > Modules > BlindVision.
	   · Los ruidos de los demás salen como flechas alrededor del centro de la
	     pantalla y te enseñan un momento a quien lo hizo → NoiseClient
	     (SoundIndicatorGui) + servidor NoiseService.
	   · Ves las huellas de los demás → FootprintClient.
	   · Llevas arma (en casi todos los modos) y tus habilidades de ciego.

	   EN LOS DOS PAPELES
	   · Combate cuerpo a cuerpo: clic golpea, X bloquea, V contraataca, Z patea,
	     Y patada fuerte → MeleeClient + servidor MeleeService.
	   · Escopeta: apuntas y disparas → WeaponClient + servidor WeaponModule.
	   · RPG: la Tool lleva sus propios scripts (ServerStorage > Weapons > Bazuca).
	   · En Tag y King no hay armas: se ATRAPA con un clic → CatchClient + servidor
	     CatchService.
	   · Botón "Back to lobby" (dos pulsaciones) para abandonar → MenuClient.

	g) Si te eliminan:
	   · Tu cuerpo cae como un muñeco de trapo → servidor RagdollService.
	   · La cámara sube encima del mapa y te dice quién te mató y con qué. Abajo,
	     REVIVE (con Robux, una vez por ronda) → DeathClient (DeathGui).
	   · A los 10 s vuelves al lobby como "espectador": puedes usar la tienda y
	     mirar la ronda (SpectateClient).
	   · Si caes al vacío en Tag, King o Infection no mueres: vuelves al mapa
	     → servidor SafetyService + el modo.

	h) Final:
	   · Cinemática en el escenario de los ganadores (Workspace > WinnerStage): cámara
	     desde el cielo, giro, primeros planos del 3º al 1º, título, fuegos y confeti
	     → servidor CutsceneService + Client > CutsceneClient (ResultsGui).
	   · Tabla de resultados: tu papel, tiempo vivo, eliminaciones, monedas recogidas,
	     premios y el total → servidor RoundStats (calcula y paga).
	   · Cortina "BACK TO THE LOBBY" y vuelves al lobby.
	   · Los que miraban desde el lobby ven el ganador en grande arriba
	     → RoundGuiScript (RoundGui > Announcement).

--------------------------------------------------------------------------------
5. COSAS QUE PASAN EN CUALQUIER MOMENTO
--------------------------------------------------------------------------------
	Te dan un logro                         → servidor BadgeAwardService
	Banner de anuncio para todos            → servidor LiveOpsService + Client >
	                                          AnnouncementClient (AnnouncementGui)
	Banner de "ADMIN ABUSE" con cuenta atrás→ servidor AdminFun / GlobalAbuseService +
	                                          Client > AdminAbuseClient (AdminAbuseGui)
	Multiplicador global de monedas en el   → servidor GlobalEventsService + HudClient
	HUD
	Consola de admin (F2 o /cmdr)           → servidor AdminService + Client >
	                                          AdminClient (solo si eres admin)
	Volar con el comando fly                → Client > AdminFlyClient
	La música cambia (lobby, superviviente, → Shared > Controllers > MusicController
	ciego, últimos segundos)                  (la arranca HudClient)
	Cualquier botón rebota y suena          → Shared > Controllers > UiVfxController
	Iconos que se menean, brillos...        → Client > UiAnimClient + UiAnimator
	El anti-trampas te devuelve atrás       → servidor AntiCheatService
	En móvil, botones redondos a la derecha → Client > PlatformControlsClient
	Con mando, iconos de los botones        → Shared > Controllers > InputController

--------------------------------------------------------------------------------
6. LOS PAPELES Y LOS ESTADOS DE UN JUGADOR (lo verás en todo el código)
--------------------------------------------------------------------------------
	Cada jugador tiene dos atributos que lo dicen todo:

	  Status  dónde está               Role  qué papel tiene
	  "lobby"      en el lobby          "blind"     ciego (también el rey, el que la
	  "noplay"     en el lobby, pero                lleva en Tag, el juggernaut...)
	               no quiere jugar      "survivor"  superviviente
	  "game"       jugando la ronda     "na"        ninguno (fuera de la ronda)
	  "spectator"  eliminado, esperando
	               en el lobby

	Y otros que también importan:
	  InMenu      true mientras está en el menú principal (no juega)
	  InTutorial  true mientras hace el tutorial (no juega)
	  Team        equipo del modo: "Blind", "Survivor", "Red", "Blue", "King",
	              "Challenger", "Solo" o "Lobby" fuera de la ronda (TeamService)
	  Alive       vivo en la ronda          Blind   true = ve a oscuras ahora mismo

	Cómo cambia Status:
	  entra al juego ........................... "lobby"
	  pulsa "Not playing" ...................... "noplay"   (y vuelta a "lobby")
	  la ronda le da un papel (SetRole) ........ "game"
	  lo eliminan .............................. "spectator" (o "noplay" si lo pidió)
	  la ronda termina ......................... "lobby"

	Quién puede entrar en la siguiente ronda (los "elegibles"): los que NO están
	en "noplay", ni en el menú principal (InMenu), ni en el tutorial, y tienen un
	personaje vivo. Lo calcula RoundModule (getEligiblePlayers) y lo publica en el
	atributo EligiblePlayers del Workspace.
]==]

return nil
