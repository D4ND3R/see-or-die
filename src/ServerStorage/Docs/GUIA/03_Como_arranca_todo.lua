--[==[
================================================================================
	GUÍA DE SEE OR DIE — 03 · CÓMO ARRANCA TODO
	Qué pasa al abrir un servidor, al entrar un jugador y al salir.
================================================================================

--------------------------------------------------------------------------------
1. EL SERVIDOR SE ENCIENDE: Main
--------------------------------------------------------------------------------
	ServerScriptService > Server > Main es el ÚNICO Script del servidor. No tiene
	lógica propia: carga cada servicio (require) y llama a su Start() en este orden.
	El orden importa porque unos usan a otros.

	  1  GameConfig:Start(RoundConfig)  copia los tiempos de Settings > RoundConfig
	  2  AntiCheatService.Start()       EL PRIMERO: vigila los remotos desde el
	                                    principio (y arranca ClientIntegrityService)
	  3  TeamService.Start()            grupos de colisión de los equipos
	  4  RagdollService.Start()         después de TeamService (grupo "Ragdoll")
	  5  DataService.Start()            carga y guarda los datos; ProcessReceipt
	  6  LoadoutService.Start()         equipar habilidades, arma, skin, emotes, ajustes
	  7  ShopService.Start()            la tienda
	  8  LiveOpsService.Start()         anuncios y códigos en directo
	  9  RewardService.Start()          diarias, grupo, códigos, invitaciones (registra
	                                    sus productos en ShopService: va después)
	  10 TutorialService.Start()
	  11 WeaponService.Start()          entregar armas; WeaponRemote "Fire"
	  12 EmoteService.Start()
	  13 AbilityService.Start()         habilidades, dash, slide, silbido obligatorio
	  14 NoiseMeterService.Start()      sound-o-meter
	  15 BadgeAwardService.Start()      logros
	  16 CatchService.Start()           atrapar con un clic (Tag, King)
	  17 GlobalStatsService.Start()     tablas globales
	  18 RoundSystem:Start()            EL BUCLE DE RONDAS (RoundModule). Arranca
	                                    también CorrectionService y SafetyService
	  19 AdminService.Start({...})      consola de admin. Al final porque recibe los
	                                    demás servicios para que los usen los comandos
	  20 GlobalAbuseService.Start()     si hay un GLOBAL ADMIN ABUSE en marcha, se une
	  21 GlobalEventsService.Start()    multiplicador global de monedas y regalos

	Otros módulos no tienen Start: arrancan solos la primera vez que alguien los pide
	con require (MeleeService, LagCompensation, NoiseService, EffectService...).

	Qué suele hacer un Start():
	  · conectar su remoto (Remoto.OnServerEvent / OnServerInvoke),
	  · conectar Players.PlayerAdded / PlayerRemoving,
	  · lanzar sus bucles (task.spawn con un while true do ... task.wait() end),
	  · y protegerse para no arrancar dos veces (if started then return end).

--------------------------------------------------------------------------------
2. ENTRA UN JUGADOR: LO QUE HACE EL SERVIDOR
--------------------------------------------------------------------------------
	Todos estos servicios escuchan Players.PlayerAdded a la vez, cada uno a lo suyo:

	DataService (load)
	  · Crea un perfil por defecto y lee el guardado del DataStore "PlayerData_v1"
	    (clave con el UserId). Lo intenta 4 veces si falla.
	  · Si al final no puede leer, la sesión queda en "solo lectura": juegas, pero NO
	    se guarda nada (para no machacar tus datos buenos con unos vacíos) y te sale un
	    aviso.
	  · "sanitize" limpia lo leído: convierte datos antiguos, quita objetos que ya no
	    existen, rellena lo que falte.
	  · Comprueba tus pases (MarketplaceService) y aplica sus ventajas
	    (ApplyPassPerks: p. ej. los emotes de los packs).
	  · Publish: pone los atributos públicos ("Wins", "VIP", "Setting_<clave>") y te
	    manda la copia de tu perfil por DataRemote ("Profile").
	RoundModule (registerPlayer)
	  · Atributo "InMenu" = true (estás en el menú principal).
	  · Te apunta en PlayerManager: Status "lobby", Role "na", sin jugar.
	  · Te carga el personaje con player:LoadCharacter() (en este juego los personajes
	    NO aparecen solos: Players.CharacterAutoLoads = false; así la ronda decide
	    cuándo y dónde apareces).
	  · Mientras InMenu es true tu HumanoidRootPart está anclado (applyMenuFreeze).
	    Si apareciste fuera del lobby, te pone en Workspace > RoundSpawns > LobbySpawn.
	  · Vigila tu personaje (watchCharacter): si muere o desaparece, decide qué pasa.
	TeamService           equipo "Lobby" y su grupo de colisión
	AdminService          tu nivel de admin → atributo "AdminLevel" (0 = no eres admin)
	AntiCheatService      comprueba si estás baneado; empieza a vigilar tu movimiento
	ClientIntegrityService te da una clave para los latidos de tu cliente
	RewardService         apunta al amigo que te invitó y cobra tus invitaciones
	BadgeAwardService     logro "First Time Playing" (y "Met the Owner" si el dueño
	                      está en el servidor)
	EmoteService, RagdollService, CorrectionService   empiezan a vigilar tu personaje

--------------------------------------------------------------------------------
3. ENTRA UN JUGADOR: LO QUE HACE SU CLIENTE
--------------------------------------------------------------------------------
	En el cliente NO hay un "Main": cada LocalScript arranca solo y a la vez.

	1. ReplicatedFirst > LoadingScreen (lo primero de todo)
	   · Enseña ReplicatedFirst > LoadingGui y quita la carga de Roblox.
	   · Espera a que el juego cargue y precarga imágenes (AssetIds), sonidos y
	     animaciones de los Settings y de la interfaz (ContentProvider:PreloadAsync).
	   · Al acabar: PlayerGui:SetAttribute("AssetsLoaded", true) y desaparece.

	2. StarterPlayerScripts > CustomMovementController (movimiento, cámara, animación)
	   · Inicializa sus módulos (MovementController, CameraController,
	     ShiftLockController, DashController, AnimatorModule, CrosshairController).
	   · Se engancha a cada personaje nuevo (CharacterAdded → bindCharacter): busca
	     Humanoid, HumanoidRootPart, el rig R6 y el Animator, y se lo pasa a cada
	     módulo en una tabla "context".
	   · Registra el orden de cada frame (parte 08).

	3. StarterPlayerScripts > Client > * (todos los demás)
	   · Cada uno busca SU pantalla en la PlayerGui (WaitForChild), conecta sus botones
	     y escucha lo que necesita: atributos, remotos, DataController.Changed...
	   · Los que enseñan cosas al empezar esperan a AssetsLoaded o al menú principal.
	   · DataController (un módulo, no un LocalScript) pide tu perfil al cargarse
	     (DataRemote:FireServer("Request")) por si llegó antes de que escuchara.

	4. MainMenuClient
	   · Espera a AssetsLoaded (máx. 45 s) y a que exista tu atributo InMenu.
	   · Si InMenu no es false, enseña el menú principal: oculta el HUD
	     (GuiVisibilityController.Hide("MainMenu")), quita tus controles, suspende la
	     cámara normal y pone la cámara del menú (Workspace > MenuCamera si existe; si
	     no, da vueltas alrededor de LobbySpawn).

--------------------------------------------------------------------------------
4. PULSAR PLAY
--------------------------------------------------------------------------------
	(cliente) MainMenuClient
	  1. Los elementos del menú salen deslizándose.
	  2. La cámara vuela en arco desde la del menú hasta detrás de tu personaje
	     (CameraController.BlendFrom).
	  3. El HUD vuelve cuando la cámara está llegando; tus controles, al final.
	  4. Al terminar el vuelo: RoundRemote:FireServer("Play").
	(servidor) RoundModule
	  5. player:SetAttribute("InMenu", false).
	  6. Ese cambio dispara applyMenuFreeze: comprueba que estés de pie en el lobby (si
	     no, te lleva a LobbySpawn) y desancla tu personaje.
	  7. Desde ahora eres "elegible": cuentas para empezar la siguiente ronda.
	(cliente) TutorialClient
	  8. Si nunca has hecho ni rechazado el tutorial, te pregunta si quieres hacerlo.

--------------------------------------------------------------------------------
5. EL JUGADOR SALE
--------------------------------------------------------------------------------
	· DataService guarda su perfil (save) y lo borra de la memoria.
	· GlobalStatsService sube sus estadísticas a las tablas globales.
	· RoundModule lo quita de la ronda (participants, revivir...) y PlayerManager lo
	  olvida. Si estaba jugando, para el modo es como si ya no estuviera (los modos
	  miran player.Parent y ctx.IsAlive).

--------------------------------------------------------------------------------
6. CUÁNDO SE GUARDAN LOS DATOS
--------------------------------------------------------------------------------
	Los datos viven en la memoria del servidor (DataService.Get(player)) y se
	escriben en el DataStore:
	  · al salir el jugador,
	  · cada 90 s (AUTOSAVE_INTERVAL) si algo cambió ("dirty"),
	  · al momento después de una compra con Robux (hay que guardar ANTES de decirle
	    a Roblox que la compra está entregada: parte 09),
	  · y al cerrarse el servidor (game:BindToClose espera hasta 25 s).
	Si cambias datos desde un script, usa SIEMPRE las funciones de DataService
	(AddCoins, Grant, MarkDirty...): marcan el perfil como cambiado y se lo mandan al
	cliente. Si modificas la tabla a mano y no llamas a MarkDirty, ni se guarda ni lo
	ve el jugador.

--------------------------------------------------------------------------------
7. LO QUE NO ARRANCA NINGÚN SCRIPT (para no buscarlo)
--------------------------------------------------------------------------------
	· La interfaz no se crea al arrancar: ya está hecha en StarterGui y Roblox la copia
	  a cada PlayerGui. Los scripts solo la rellenan.
	· Los mapas no están en el Workspace: se copian de ServerStorage > Maps al empezar
	  cada ronda y se borran al acabar.
	· La isla del tutorial igual: se pone en el Workspace solo mientras alguien la usa.
]==]

return nil
