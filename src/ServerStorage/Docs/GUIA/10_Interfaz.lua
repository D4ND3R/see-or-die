--[==[
================================================================================
	GUÍA DE SEE OR DIE — 10 · LA INTERFAZ
	StarterGui (las pantallas) · Shared > Controllers (PanelController,
	GuiVisibilityController, UiVfxController, UiAnimator, TransitionController...)
================================================================================

--------------------------------------------------------------------------------
1. LAS REGLAS DE LA UI DE ESTE JUEGO
--------------------------------------------------------------------------------
	1. Toda la UI está HECHA EN STUDIO, en StarterGui. Ningún script la crea.
	   Los scripts solo cambian Text, Image, Visible, colores y tamaños.
	2. Todo en SCALE (porcentajes de la pantalla), no en píxeles (Offset). Para que
	   algo no se deforme: UIAspectRatioConstraint (DominantAxis = Height si debe
	   caber en alto). No hay scripts que reescalen la UI (se quitaron a propósito).
	3. Los scripts encuentran las cosas POR NOMBRE (Panel, Title, Back, Close,
	   Grid...). Puedes mover, redimensionar y recolorear lo que quieras; si cambias
	   un NOMBRE, el script deja de encontrarlo. La cabecera de cada script de Client
	   lista los nombres que usa ("GUI en StarterGui > ShopGui: Panel > Title · Back...").
	4. Lo que se repite (tarjetas, filas) es una PLANTILLA dentro de una carpeta
	   "Templates" de esa pantalla: el script la clona (Clone) y la rellena. Para
	   cambiar el aspecto de todas las tarjetas, edita la plantilla.
	5. Todas las ScreenGui tienen ResetOnSpawn = false (no se reinician al morir).
	6. Textos para el jugador en inglés.
	7. Fuente LuckiestGuy: dibuja las letras un poco por encima del centro. Cada texto
	   con esa fuente lleva un UIPadding (arriba +0.115, abajo -0.115; atributo
	   FontYFix). Si creas un texto nuevo con esa fuente, copia uno que ya exista.
	8. Iconos: solo los del "Free Icon Pack" (marcados en Shared > Modules >
	   AssetIds). Lo que aún no tiene arte usa "IconQuestion" (el "?").

--------------------------------------------------------------------------------
2. LAS PANTALLAS (StarterGui) Y QUIÉN LAS MANEJA
--------------------------------------------------------------------------------
	DisplayOrder más alto = se dibuja encima. Entre paréntesis, el script.
	  HudGui (5)             vida, monedas, victorias, AbilityBar, WeaponSlot,
	                         StatusBar, NoiseMeter, Toasts, Popups (HudClient,
	                         AbilitiesClient, WeaponSlotClient, NoiseMeterClient)
	  PlayerListGui (8)      lista de jugadores (PlayerListClient)
	  RoundGui (10)          estado de la ronda, reloj, equipo, ganador
	                         (RoundGuiScript)
	  CustomMovementCrosshair (10)  punto del Shift Lock (CrosshairController)
	  SoundIndicatorGui (15) flechas de los ruidos (NoiseClient)
	  AdminAbuseGui (15)     banner del Admin Abuse (AdminAbuseClient)
	  MenuGui (19)           barra izquierda (Menu), MENÚ (Hub), MenuToggle (MenuClient)
	  InventoryGui (20)      habilidades (InventoryClient)
	  ArmoryGui (20)         armas y skins (ArmoryClient)
	  EmotesGui (21)         sección de emotes + rueda (EmotesClient)
	  ShopGui (22)           tienda + capa del giro (ShopClient)
	  LeaderboardGui (23)    clasificaciones (LeaderboardClient)
	  DailyRewardsGui (24)   diarias (DailyRewardsClient)
	  GroupRewardsGui (24), InviteGui (24)   cabinas del lobby (SocialRewardsClient)
	  ModeVoteGui (25)       votación de modo (ModeVoteClient)
	  AnnouncementGui (50)   anuncios globales (AnnouncementClient)
	  UiEffectsGui (50)      capa de partículas de la UI (UiVfxController)
	  ResultsGui (60)        cinemática y tabla de resultados (CutsceneClient)
	  MatchLoadingGui (800)  carga de la partida (MatchLoadingClient)
	  DeathGui (850)         pantalla de muerte (DeathClient)
	  MainMenuGui (900)      menú principal (MainMenuClient)
	  SettingsGui (950), CreditsGui (950), CodesGui (951)   paneles que se abren
	                         también desde el menú principal (por eso van encima)
	  TutorialGui (960)      tutorial (TutorialClient)
	  TransitionGui (1000)   la cortina de transición (TransitionController)
	  ReplicatedFirst > LoadingGui   pantalla de carga inicial (LoadingScreen)
	  Restos vacíos: StarterGui > ScreenGui y StarterGui > Modules (sin uso).

--------------------------------------------------------------------------------
3. LOS PANELES (PanelController)
--------------------------------------------------------------------------------
	Un "panel" es una ventana del menú: solo hay UNO abierto a la vez.
	  PanelController.Register("Shop", marcoDelPanel, alAbrir?, alCerrar?)
	  PanelController.Open("Shop", argumento?)   (argumento: p. ej. la pestaña)
	  PanelController.Close("Shop") · Toggle · CloseAll · IsOpen · AnyOpen
	  PanelController.Back("Shop")     Volver: al MENÚ ("Hub") si existe, si no cierra
	  PanelController.LobbyOnly("Shop") se cierra solo si sales del lobby
	Paneles registrados: Hub, Inventory, Armory, Emotes, EmoteWheel, Shop, Settings,
	Credits, Leaderboards, DailyRewards, Codes, GroupRewards, Invite, TutorialPrompt.

	Lo que hace solo al registrar un panel:
	  · conecta su botón "Back" (el "Close" lo conecta cada script: closeButton.Activated →
	    PanelController.Close("Nombre")),
	  · conecta los botones DE DENTRO de ese panel con el atributo OpensPanel =
	    "NombreDePanel" (y si tienen ShopTab = "Passes", se lo pasa al abrir: abre la
	    tienda en esa pestaña). OJO: solo los que ya existen dentro del panel al
	    registrarlo. Un botón fuera de cualquier panel registrado (p. ej. en la barra
	    de la izquierda) necesita su línea de código: PanelController.Open("Nombre").
	  · al abrir: animación de entrada (UiVfxController.OpenPanel), suelta el ratón
	    del Shift Lock, y con mando selecciona su botón principal (cruceta + A; B =
	    volver).
	"En el lobby" para los paneles = Status lobby, noplay o spectator (los muertos
	que esperan también pueden comprar).

	El MENÚ (MenuGui > Hub > Tiles): algunos mosaicos los conecta su propio script
	(InventoryButton → InventoryClient, ShopButton → ShopClient...) y otros solo
	llevan OpensPanel (StatsTile → "Leaderboards", CodesButton → "Codes"). En partida
	las secciones del lobby salen con candado.

--------------------------------------------------------------------------------
4. OCULTAR EL HUD CUANDO ALGO OCUPA LA PANTALLA (GuiVisibilityController)
--------------------------------------------------------------------------------
	  GuiVisibilityController.Hide("MiClave")   oculta las pantallas del HUD
	  GuiVisibilityController.Show("MiClave")
	Cada sistema usa SU clave ("MainMenu", "MatchLoading", "Cutscene", "Death"...).
	La UI vuelve cuando NINGUNA clave la oculta (así dos sistemas no se pisan). Las
	pantallas que oculta: HUD_SCREENS (HudGui, MenuGui, RoundGui, PlayerListGui,
	SoundIndicatorGui, la mira, InventoryGui, ArmoryGui, EmotesGui, ShopGui,
	ModeVoteGui, SpectateGui). Si un script enciende una pantalla mientras está
	oculta, se recuerda y se enciende al final.

--------------------------------------------------------------------------------
5. EFECTOS DE BOTONES Y PANELES (UiVfxController)
--------------------------------------------------------------------------------
	· AutoBind(PlayerGui) (lo llama HudClient): TODO botón, también los que
	  aparezcan después, se aplasta y rebota, saca un anillo y suena al pulsarlo. Si
	  el script del botón no pone su propio sonido en ese momento, suena "UIPress".
	  Un botón con el atributo UiFx = false se salta.
	· BindButton(botón, { Sound = false, Hover = false })  a mano para un botón.
	· Ring(gui) · Pop(gui) · Shake(gui) (acción denegada) · Pulse(gui) (latido;
	  devuelve una función para pararlo) · Stagger(contenedor) (hijos uno tras otro)
	· OpenPanel / ClosePanel (los usa PanelController).
	· Burst(id, en) partículas de UiEffectData dibujadas con ImageLabels (los
	  ParticleEmitter no se ven en la UI).
	Respeta "Reducir movimiento" de Roblox (GuiService.ReducedMotionEnabled) y el
	ajuste del jugador "UI effects".

--------------------------------------------------------------------------------
6. ANIMAR SIN CÓDIGO: ATRIBUTOS (UiAnimator, lo arranca UiAnimClient)
--------------------------------------------------------------------------------
	Pon estos atributos a cualquier elemento en Studio:
	  Anim = "Bob, Shine"    bucles (se juntan con comas):
	     Bob (sube y baja) · Float (más lento, con giro) · Wiggle (se menea a ratos) ·
	     Breathe (crece y encoge) · Spin (gira) · Shine (franja de brillo) ·
	     Glow (su UIStroke parpadea)
	     (Bob y Float no funcionan dentro de un UIListLayout/UIGridLayout)
	  AnimSpeed = 1 · AnimAmount = 1        velocidad e intensidad
	  Entrance = "Left" | "Right" | "Top" | "Bottom" | "Pop"   entra cada vez que su
	     ScreenGui se enciende · EntranceDelay = 0
	Desde código: UiAnimator.CountTo(texto, desde, hasta, segundos) cuenta un número.

--------------------------------------------------------------------------------
7. OTRAS PIEZAS DE LA UI
--------------------------------------------------------------------------------
	TransitionController   la cortina inclinada (TransitionGui: Wipe + Content).
	  Cover({ Text, Sub, Hold }) tapa y espera · Reveal() destapa · Flash() tapa un
	  momento · IsCovered(). Se destapa sola si pasa Hold (10 s) para que nadie se
	  quede con la pantalla tapada. TransitionClient decide cuándo sale (parte 04).
	Toasts (avisos del HUD)  desde el servidor: DataService.Notify(jugador, "Toast",
	  { Text = "...", Icon = "IconCoin" }); desde el cliente:
	  DataController.Notify("Toast", { Text = "..." }). Los pinta HudClient con
	  HudGui > Templates > Toast.
	ScrollCanvasClient     arregla la altura de TODAS las listas con scroll
	  (AutomaticCanvasSize se equivoca con separaciones en Scale). Atributo
	  NoAutoCanvas = true en un ScrollingFrame para que no lo toque.
	RarityConfig.StyleCard(tarjeta, rareza)   colorea una tarjeta según su rareza
	  (inventarios y tienda).
	EmotePreviewController.Attach(icono, emote)  icono = tu personaje bailando en un
	  ViewportFrame.
	InputController.ApplyBadge(texto, tecla, botónMando)   la insignia de tecla de un
	  botón: letra con teclado, icono del mando (hijo ImageLabel "PadIcon"), nada en
	  táctil (parte 11).
	Imágenes: AssetIds.Images.<Clave> (Shared > Modules > AssetIds). En los Config
	  se escribe la clave ("IconCoin"), nunca el rbxassetid.

--------------------------------------------------------------------------------
8. CÓMO ES POR DENTRO UN SCRIPT DE PANEL (molde que siguen todos)
--------------------------------------------------------------------------------
		-- 1. Servicios y módulos
		local Players = game:GetService("Players")
		local ReplicatedStorage = game:GetService("ReplicatedStorage")
		local Controllers = ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Controllers")
		local PanelController = require(Controllers:WaitForChild("PanelController"))
		local DataController = require(Controllers:WaitForChild("DataController"))

		-- 2. Buscar SU pantalla por nombre (la hizo alguien en Studio)
		local gui = Players.LocalPlayer:WaitForChild("PlayerGui"):WaitForChild("MiGui")
		local panel = gui:WaitForChild("Panel")

		-- 3. Rellenar (clonando plantillas) cada vez que se abre o cambian los datos
		local function render() ... end

		-- 4. Registrar el panel y escuchar cambios
		PanelController.Register("MiPanel", panel, render)
		DataController.Changed:Connect(function()
			if PanelController.IsOpen("MiPanel") then render() end
		end)

		-- 5. Botones: piden cosas al servidor, NUNCA deciden ellos
		panel.Comprar.Activated:Connect(function()
			local ok, motivo = ShopRemote:InvokeServer("BuyPass", "VIP")
		end)
	La receta completa para añadir un panel nuevo está en 15_Recetas.
]==]

return nil
