--[==[
================================================================================
	GUÍA DE SEE OR DIE — 02 · CONCEPTOS DE ROBLOX
	Lo mínimo que necesitas saber de Roblox, explicado con ejemplos de ESTE juego.
================================================================================

--------------------------------------------------------------------------------
1. SERVIDOR Y CLIENTE: DOS ORDENADORES DISTINTOS
--------------------------------------------------------------------------------
	Cuando alguien juega hay dos tipos de máquinas:

	  SERVIDOR   un ordenador de Roblox. Hay UNO por partida (por "servidor" del
	             juego). Ve todo y lo que hace se le aplica a todo el mundo.
	  CLIENTE    el PC, móvil o consola de CADA jugador. Ve una copia del mundo y
	             solo controla su pantalla, sus teclas y su propio personaje.

	Lo que cambia el servidor (piezas, atributos, vida...) llega solo a todos los
	clientes: eso es "replicar". Lo que cambia un cliente se queda en su pantalla,
	con UNA excepción importante: la física de su propio personaje. Roblox deja que
	cada cliente mueva a su personaje (el cliente es su "dueño de red") y el servidor
	recibe la posición. Por eso en este juego:
	  · el dash, el slide y el supersalto se hacen en el cliente (si no, irían con
	    retraso) y el servidor solo los valida;
	  · el anti-trampas vigila esa posición que llega (un tramposo podría mentir);
	  · para empujar a alguien desde el servidor se usa una fuerza (LinearVelocity)
	    que se replica a su cliente, no se cambia su velocidad a mano
	    (DamageService.Knockback).

	Regla del juego: TODO lo que importa lo decide el servidor (daño, monedas,
	compras, cooldowns, quién gana). El cliente PIDE y ENSEÑA. Así, aunque alguien
	modifique su cliente, no puede darse monedas ni hacer daño de más.

--------------------------------------------------------------------------------
2. TIPOS DE SCRIPT Y DÓNDE SE EJECUTAN
--------------------------------------------------------------------------------
	Script        corre en el SERVIDOR. En este juego solo hay uno de verdad:
	              ServerScriptService > Server > Main (y los de dentro de la Tool del
	              RPG). Todo lo demás del servidor son ModuleScripts que Main arranca.
	LocalScript   corre en el CLIENTE, y solo si está en un sitio "de cliente":
	                StarterPlayerScripts    se copia a cada jugador UNA vez al entrar
	                                        (no se reinicia al morir). Aquí están
	                                        CustomMovementController y Client > *.
	                StarterCharacterScripts se copia al personaje cada vez que aparece
	                                        (aquí solo está Animate, vacío).
	                StarterGui              se copia a la PlayerGui (aquí no hay
	                                        scripts: la UI la manejan los de Client).
	                ReplicatedFirst         lo primero que corre (LoadingScreen).
	                dentro de una Tool      mientras está en tu mochila o en tu mano
	                                        (los scripts del RPG).
	              Un LocalScript en el Workspace NO corre (por eso los scripts de
	              Workspace > "first person use" son solo una referencia).
	ModuleScript  no corre solo: es una tabla de funciones que otros scripts cargan
	              con require(). Corre en el lado (servidor o cliente) de quien lo
	              pide. La mayoría del juego son ModuleScripts.

	OJO: require() da UNA copia por lado. El servidor tiene su DamageService y cada
	cliente tendría el suyo si lo pidiera. Y la barra de comandos de Studio tiene otra
	copia distinta: si haces require desde ahí durante una prueba, NO tocas el juego
	que está corriendo (por eso para probar se usan los comandos de admin).

--------------------------------------------------------------------------------
3. QUÉ VE CADA LADO (dónde poner las cosas)
--------------------------------------------------------------------------------
	ServerScriptService   solo el servidor. Aquí va la lógica del servidor.
	ServerStorage         solo el servidor. Cosas guardadas que se copian cuando hacen
	                      falta: mapas, armas, la isla del tutorial.
	ReplicatedStorage     servidor Y clientes. Ajustes (Settings), módulos compartidos,
	                      remotos, animaciones, plantillas (Assets).
	Workspace             el mundo: lo ven todos (el lobby y el mapa de la ronda).
	StarterGui            las pantallas; cada jugador recibe su copia en PlayerGui.
	                      En este juego todas tienen ResetOnSpawn = false: no se
	                      reinician al morir (los scripts no tienen que volver a
	                      buscarlas).
	StarterPlayer         los scripts del jugador (ver arriba).

	Por eso los ajustes están en ReplicatedStorage > Settings: así el servidor (que
	decide) y el cliente (que enseña precios, cooldowns, teclas...) leen los MISMOS
	números.

--------------------------------------------------------------------------------
4. ModuleScripts, require y los "servicios" de este juego
--------------------------------------------------------------------------------
	Casi todos los módulos del servidor siguen el mismo molde:

		local DamageService = {}              -- la tabla que se devuelve
		function DamageService.Apply(...) ... end   -- funciones públicas
		local function rootOf(model) ... end        -- funciones internas (local)
		return DamageService

	Y se usan así desde otro script:

		local Modules = game:GetService("ServerScriptService").Server.Modules
		local DamageService = require(Modules.DamageService)
		DamageService.Apply(atacante, personaje, 20, { Source = "Espada" })

	Muchos tienen una función Start() que conecta sus remotos y eventos. Main llama a
	todas en orden al arrancar el servidor (parte 03). Si un módulo necesita otro,
	lo pide con require arriba del todo.

	Funciones públicas = las que están en la tabla (DamageService.Apply). Funciones
	internas = "local function" (solo se usan dentro del archivo). La Reference
	(Docs > Reference) marca cada una como PÚBLICA o interna.

	Los ajustes se cargan siempre igual:

		local SettingsFolder = game:GetService("ReplicatedStorage"):WaitForChild("Settings")
		local ShopConfig = require(SettingsFolder:WaitForChild("ShopConfig"))

	WaitForChild espera a que exista (en el cliente las cosas llegan poco a poco).
	FindFirstChild no espera: devuelve nil si aún no está. Por eso en el cliente casi
	todo usa WaitForChild.

--------------------------------------------------------------------------------
5. REMOTOS: LOS CABLES ENTRE CLIENTE Y SERVIDOR
--------------------------------------------------------------------------------
	Un cliente no puede llamar a una función del servidor directamente. Tiene que
	mandar un mensaje por un "remoto". Están todos en ReplicatedStorage > Shared >
	Remotes (y uno suelto, ReplicatedStorage > RPG_GlobalFX).

	RemoteEvent           mensaje de ida, sin respuesta (como un SMS)
	  cliente → servidor   Remoto:FireServer(datos)      servidor: Remoto.OnServerEvent
	  servidor → cliente   Remoto:FireClient(jugador, datos) / Remoto:FireAllClients(datos)
	                                                     cliente: Remoto.OnClientEvent
	RemoteFunction        pregunta con respuesta (como una llamada)
	  cliente → servidor   local ok, resultado = Remoto:InvokeServer(datos)
	                       servidor: Remoto.OnServerInvoke = function(jugador, datos)
	                                    return ok, resultado end
	                       (El cliente se queda esperando la respuesta. El servidor
	                       NUNCA pregunta al cliente con InvokeClient: si el cliente no
	                       contesta, el servidor se quedaría colgado.)
	UnreliableRemoteEvent como RemoteEvent pero sin garantía de llegada: para cosas que
	                      se mandan cada frame (HitboxRemote: tu posición).

	Convención de este juego: el PRIMER dato es el nombre de la acción.
		RoundRemote:FireServer("Play")                 -- "he pulsado PLAY"
		AbilityRemote:FireServer("Use", "Leap", nil)    -- "uso Supersalto"
		ShopRemote:InvokeServer("Spin", "SurvivorNormal") -- "quiero girar"
	Y el servidor hace:  if action == "Play" then ... elseif action == "Stuck" then ...

	El servidor recibe SIEMPRE como primer parámetro el jugador que lo mandó (Roblox
	lo pone, no se puede falsificar). Lo demás lo manda el cliente y PUEDE SER
	MENTIRA: por eso cada servicio comprueba el tipo (type(x) == "string"), que el
	objeto exista en el Config, que el jugador lo tenga, el cooldown, el estado...
	y las RemoteFunctions llaman a AntiCheatService.Throttle para limitar el spam.

	Ejemplo completo del juego (reclamar la recompensa diaria):
	  1. (cliente) DailyRewardsClient: pulsas CLAIM →
	       RewardsRemote:InvokeServer("ClaimDaily")
	  2. (servidor) RewardService: Throttle → comprueba tu racha y el día UTC →
	       RewardService.Grant → DataService.AddCoins(...)
	  3. (servidor) DataService.Publish → DataRemote:FireClient(tú, "Profile", copia)
	  4. (cliente) DataController recibe el perfil → dispara DataController.Changed
	  5. (cliente) HudClient (escucha Changed) cambia el número de monedas; el panel
	       de diarias se redibuja con el día marcado.
	  6. La RemoteFunction devuelve (true, premio) y el panel enseña la animación.

	La lista completa de remotos y sus acciones está en 17_Glosario.

--------------------------------------------------------------------------------
6. ATRIBUTOS: EL ESTADO VISIBLE DE TODO
--------------------------------------------------------------------------------
	Un atributo es un valor con nombre pegado a una instancia (jugador, personaje,
	Workspace, una pieza, un botón...). Se usan muchísimo aquí:

		player:SetAttribute("Status", "game")          -- (servidor) escribir
		local status = player:GetAttribute("Status")    -- leer
		player:GetAttributeChangedSignal("Status"):Connect(function()
			-- (cliente) reaccionar cuando cambia
		end)

	Si lo escribe el servidor, llega a todos los clientes solo. Si lo escribe un
	cliente, solo cambia en su pantalla (algunos atributos locales: "InputMode",
	"WeaponStashed").

	Ejemplo: el ciego ve a oscuras porque el servidor (PlayerManager) le pone el
	atributo "Blind" = true, y su cliente (BlindVisionClient) escucha ese atributo
	y enciende la oscuridad. Nadie manda un mensaje "ponte ciego": basta el atributo.

	Atributos de TIEMPO: muchos guardan "hasta cuándo" (StunnedUntil, ShieldUntil,
	ParryUntil, ChannelEnds, PhaseEndsAt...). Su valor es la hora del servidor:
		workspace:GetServerTimeNow()     -- la misma en el servidor y en los clientes
	Así cada cliente puede calcular cuánto falta sin preguntar. NO uses os.clock()
	para esto (es distinto en cada máquina).

	Atributos "Stamp" (HitStamp, DashStamp, SlideStamp, AttackStamp, EmoteStamp...):
	guardan la hora en que pasó algo. Cuando cambian, los clientes saben que ha
	vuelto a pasar (p. ej. reproducir la animación de golpe recibido).

	Atributos en la UI y en el mundo: también sirven para configurar sin código.
	  Botón con OpensPanel = "Shop"   → al pulsarlo se abre la tienda (PanelController)
	  Texto con Anim = "Shine"        → brilla cada pocos segundos (UiAnimator)
	  Mapa con Thumbnail = "rbxassetid://..." → imagen en el cartel de votación

	Para verlos: dale a Play, selecciona tu jugador (Players > tu nombre) o tu
	personaje (Workspace > tu nombre) y mira la sección Attributes de Propiedades.
	Todos los atributos del juego están explicados en 17_Glosario.

--------------------------------------------------------------------------------
7. EVENTOS Y SEÑALES
--------------------------------------------------------------------------------
	Roblox da eventos (Players.PlayerAdded, Humanoid.Died, Button.Activated...):
		Players.PlayerAdded:Connect(function(player) ... end)

	Los servicios del juego también publican los suyos con BindableEvent, para que
	otros reaccionen sin que el primero los conozca:
		DamageService.Hit      (atacante, objetivo, info, resultado)   cada golpe
		DamageService.Killed   (asesino, víctima, fuente)              cada muerte
		DataService.Changed    (jugador, perfil)                       datos cambiados
		CoinService.Collected  (jugador, cantidad)                     moneda recogida
	Ejemplo: RoundModule escucha DamageService.Hit para avisar al modo (OnHit), y
	BadgeAwardService escucha Killed para dar el logro de la primera eliminación.
	En el cliente: DataController.Changed, InputController.Changed,
	CameraController.FirstPersonChanged...

--------------------------------------------------------------------------------
8. LA LIBRERÍA task Y pcall
--------------------------------------------------------------------------------
	task.wait(s)          espera s segundos (sin parar el resto del juego)
	task.spawn(f, ...)    ejecuta f ya, en paralelo (no espera a que termine)
	task.delay(s, f)      ejecuta f dentro de s segundos
	task.defer(f)         ejecuta f un instante después (al final de este paso)

	pcall(f, ...)         ejecuta f y, si da error, NO rompe el script: devuelve
	                      false y el mensaje. Se usa en todo lo que puede fallar por
	                      culpa de fuera: DataStores, compras, cargar personajes,
	                      InvokeServer, y las funciones de los modos (si un modo tiene
	                      un error, la ronda sigue y vuelve al lobby).
		local ok, err = pcall(function()
			player:LoadCharacter()
		end)
		if not ok then warn("No se pudo cargar: " .. tostring(err)) end

--------------------------------------------------------------------------------
9. OTRAS PIEZAS DE ROBLOX QUE USA EL JUEGO
--------------------------------------------------------------------------------
	Personaje R6        el juego es SOLO R6 (6 partes: Head, Torso, brazos, piernas +
	                    HumanoidRootPart). Humanoid = vida, velocidad, salto.
	                    HumanoidRootPart = la "raíz": su posición es la del personaje.
	Motor6D             las articulaciones (cuello, hombros, caderas, RootJoint).
	Animator            reproduce animaciones (AnimationTrack). Las del jugador local se
	                    replican solas a los demás.
	CollectionService   etiquetas (tags) en instancias: "MapCoin" (monedas del mapa),
	                    "AnimatedNPC" (muñecos del tutorial), "SecretDuck" (logro).
	Collision groups    grupos de colisión: "Team_<equipo>" para que los compañeros no
	                    choquen, "Ragdoll" para los cuerpos (TeamService, RagdollService).
	DataStoreService    guardar datos entre partidas (DataService, LiveOps, tablas).
	MessagingService    mensajes entre TODOS los servidores (anuncios, códigos en
	                    directo, eventos globales).
	MarketplaceService  compras con Robux: pases (GamePass) y productos (DeveloperProduct).
	BadgeService        dar logros.
	TextService         filtrar textos que escriben los jugadores (obligatorio).
	ContextActionService enlazar teclas/botones a acciones, con prioridad, y crear los
	                    botones táctiles de móvil (parte 11).
	TweenService        animar propiedades suavemente (UI, focos, puertas).
	RunService          bucles por frame: Heartbeat, PreSimulation, BindToRenderStep.
	                    RunService:IsStudio() = ¿estamos probando en Studio?

--------------------------------------------------------------------------------
10. CÓMO ESTÁ ESCRITO EL CÓDIGO (para leerlo sin perderte)
--------------------------------------------------------------------------------
	· Cada script empieza con --!strict (Luau con tipos: Studio subraya errores) y una
	  cabecera --[[ Nombre / Tipo / Ruta / qué hace ]]. LEE SIEMPRE LA CABECERA: dice
	  qué hace el script, su API y su interfaz.
	· Luego: servicios (GetService), requires, constantes en MAYÚSCULAS
	  (DEATH_SCREEN_TIME = 10), variables de estado, funciones y, al final, las
	  conexiones o Start().
	· Los tipos (export type Context = {...}) describen tablas: no hacen nada al
	  ejecutar, solo ayudan a Studio a avisarte de errores.
	· "if x then a else b" en una línea es la forma Luau del operador ternario.
	· Los avisos de consola empiezan con el nombre del script: "[RoundModule] ...".
]==]

return nil
