--[==[
================================================================================
	GUÍA DE SEE OR DIE — 17 · GLOSARIO
	Todos los atributos, remotos, almacenes de datos y palabras raras del juego.
	(quién lo ESCRIBE → quién lo LEE). "hora" = workspace:GetServerTimeNow().
================================================================================

--------------------------------------------------------------------------------
A. ATRIBUTOS DEL WORKSPACE
--------------------------------------------------------------------------------
	RoundStatus       fase de la ronda: waiting, intermission, mapvote, modevote,
	                  loading, ingame, gameover (RoundModule → casi todos los clientes)
	RoundTime         segundos que quedan de la fase (RoundModule → MusicController)
	RoundMode         modo de la ronda en curso, o nada (RoundModule → habilidades,
	                  atrapar...)
	RoundWinner       título del ganador al acabar (RoundModule)
	PhaseDuration     cuánto dura la fase actual (RoundModule → reloj de RoundGuiScript)
	PhaseEndsAt       hora en que acaba la fase (RoundModule → reloj)
	MinPlayers        jugadores necesarios (RoundModule → RoundGuiScript)
	EligiblePlayers   cuántos pueden entrar ya (RoundModule → RoundGuiScript)
	VoidHeight        por debajo de esto es vacío (SafetyService → SafetyClient)
	KingUserId        UserId del rey en el modo King (King)
	AdminAbuse, AdminAbuseEndsAt, AdminAbuseTitle   Admin Abuse en marcha
	                  (AdminFun → AdminAbuseClient)
	GlobalCoinMultiplier, GlobalCoinMultiplierEndsAt   multiplicador global
	                  (GlobalEventsService → HudClient)
	ServerGravity     gravedad del servidor (ClientIntegrityService → IntegrityClient)

--------------------------------------------------------------------------------
B. ATRIBUTOS DEL JUGADOR (Player)
--------------------------------------------------------------------------------
	Status            "lobby" | "noplay" | "game" | "spectator" (PlayerManager)
	Role              "blind" | "survivor" | "na" (PlayerManager)
	Team              Lobby, Blind, Survivor, Red, Blue, King, Challenger, Solo
	                  (TeamService)
	Alive             vivo en la ronda (PlayerManager)
	Playing           juega la ronda actual (PlayerManager)
	Blind             true = ve a oscuras AHORA (ciego vivo en partida; se quita al
	                  acabar) (PlayerManager → BlindVisionClient...)
	InMenu            en el menú principal: no juega (RoundModule ← "Play")
	InTutorial        haciendo el tutorial: no juega (TutorialService)
	Wins              victorias (DataService → PlayerListClient)
	VIP               tiene el pase VIP (DataService → votos, lista, chat)
	Setting_<Clave>   cada ajuste del panel SETTINGS (DataService → SettingsClient)
	AdminLevel        0-3 (AdminService → AdminClient)
	WhistleDeadline   hora del próximo silbido obligatorio (AbilityService →
	                  AbilitiesClient)
	NoiseLevel        0-100, sound-o-meter (NoiseMeterService → NoiseMeterClient)
	InputMode         "Keyboard" | "Touch" | "Gamepad" (InputController, solo local)

--------------------------------------------------------------------------------
C. ATRIBUTOS DEL PERSONAJE (Character)
--------------------------------------------------------------------------------
	Estados que bloquean
	  StunnedUntil      hora hasta la que está aturdido (DamageService.Stun)
	  MovementLocked    inmovilizado (cargando la autodestrucción) (AbilityService)
	  Frozen            congelado mientras todos cargan el mapa (PlayerManager); el
	                    menú principal también lo pone en local (MainMenuClient)
	  ChannelEnds       hora en que acaba la carga de la autodestrucción; mientras,
	                    invulnerable (AbilityService)
	  Ragdoll           muerto hecho un muñeco (RagdollService)
	Defensas
	  ShieldUntil       hora hasta la que tiene escudo (habilidad Shield)
	  ParryUntil / ParryFailUntil   ventanas del Parry (DamageService)
	  ParrySuccessStamp / ParriedStamp   marcas de un parry bueno (para los efectos)
	Velocidad (se multiplican; MovementController)
	  RoleSpeedMultiplier      la del papel (ctx.SetRole)
	  MovementSpeedMultiplier  habilidades, parry, comandos
	  SlowMultiplier           ralentizaciones
	  CombatSpeedMultiplier    combate cuerpo a cuerpo
	  MovementSprintDisabled   no puede esprintar
	Marcas de tiempo ("Stamp" = cuándo pasó; al cambiar, los clientes reaccionan)
	  HitStamp          recibió un golpe con empujón (animación de golpe)
	  DashStamp/DashDir hizo un dash (animación + ventana del anti-trampas)
	  SlideStamp        se deslizó (animación + hitbox baja)
	  AttackStamp / AttackClip / AttackSpeed / AttackWeapon   disparó (animación)
	  EmoteStamp / EmoteClip / EmoteSpeed   emote que baila (EmoteService)
	  CatchStamp        intentó atrapar (CatchService)
	  TeleportedAt      el servidor lo teletransportó (anti-trampas no lo cuenta;
	                    efecto de llegada)
	  RescuedAt         lo rescataron del vacío (SafetyClient frena la caída)
	  MovementGraceUntil  hasta cuándo el anti-trampas no mira su movimiento
	Otros
	  Ghost, Stealth    habilidades activas (sin detectar / sin huellas)
	  Juggernaut        es el juggernaut (modo Juggernaut)
	  AdminFly / AdminFlySpeed   volando con el comando fly (→ AdminFlyClient)
	  FirstPerson       en primera persona (CameraController, local)
	  WeaponStashed     arma guardada durante un impulso (DashController, local)
	  WeaponTarget      (en un muñeco) se le puede hacer daño aunque no sea jugador
	En piezas: AdminTransparency (comando invisible), AdminScale (bighead).

--------------------------------------------------------------------------------
D. ATRIBUTOS DE LAS ARMAS (Tool)
--------------------------------------------------------------------------------
	WeaponName        clave de WeaponsConfig (WeaponService → WeaponClient)
	MeleeWeapon       es cuerpo a cuerpo (→ MeleeClient)
	ItemName, ItemIcon, ItemRarity, ItemOrder, ItemDescription, ItemSkin,
	ItemSkinRarity, ItemColor   cómo se ve en el botón del arma (WeaponSlotClient)
	CooldownEnds / CooldownTime   recarga en curso (WeaponClient → WeaponSlotClient)
	Skin / SkinRainbow  skin aplicada / color que cambia (SkinApplier → WeaponClient)

--------------------------------------------------------------------------------
E. ATRIBUTOS QUE PONES TÚ EN STUDIO (configuran sin código)
--------------------------------------------------------------------------------
	UI
	  OpensPanel = "Nombre"     el botón abre ese panel (dentro de un panel registrado)
	  ShopTab = "Passes"        con OpensPanel = "Shop": la pestaña
	  Anim, AnimSpeed, AnimAmount, Entrance, EntranceDelay   animaciones (UiAnimator)
	  UiFx = false              el botón no rebota ni suena solo (UiVfxController)
	  NoAutoCanvas = true       ScrollCanvasClient no toca ese ScrollingFrame
	  FontYFix                  marca del UIPadding que centra LuckiestGuy
	  TrackStart / TrackEnd     zona de la imagen que ocupa el relleno (barra de vida)
	  PassId / SpinId / ProductId   qué pase / giro / producto es esa tarjeta (tienda)
	  BoardId                   qué tabla enseña un tablero o pestaña de clasificación
	  LayoutVersion, HeaderVersion   marcas de los constructores de UI (no tocar)
	Mundo
	  Thumbnail (mapa)          imagen del cartel de votación
	  Bounds (mapa, Vector3)    zona donde salen monedas si no hay CoinSpawns
	  PartCount (mapa)          lo pone el servidor: piezas que tiene que cargar el cliente
	  EmitCount, EmitDelay (ParticleEmitter), CleanupAfter (Part)   plantillas de VFX
	  BlindEchoIgnore, EchoGroupWhole   cómo trata el eco del ciego a un objeto
	  TutorialCoin, Step, Spawn, Origin   piezas del tutorial
	  Target (focos), Origin   escenario de los ganadores (WinnerStage)
	  PublishedId               id publicado de una animación (AnimationSources)

--------------------------------------------------------------------------------
F. ETIQUETAS (CollectionService)
--------------------------------------------------------------------------------
	MapCoin       monedas del mapa (CoinService → WorldFxClient las hace girar)
	AnimatedNPC   muñecos que anima cada cliente (tutorial)
	SecretDuck    el patito del logro Rubber Duck

--------------------------------------------------------------------------------
G. REMOTOS (ReplicatedStorage > Shared > Remotes)   c→s cliente a servidor
--------------------------------------------------------------------------------
	RoundRemote (RE)     c→s Play, Vote, MatchReady, LeaveMatch, Stuck, Revive
	                     s→c Transition, MatchLoading, ModeVote, ModeVoteEnd, Announce,
	                         Death, Revived, ReviveFailed, Cutscene, Summary, Cancel
	RoundGuiRemote (RE)  s→c (estado, segundos, info) · c→s pedirlo (RoundGuiScript)
	ChangeStateRemote (RF)  lobby ↔ noplay (MenuClient → PlayerManager)
	DataRemote (RE)      s→c Profile, Toast, CoinGain, SpinResult, Tutorial...
	                     c→s Request (DataController pide su perfil)
	LoadoutRemote (RF)   SetAbilities, EquipWeapon, EquipSkin, SetEmoteSlot, Setting
	ShopRemote (RF)      GetShop, BuyDaily, Spin, BuyPass, BuyProduct
	RewardsRemote (RF)   ClaimDaily, RestoreDaily, SkipDaily, ClaimGroup, Redeem
	TutorialRemote (RF)  Start, Decline, Skip
	StatsRemote (RF)     Leaderboards
	AbilityRemote (RE)   c→s Use, Cancel, Dash, Slide, Whistle
	MeleeRemote (RE)     c→s Swing, Action, Hit · s→c init, startray, suddenraystop,
	                     bar, stopbar, isholding, trackbool, showredcross, changestate
	WeaponRemote (RE)    c→s Fire (tool, dirección) · s→c Shot (trazadoras)
	CatchRemote (RE)     c→s Catch
	EmoteRemote (RE)     c→s Play (emote), Stop
	NoiseRemote (RE)     s→c ruidos (NoiseService → NoiseClient)
	EffectRemote (RE)    s→c efectos (EffectService → EffectsClient)
	AnnounceRemote (RE)  s→c anuncios globales (LiveOpsService → AnnouncementClient)
	IntegrityRemote (RE) latidos (IntegrityClient ↔ ClientIntegrityService)
	HitboxRemote (URE)   c→s tu posición cada frame (HitboxClient → LagCompensation)
	ReplicatedStorage > RPG_GlobalFX (RE)  s→c Rocket, Explosion (→ ExplosionFxClient)
	RE = RemoteEvent · RF = RemoteFunction · URE = UnreliableRemoteEvent

--------------------------------------------------------------------------------
H. DATOS GUARDADOS (DataStores) Y MENSAJES ENTRE SERVIDORES
--------------------------------------------------------------------------------
	PlayerData_v1            perfil de cada jugador (DataService)
	InviteCredits_v1         invitaciones pendientes de cobrar (RewardService)
	LiveOps_v1               códigos en directo y sus usos (LiveOpsService)
	GlobalEvents_v1          multiplicador global (GlobalEventsService)
	GlobalAbuse_v1           GLOBAL ADMIN ABUSE en marcha (GlobalAbuseService)
	Leaderboard_<Id>_<Ver>   tablas globales (OrderedDataStore, GlobalStatsService)
	MessagingService: GlobalAnnounce, LiveCodes, GlobalAdminAbuse y los de
	GlobalEventsService (avisos al resto de servidores).
	OJO: cambiar el nombre de un DataStore = empezar de cero (los datos viejos se
	quedan en el antiguo). No lo cambies.

--------------------------------------------------------------------------------
I. PALABRAS
--------------------------------------------------------------------------------
	Atributo        valor con nombre en una instancia (parte 02)
	Ciego / Blind   el que ve a oscuras y caza (papel "blind")
	Superviviente   papel "survivor"
	Elegible        puede entrar en la siguiente ronda (parte 04)
	Fase            cada etapa de la ronda (RoundStatus)
	ctx             la caja de herramientas que RoundModule da a un modo (parte 05)
	Result          lo que devuelve un modo al acabar: ganadores y título
	Regla (Rule)    qué hace un golpe en ese modo: damage / push / none
	Handler         la función que ejecuta algo (una habilidad, un producto)
	Loadout         lo que llevas equipado
	Perfil          tus datos guardados (DataService)
	Snapshot        foto del estado del movimiento en cada frame (MovementController)
	                o copia del personaje para la cinemática (CutsceneService)
	Stamp           marca de tiempo de "acaba de pasar X"
	Gracia          ventana en la que el anti-trampas no cuenta tu movimiento
	Throttle        límite de llamadas por segundo a un remoto
	Rebobinar       mirar dónde estaba alguien hace unos milisegundos (lag)
	Hitbox          la zona que cuenta como "te han dado"
	Ragdoll         muñeco de trapo (al morir)
	Highlight       contorno que dibuja Roblox (lo único visible en la oscuridad)
	PlaybackRegion  el trozo de un audio largo que suena
	CAS             ContextActionService (teclas, mando y botones táctiles)
	Toast           aviso pequeño en el HUD
	Plantilla       elemento de una carpeta Templates que el script clona
	Placeholder     algo provisional ("IconQuestion" = icono pendiente)
	Simulado        compra fingida en Studio (Id = 0)
	VIP x2          el voto de un VIP cuenta doble
	Replicar        que algo del servidor llegue a los clientes
	Dueño de red    quién simula la física de algo (tu personaje: tu cliente)
	Studio manda    Studio es la fuente de verdad; src/ es una copia
]==]

return nil
