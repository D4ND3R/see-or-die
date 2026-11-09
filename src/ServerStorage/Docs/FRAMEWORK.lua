--[=[
================================================================================
	SEE OR DIE — FRAMEWORK
	Ruta: ServerStorage > Docs > FRAMEWORK   (ModuleScript que no hace nada: solo documentación)
	Léelo junto a ServerStorage > Docs > README (qué es el juego) y AGENTS (reglas).
	¿EMPIEZAS? Lee antes ServerStorage > Docs > GUIA: la explicación paso a paso de todo el
	juego (cómo funciona cada sistema, recetas con código, pruebas y glosario). Empieza
	por GUIA > 00_EMPIEZA_AQUI. Este FRAMEWORK es el resumen técnico para consultar.
	Escrito el 2026-11-04 y actualizado el 2026-11-07 leyendo el código de Studio.
	REFERENCIA COMPLETA (cada script y CADA función: qué hace, cómo, a qué llama, qué
	remotos y atributos toca): ServerStorage > Docs > Reference (ver sección 10).
================================================================================

ÍNDICE
	1. Arquitectura en una página
	2. Arranque (servidor y cliente)
	3. Flujo de una ronda
	4. Comunicación: remotos
	5. Atributos importantes
	6. Ficha de cada script
	   6.1 Servidor: Main y servicios
	   6.2 Servidor: modos de juego (GameModes)
	   6.3 Servidor: consola de admin (AdminCommands, AdminTypes)
	   6.4 Ajustes (ReplicatedStorage > Settings)
	   6.5 Módulos compartidos (ReplicatedStorage > Shared > Modules)
	   6.6 Controladores del cliente (ReplicatedStorage > Shared > Controllers)
	   6.7 Sistema de movimiento (StarterPlayerScripts > CustomMovementController)
	   6.8 LocalScripts del cliente (StarterPlayerScripts > Client)
	   6.9 Otros (ReplicatedFirst, StarterCharacterScripts)
	7. Recetas: cómo añadir cosas
	8. Fuera de Studio (carpeta del proyecto)
	9. Código de terceros, restos y comentarios desactualizados
	10. Referencia completa generada (Docs > Reference)


================================================================================
1. ARQUITECTURA EN UNA PÁGINA
================================================================================
	· SERVIDOR AUTORITATIVO. Todo lo que importa (daño, monedas, compras, cooldowns,
	  roles, quién gana, logros) lo decide el servidor (ServerScriptService > Server >
	  Modules). El cliente pide por remotos y el servidor valida (AntiCheatService limita
	  y puntúa el spam).
	· EL CLIENTE MUEVE SU PERSONAJE. La física del personaje es del cliente (dueño de red).
	  Por eso los impulsos (dash, slide, supersalto...) se aplican en local y el servidor
	  solo los valida y abre "ventanas de gracia" para el anti-trampas (DashStamp,
	  TeleportedAt, MovementGraceUntil).
	· AJUSTES SEPARADOS DEL CÓDIGO. Todos los números editables están en
	  ReplicatedStorage > Settings (*Config). Los scripts los leen; no metas números
	  mágicos en la lógica.
	· UI EN STUDIO. Toda la interfaz son instancias editables en StarterGui, en Scale
	  (100 %). Los scripts solo rellenan textos, imágenes y visibilidad. Algunas UIs se
	  generaron con constructores de la carpeta tools/ui (ver 8).
	· ESTADO POR ATRIBUTOS. El servidor publica el estado como atributos de Workspace, del
	  Player y del Character (Status, Role, Blind, RoundStatus...). Los clientes los leen y
	  reaccionan con GetAttributeChangedSignal (ver 5).
	· ANIMACIÓN CON EL ANIMATOR DE ROBLOX. No hay script Animate predeterminado:
	  AnimatorModule (CustomMovementController) reproduce AnimationTracks del jugador local
	  (se replican solos) e instancias Animation de Shared > Animations, publicadas en el
	  grupo. Formato de los valores: AnimationSpec.
	· HITBOX JUSTA. Cada cliente manda su posición en cada frame (HitboxClient →
	  LagCompensation) y el servidor rebobina al objetivo hasta lo que veía el atacante.

	Mapa de carpetas en Studio
	  ServerScriptService > Server
	    Main                          arranque del servidor
	    Modules                       servicios (uno por sistema) + GameModes + WeaponModule
	    AdminCommands / AdminTypes    comandos y tipos propios de la consola Cmdr
	  ServerScriptService > Cmdr      librería Cmdr (terceros, no tocar)
	  ServerStorage                   Maps, Weapons (Tools), Tutorial (zona), Docs, copias
	  ReplicatedStorage
	    Settings                      *Config (ajustes)
	    Shared > Modules              módulos compartidos (AssetIds, BlindVision...)
	    Shared > Controllers          módulos solo de cliente (sonido, paneles, VFX...)
	    Shared > Remotes              RemoteEvents / RemoteFunctions
	    Shared > Animations           instancias Animation (andar, dash, ataques, emotes, Hit,
	                                  Slide; Default = R6 clásicas de Roblox). Fuentes
	                                  KeyframeSequence en ServerStorage > AnimationSources
	    Assets                        plantillas (Coin, Crown, VFX, UI > NameTag, MeleeGui...)
	    EchoFXPack                    pack de efectos ECHO (terceros)
	  StarterPlayer
	    StarterPlayerScripts > CustomMovementController (+ Modules)   movimiento/cámara/animación
	    StarterPlayerScripts > Client                                 un LocalScript por sistema
	    StarterCharacterScripts > Animate                             vacío a propósito
	  StarterGui                      todas las pantallas (HudGui, RoundGui, ShopGui...)
	  ReplicatedFirst > LoadingScreen pantalla de carga inicial


================================================================================
2. ARRANQUE
================================================================================
	SERVIDOR (ServerScriptService > Server > Main), en este orden:
	  GameConfig:Start(RoundConfig)   tiempos de la ronda
	  AntiCheatService.Start()        el primero: vigila los remotos desde el principio
	  TeamService.Start()             grupos de colisión por equipo
	  RagdollService.Start()          después de TeamService
	  DataService.Start()             perfiles (DataStore) y ProcessReceipt
	  LoadoutService.Start()          equipar habilidades/arma/skin/emotes/ajustes
	  ShopService.Start()             tienda
	  LiveOpsService.Start()          anuncios y códigos en directo (MessagingService)
	  RewardService.Start()           diarias, grupo, códigos, invitaciones, tutorial
	  TutorialService.Start()
	  WeaponService.Start()
	  EmoteService.Start()
	  AbilityService.Start()
	  NoiseMeterService.Start()       sound-o-meter
	  BadgeAwardService.Start()       logros
	  CatchService.Start()            atrapar (Tag/King)
	  GlobalStatsService.Start()      tablas globales
	  RoundSystem:Start()             bucle de rondas (arranca CorrectionService y SafetyService)
	  AdminService.Start({...})       consola Cmdr, al final porque usa los demás
	  GlobalAbuseService.Start()      GLOBAL ADMIN ABUSE (se une si hay uno en marcha)
	  GlobalEventsService.Start()     multiplicador global de monedas y regalos globales
	  MeleeService y LagCompensation arrancan solos al requerirse (desde WeaponService /
	  MeleeService / WeaponModule / CatchService).

	CLIENTE
	  ReplicatedFirst > LoadingScreen       precarga y marca PlayerGui.AssetsLoaded
	  StarterPlayerScripts > CustomMovementController   movimiento, cámara y animación
	  StarterPlayerScripts > Client > *     cada sistema arranca solo (no hay un Main de
	                                        cliente); los que muestran UI esperan a
	                                        AssetsLoaded / al menú principal.
	  MainMenuClient enseña el menú principal; al pulsar JUGAR manda RoundRemote "Play" y
	  el servidor empieza a contar contigo para las rondas.


================================================================================
3. FLUJO DE UNA RONDA (RoundModule)
================================================================================
	waiting → intermission → mapvote → modevote → loading → ingame → gameover → (lobby)
	  waiting       no hay jugadores suficientes (MinPlayers)
	  intermission  descanso en el lobby (RoundConfig.INTERMISSION_TIME)
	  mapvote       plataformas A/B/C de Workspace > MapChoose (VotationManager). VIP x2.
	                Los carteles (MapName > SurfaceGui) SOLO se encienden durante la
	                votación; en el resto de fases están apagados. Si un admin usó
	                choosemap, ese mapa manda sobre la votación (RoundSystem:SetNextMap)
	  modevote      cartas en pantalla (ModeVoteService + ModeVoteClient). VIP x2
	  loading       MapManager clona el mapa de ServerStorage > Maps; todos teletransportados
	                y congelados (Frozen) hasta que su cliente avisa "MatchReady"
	                (MatchLoadingClient) o pasa MATCH_LOADING_TIMEOUT
	  ingame        GameModes.<Id>.Setup reparte roles/equipos/armas; DamageService.SetRule
	                pone la regla del modo; CoinService reparte monedas; CheckWinner se
	                comprueba varias veces por segundo; OnTimeUp al acabar el tiempo
	  gameover      RoundStats.Finish (premios, victorias) → BadgeAwardService.OnRoundEnd →
	                CutsceneService.Show (podio) → CutsceneClient (cinemática + tabla)
	Estado público: atributos de Workspace RoundStatus, RoundTime, RoundMode, RoundWinner,
	PhaseDuration, PhaseEndsAt, MinPlayers, EligiblePlayers + RoundGuiRemote.
	Al empezar (ingame) cada jugador ve su equipo en grande en el centro (RoundGuiScript >
	showTeam: RoundGui > TeamTitle + Prefix "YOU ARE ..."), cuando se quitan la pantalla
	de carga y la cortina GO!.
	Muerte en partida: RoundRemote "Death" → DeathClient (cámara sobre el mapa, motivo,
	REVIVE con Robux una vez por ronda; la cuenta atrás se para con la compra abierta).
	Los muertos vuelven al lobby como "spectator" (pueden abrir tienda y paneles).
	Caída al vacío: SafetyService (rescate en Tag/King/Infection).


================================================================================
4. COMUNICACIÓN: REMOTOS (ReplicatedStorage > Shared > Remotes)
================================================================================
	Nombre              Tipo                    Servidor            Cliente(s)
	RoundRemote         RemoteEvent             RoundModule, ModeVoteService, CorrectionService
	                                            → MainMenuClient, CutsceneClient, DeathClient,
	                                              MatchLoadingClient, TransitionClient,
	                                              ModeVoteClient, SafetyClient, MenuClient,
	                                              HudClient, CorrectionController
	                    c→s: Play, LeaveMatch, MatchReady, Stuck, Revive, Vote
	                    s→c: Death, Revived, ReviveFailed, Cutscene, Summary, MatchLoading,
	                         Transition, ModeVote, ModeVoteEnd, Cancel
	RoundGuiRemote      RemoteEvent             RoundModule → RoundGuiScript (estado, segundos, info)
	ChangeStateRemote   RemoteFunction          PlayerManager ← MenuClient (lobby ↔ noplay)
	DataRemote          RemoteEvent             DataService/RewardService/TutorialService →
	                                            DataController ("Profile", "Toast", "CoinGain",
	                                            "SpinResult", "Tutorial"...)
	LoadoutRemote       RemoteFunction          LoadoutService ← Inventory/Armory/Emotes/Settings
	ShopRemote          RemoteFunction          ShopService ← ShopClient
	RewardsRemote       RemoteFunction          RewardService ← DailyRewards/Codes/SocialRewards
	TutorialRemote      RemoteFunction          TutorialService ← TutorialClient
	StatsRemote         RemoteFunction          GlobalStatsService ← LeaderboardClient
	AbilityRemote       RemoteEvent             AbilityService (+ TutorialService escucha) ←
	                                            AbilitiesClient: Use, Cancel, Dash, Slide, Whistle
	NoiseRemote         RemoteEvent             NoiseService → NoiseClient (ruidos e indicadores)
	EffectRemote        RemoteEvent             EffectService → EffectsClient (VFX + sonido)
	WeaponRemote        RemoteEvent             WeaponService/WeaponModule ↔ WeaponClient
	                                            (Fire / Shot)
	MeleeRemote         RemoteEvent             MeleeService ↔ MeleeClient (Swing, Action, Hit,
	                                            startray, bar...)
	EmoteRemote         RemoteEvent             EmoteService ← EmotesClient (Play, Stop)
	IntegrityRemote     RemoteEvent             ClientIntegrityService ↔ IntegrityClient (latidos)
	AnnounceRemote      RemoteEvent             LiveOpsService → AnnouncementClient
	HitboxRemote        UnreliableRemoteEvent   LagCompensation ← HitboxClient (posición cada frame)
	CatchRemote         RemoteEvent             CatchService ← CatchClient ("Catch")
	ReplicatedStorage > RPG_GlobalFX (RemoteEvent, en la raíz): RPG y autodestrucción →
	                    ExplosionFxClient (cohete y explosión dibujados en cada cliente)


================================================================================
5. ATRIBUTOS IMPORTANTES
================================================================================
	Workspace (RoundModule, SafetyService, King)
	  RoundStatus · RoundTime · RoundMode · RoundWinner · PhaseDuration · PhaseEndsAt ·
	  MinPlayers · EligiblePlayers · VoidHeight · KingUserId
	  AdminAbuse · AdminAbuseEndsAt · AdminAbuseTitle (AdminFun → banner AdminAbuseClient)
	  GlobalCoinMultiplier · GlobalCoinMultiplierEndsAt (GlobalEventsService → HudClient)
	Player
	  Status ("game" | "lobby" | "spectator" | "noplay") · Role ("blind" | "survivor" | "na")
	  · Alive · Playing · Blind (PlayerManager) · Team (TeamService) · InMenu (RoundModule)
	  · InTutorial (TutorialService) · Wins · VIP · Setting_<Key> (DataService)
	  · AdminLevel (AdminService) · WhistleDeadline (AbilityService) · NoiseLevel
	  (NoiseMeterService) · InputMode (InputController, local)
	Character
	  StunnedUntil · ParryUntil · ParryFailUntil · HitStamp (DamageService) · DashStamp /
	  DashDir · SlideStamp · MovementLocked · ChannelEnds · MovementGraceUntil ·
	  TeleportedAt (AbilityService/PlayerManager) · Frozen (PlayerManager; MainMenuClient
	  en local) · RoleSpeedMultiplier · RescuedAt (RoundModule) · AttackStamp / AttackClip /
	  AttackSpeed / AttackWeapon (WeaponModule) · EmoteClip / EmoteSpeed / EmoteStamp
	  (EmoteService) · CatchStamp (CatchService) · Ragdoll (RagdollService) · ShieldUntil,
	  Ghost, Stealth (habilidades) · Juggernaut · MovementSpeedMultiplier (speed /
	  adminabuse) · AdminFly / AdminFlySpeed (AdminFun → AdminFlyClient)
	Piezas del personaje: AdminTransparency (comando invisible) · Mesh: AdminScale (bighead)
	Tools (WeaponService): WeaponName · MeleeWeapon · Item* (nombre, icono, rareza, skin)
	  · CooldownEnds / CooldownTime (WeaponClient) · Skin / SkinRainbow (SkinApplier)
	Etiquetas (CollectionService): MapCoin (monedas del mapa) · AnimatedNPC (muñecos que
	  anima AnimatorModule) · SecretDuck (patito del logro)
	  (Los nombres sobre las cabezas son los normales de Roblox: NameTagClient se quitó.)


================================================================================
6. FICHA DE CADA SCRIPT
================================================================================
	Formato:  Nombre (tipo, líneas aprox.)  qué hace · API pública · depende de

--------------------------------------------------------------------------------
6.1 SERVIDOR: Main y servicios (ServerScriptService > Server > Modules)
--------------------------------------------------------------------------------
	Main (Script, 55)
	  Arranca todos los servicios en orden (ver 2) y pasa a AdminService los que usan los
	  comandos.

	RoundModule (1276)  ── el corazón del juego
	  Bucle de rondas (ver 3). Carga personajes a mano (CharacterAutoLoads = false):
	  al entrar, al morir en el lobby, al quedar eliminado y cuando un modo devuelve a
	  alguien al mapa. Construye el contexto (ctx) de los modos: SetRole, GiveWeapon,
	  StripWeapons, Teleport, SpawnFor ("Blind" | "Survivor" | "Spread"), Respawn,
	  Eliminate, Alive, IsAlive, Announce, Data (tabla libre del modo), Random.
	  Pantalla de muerte (sendDeath), revivir (revive/requestRevive, producto Revive),
	  "Back to lobby" (leaveMatch), rescate del vacío (onVoid → Mode.Rescue) y limbo.
	  En Studio: muñeco de pruebas (spawnStudioDummy) y STUDIO_SOLO_TEST / FORCE_MODE.
	  API: RoundSystem:GetStatus() · SkipPhase() · SetNextMode(id) · SetNextMap(nombre)
	  · GetMapNames() · GetTime() · Start()

	GameConfig (44)      tabla de ajustes de la ronda (RoundConfig) con OverrideConfig/Start/GetConfig
	GameState (22)       solo tipos: GameState, Role, PlayerStatus, PlayerState
	PlayerManager (171)  estado de cada jugador (playing, role, weapon, alive, status) y
	  sus atributos (Status, Role, Alive, Playing, Blind, Frozen). SetBlindVision (quita la
	  oscuridad en el fin de ronda), MoveCharacter/Teleport (con TeleportedAt y precarga de
	  streaming), SetFrozen. ChangeStateRemote: lobby ↔ noplay.
	MapManager (112)     elige un mapa de ServerStorage > Maps (sin repetir el anterior),
	  lo clona al Workspace y lo descarga. GetMap · GetCurrentMap · UnloadCurrentMap
	VotationManager (220) votación del mapa pisando Workspace > MapChoose > A/B/C > Vote
	  (SurfaceGui con el nombre). VIP vota doble. Start(maps) enciende los carteles,
	  Stop los apaga (setScreens). GetVotes · GetWinner · ClearVote(player)
	ModeVoteService (161) votación del modo: VoteOptions modos al azar que admiten el
	  número de jugadores (en Studio con 1 jugador, todos). VIP x2. Empate: al azar.
	  Start · Stop · Available · ClearVote · IsActive · Init
	CutsceneService (189) copia el personaje de cada participante al empezar (Snapshot) y
	  coloca a los ganadores en Workspace > WinnerStage > Pads celebrando (Show; animaciones
	  AnimationsConfig.Victory). Clear · ClearSnapshots
	RoundStats (218)     lo que hizo cada jugador en la ronda (rol, tiempo vivo, kills,
	  monedas, tiempo de rey) y los premios al terminar (ShopConfig.Economy.Rewards ×
	  multiplicador): Finish(winners, draw) → resúmenes que pinta CutsceneClient.
	  Begin · Track · StartClock · MarkQuit · AddKill · GetKills · AddCoins · MarkDeath ·
	  MarkRevived · SetKing · IsTracked · Clear
	CorrectionService (191) cancela operaciones cuando el jugador deja de cumplir su
	  requisito (votos al ponerse "Not playing", etc.). Begin/End · AddRule · Exclude /
	  IsExcluded / ClearExclusions (p. ej. quien abandona no ve la cinemática). Avisa al
	  cliente con RoundRemote "Cancel" (CorrectionController).
	SafetyService (281)  nadie se queda en el limbo: muerte por vacío (o rescate con
	  OnVoid), personaje sin raíz, jugador sin personaje (OnLimbo) y aviso del cliente
	  (ReportStuck). Publica Workspace.VoidHeight. SetMap · IsAlive · ReportStuck · Start

	DamageService (374)  ── todo el daño pasa por aquí
	  Apply(attacker, model, amount, info) → "damage" | "push" | "blocked" | "parried" |
	  "countered" | "none". Orden: regla del modo (SetRule; por defecto daño entre bandos
	  distintos en partida) → defensa cuerpo a cuerpo (MeleeService.Defense) → escudo
	  (ShieldUntil) → parry → daño + empujón (Knockback, marca HitStamp para la animación
	  de golpe) + efecto + registro del atacante (GetKiller/GetLastHit).
	  También: Explode (radio con caída 100→40 % y línea de visión), CharactersInRadius,
	  Stun/IsStunned (StunnedUntil), SetTimed, Knockback.
	  Eventos: Hit (attacker, targetPlayer?, info, result) · Killed (killer?, victim, source)
	LagCompensation (351) hitbox con lag (ver 1): historial de posiciones (del cliente por
	  HitboxRemote si son fiables, si no del servidor), RewindTime(atacante, objetivo),
	  RootAt, PartPositionAt, Raycast contra cajas rebobinadas, IsSliding / DodgedBySlide
	  (el slide esquiva lo alto). Lo usan MeleeService, WeaponModule y CatchService.
	MeleeService (1065)  combate cuerpo a cuerpo de todas las armas melee (sistema de
	  puños de Rufus14 adaptado): poses por soldaduras (MeleePoses) que todos ven igual,
	  golpes, bloqueo (X), contraataque (V), patadas (Z / Y), hitbox por rayos en el cliente
	  que el servidor valida (ventana, distancia rebobinada, slide, 1 impacto por objetivo).
	  Equip · Unequip · Defense · Start
	WeaponService (142)  da y quita armas (Tools de ServerStorage > Weapons) con su skin y
	  atributos Item*; enruta: Melee → MeleeService, Hitscan/Projectile → WeaponModule,
	  Tool → sus propios scripts (RPG). Give · StripAll · Start
	WeaponModule (328)   un arma a distancia equipada: escopeta (perdigones con lag
	  compensation) y proyectil (cohete). Marca AttackStamp/Clip para que los demás animen
	  el disparo. new · Fire · OnEquipped (guantes de los puños) · OnUnequipped · Destroy
	AbilityService (826) habilidades (AbilityRemote "Use"/"Cancel"), dash, slide y silbido.
	  Valida que la habilidad esté activa (LoadoutService), cooldown, que no estés aturdido.
	  Efectos: minas, cargas (autodestrucción), escudo, fantasma, gancho... Silbido
	  obligatorio: WhistleDeadline cada GameplayConfig.Whistle.ForcedInterval (30 s).
	  ResetRound · Start
	CatchService (159)   atrapar en Tag/King con un clic: rol que atrapa
	  (ModesConfig.Catch.By), cooldown, alcance rebobinado → DamageService.Apply con 0 de
	  daño (la regla del modo hace el resto). CatcherRole · CanCatch · Start
	NoiseService (81)    emite ruidos (GameplayConfig.Noises) a todos: Emit(tipo, pos,
	  autor, {IncludeSource}) · EmitTo(jugadores, ...) con extra {Range, Intensity, Reveal}
	  · OnEmit(fn) (lo usa NoiseMeterService)
	NoiseMeterService (263) sound-o-meter: nivel 0-100 por superviviente (atributo
	  NoiseLevel). Movimiento, giros, emotes, saltos, aterrizajes, arma, monedas, golpes y
	  todas las acciones suman. Manda marcas "Rustle" a los ciegos cercanos según el nivel.
	  Add(player, acción|cantidad) · Get · GetPeak · ResetPeaks · Start
	EffectService (42)   pide a los clientes un efecto de EffectsConfig: Play(nombre, objetivo, except?)
	EmoteService (124)   publica en el personaje el emote que baila cada uno (EmoteClip...)
	  y lo corta al morir, recibir daño, sacar arma, congelarse o ragdoll.
	CoinService (203)    monedas del mapa (ReplicatedStorage > Assets > Coin, etiqueta
	  MapCoin): SpawnForRound · Clear · evento Collected (player, cantidad)
	TeamService (148)    atributo Team y grupos de colisión Team_<id>. SetTeam · GetTeam · SameSide
	RagdollService (218) ragdoll al morir con BallSocketConstraints, colisionadores y
	  empujón desde el asesino. Ragdoll · Watch · Start
	DataService (773)    ── único que toca el DataStore de perfiles ("PlayerData_v1")
	  Perfil: Coins, Wins, Stats (Kills, Deaths, Rounds, CoinsEarned), Owned, Loadout,
	  Weapon, Skin, EmoteSlots, Settings, Boost, Receipts, DailyBought, Rewards.
	  ProcessReceipt (guarda antes de confirmar). Pases: HasPass / GrantPass /
	  RevokePass / ApplyPassPerks. Todo pase dado por comando o comprado se guarda en
	  el perfil (GrantedPasses) y se graba al momento: no se pierde al volver a entrar.
	  SetGlobalCoinMultiplier (GlobalEventsService) entra en GetCoinMultiplier. Get · IsLoaded · Owns · Grant · AddCoins · SpendCoins · AddStat ·
	  AddWin · GetCoinMultiplier · AddBoost · SetReceiptHandler · Notify · Publish ·
	  MarkDirty · evento Changed (player, profile)
	LoadoutService (191) equipar (solo lo que tienes, habilidades y arma solo en el lobby):
	  LoadoutRemote SetAbilities / EquipWeapon / EquipSkin / SetEmoteSlot / Setting.
	  GetActiveAbilities · GetWeapon · GetSkin
	ShopService (554)    tienda: diaria (misma semilla en todos los servidores), giros
	  (rareza por probabilidades), pases y productos. ShopRemote GetShop / BuyDaily / Spin
	  / BuyPass / BuyProduct. RegisterProductHandler · PromptProduct · GrantSpin ·
	  GrantItem · GetDaily
	RewardService (496)  diarias (racha de 30 días, salvar/saltar con Robux), grupo,
	  códigos (RewardsConfig + LiveOps), invitaciones (DataStore "InviteCredits_v1") y
	  premio del tutorial. Grant · DailyState · CompleteTutorial · DeclineTutorial
	LiveOpsService (303) anuncios globales y códigos en directo para todos los servidores
	  (MessagingService + DataStore "LiveOps_v1"). Announce · AddCode · RemoveCode ·
	  GetCode · ListCodes · ClaimUse
	GlobalStatsService (175) tablas globales (OrderedDataStore por estadística de
	  LeaderboardsConfig). GetBoards · Start (StatsRemote "Leaderboards")
	TutorialService (660) tutorial en ServerStorage > Tutorial (se pone en Workspace
	  mientras alguien lo hace): pasos de TutorialConfig (anillos, dash, slide, golpe al
	  muñeco, monedas), muñecos grises animados (AnimatedNPC) con IA del Ciego (patrulla,
	  escucha, persigue con pathfinding) y del muñeco de práctica. IsActive · Begin · Start
	BadgeAwardService (349) logros de BadgesConfig (los de Id = 0 se saltan). Award ·
	  OnRoundEnd (desde RoundModule) · OnNoiseAction (desde NoiseMeterService) · Start
	AntiCheatService (555) ver AntiCheatConfig: velocidad, teletransporte, vuelo, súper
	  salto, atravesar paredes y spam de remotos → puntos que caducan; corrige y luego
	  expulsa. Flag · GetScore · ResetScore · SetExempt · IsExempt · GetLog · Ban · Unban
	  · Throttle · evento Flagged
	ClientIntegrityService (136) latidos de IntegrityClient (gravedad local, scripts
	  borrados o inyectados) → puntos en AntiCheatService.
	AdminService (146)   Cmdr: niveles 1-3 (AdminConfig), comprobados en el servidor
	  (BeforeRun), atributo AdminLevel, avisos del anti-trampas a los admins.
	  GetLevel · Start(services)
	AdminFun (240)       ayudas de los comandos: Grace (gracia del anti-trampas), Move
	  (teletransporte limpio), SetFly (exime del anti-trampas mientras vuela), Jail /
	  Unjail, StartAbuse / StopAbuse / IsAbuseActive / AbuseToken (Admin Abuse local:
	  gravedad, velocidad, boost de monedas, disco, banner).
	GlobalAbuseService (390) GLOBAL ADMIN ABUSE en todos los servidores (MessagingService
	  "GlobalAdminAbuse" + DataStore "GlobalAbuse_v1" para servidores nuevos): monedas
	  cada minuto, giro gratis, caos aleatorio, fuegos artificiales. Launch · StopAll · Start
	GlobalEventsService (210) para todos los servidores: multiplicador global de monedas
	  (guardado en "GlobalEvents_v1") y regalos a los conectados (monedas, giro, objeto).
	  SetCoinMultiplier · GetCoinMultiplier · Gift · Start
	ModuleScript (4)     vacío, sin uso (resto antiguo; se puede borrar)

--------------------------------------------------------------------------------
6.2 SERVIDOR: modos de juego (Modules > GameModes > <Id>)
--------------------------------------------------------------------------------
	GameModes (padre, 128)  contrato de un modo: Setup, Rule?, OnHit?, OnKilled?,
	  CheckWinner, OnTimeUp, Cleanup?, Rescue? · Result = { Winners, Title, Subtitle?,
	  Color?, Draw? } · utilidades Get, Shuffle, SetupBlindVsSurvivors
	Classic (64)        un ciego con arma contra supervivientes sin arma
	Infection (80)      quien cae ante un ciego vuelve como ciego (1, o 2 con 8+ jugadores)
	Juggernaut (76)     ciego con mucha vida y habilidades fuertes; supervivientes con arma
	PureBlindness (70)  todos ciegos, todos contra todos; desempate por eliminaciones
	TeamBlindness (75)  rojo contra azul, todos ciegos; los compañeros se ven en verde
	King (258)          modo de ATRAPAR: el rey es ciego y huye; los aspirantes lo atrapan
	                    con un clic (CatchService) y le roban la corona (Assets > Crown,
	                    3D, soldada a la cabeza). Sin armas ni daño. Gana quien sea rey al final.
	Tag (140)           modo de ATRAPAR: el que la lleva (ciego) atrapa con un clic y se la
	                    pasa al atrapado (inmunidad corta). Sin armas. Pierde el ciego al final.

--------------------------------------------------------------------------------
6.3 SERVIDOR: consola de admin (AdminCommands, AdminTypes)
--------------------------------------------------------------------------------
	Cada comando = ModuleScript con la definición (nombre, grupo, argumentos) +
	"<nombre>Server" con lo que hace. Nivel por grupo en AdminConfig.CommandLevels.
	Abrir: F2 o /cmdr en el chat.
	  Players     fly / unfly, tp, bring, bringall, tpall, speed, god, invisible, size,
	              jail / unjail, freeze, heal, info, respawn
	  Round       choosemap (salta la votación de mapa), listmaps, nextmode (alias
	              choosegamemode), roundinfo, skipphase
	  Economy     givecoins, setcoins, giveemote, giveskin, giveweapon, giveability (alias
	              givehability), giveitem, giveeverything, givespin, removeitem, givepass,
	              revokepass, givewins, boost, weapon (dar un arma ya)
	  Fun (nivel 2) adminabuse / stopabuse, globaladminabuse / stopglobalabuse, launch,
	              explode, rocket, smite, slap, banana, spin, bighead, dance, coinrain
	  LiveOps     globalannounce, addcode (monedas, x2/x3, skin, arma, habilidad, emote,
	              usos, horas), removecode, listcodes, globalcoinmultiplier (alias gcm),
	              stopglobalmultiplier, globalcoins, globalspin, globalgive, globalstatus
	  AntiCheat   acexempt, acflag, aclog, acreset, acscore
	  Moderation  ban / banid (0 h = para siempre), unban, warn
	  Owner       setadmin, shutdown
	Los que mueven jugadores usan AdminFun.Move/Grace: el anti-trampas no los cuenta.
	Los mensajes que ven otros pasan por el filtro de texto de Roblox.
AdminTypes > GameTypes: tipos mode, weapon, pass, itemKind, skin, ability, emote, spin,
	skinOrNone, weaponOrNone, abilityOrNone, emoteOrNone, spinOrNone, coinMultiplier.

--------------------------------------------------------------------------------
6.4 AJUSTES (ReplicatedStorage > Settings)
--------------------------------------------------------------------------------
	RoundConfig          tiempos de cada fase, mínimo de jugadores, pruebas en Studio
	ModesConfig          nombre/descr./color/mínimo de cada modo, equipos (Collide) y
	                     Catch = { By } para los modos de atrapar. Get · GetTeam · SameSide
	GameplayConfig       silbido (automático cada 30 s), ruidos (Noises) e indicador,
	                     huellas, visión del ciego, NoiseMeter (sound-o-meter) y Catch
	MovementConfig       teclas (sprint, Shift Lock, dash E, slide C), velocidades, dash,
	                     slide, cámara, Shift Lock, animación procedural, aterrizaje
	AnimationsConfig     TODAS las animaciones (locomoción, dash, armas, Victory, Hit,
	                     Slide, Catch) en formato AnimationSpec
	AbilitiesConfig      habilidades de superviviente/ciego/juggernaut, slots y teclas
	                     (Q, R, T). HandlerOf · GetRoleSlot · MaxFor · GetActive ·
	                     CanChangeLoadout
	WeaponsConfig        armas (Melee, Hitscan, Projectile, Tool), rareza, icono
	MeleeConfig          daño, alcance, golpes, bloqueo, contraataque y patadas por arma. Get
	SkinsConfig          skins de armas (Recolor, Rainbow, Sausage, efectos)
	EmotesConfig         emotes (clip, rareza, pack). SlotsFor
	RarityConfig         rarezas y estilo de tarjetas. Get · StyleCard · Sort
	ShopConfig           economía, precios, giros, pases y productos (con sus IDs reales),
	                     tienda diaria. DailyProductFor · DayNumber
	RewardsConfig        diarias, grupo, invitaciones, códigos, tutorial. Describe · IconOf
	BadgesConfig         logros: Id, Name, Description; Goals (umbrales); dueño
	TutorialConfig       pasos, textos por dispositivo y Hints (tecla de cada paso)
	PlayerSettingsConfig ajustes del panel AJUSTES (Slider/Toggle). Get · Sanitize · Defaults
	AudioConfig          música por situación, volúmenes, grupos, sonidos de reserva, pasos
	EffectsConfig        efectos que manda el servidor (VFX + sonido)
	AntiCheatConfig      umbrales y puntos del anti-trampas e Integrity
	AdminConfig          quién es admin y qué nivel necesita cada grupo de comandos
	LeaderboardsConfig   tablas globales (Wins, Kills, CoinsEarned, Rounds)
	CreditsConfig        panel CRÉDITOS
	TipsConfig           consejos de las pantallas de carga. Random

--------------------------------------------------------------------------------
6.5 MÓDULOS COMPARTIDOS (ReplicatedStorage > Shared > Modules)
--------------------------------------------------------------------------------
	AssetIds (322)       ids de imágenes (Images) y texturas de partículas (VfxTextures);
	                     Originals y Placeholders para volver atrás / saber qué falta
	AnimationSpec        formato de los valores de animación: Resolve · Key · IsRoblox ·
	                     Roblox · Clip · Find (→ instancia Animation)
	BlindVision (676)    lo que ve el ciego (solo cliente): oscuridad, ecos, contornos por
	                     Highlight (máx. 31), huellas, compañeros en verde, fantasma.
	                     Enable · Disable · Pulse · RevealAll · OnNoise · IsEnabled
	SkinApplier (233)    aplica una skin a una Tool o piezas. Apply · ApplyToParts
	MeleePoses (420)     poses (fotogramas de C0 por soldadura) del combate melee
	SoundLibrary (345)   dónde está cada sonido (generado por tools/assets; no editar a mano)
	UiEffectData (983)   presets de partículas de UI (generado; no editar a mano)
	ClickAnimationModule (829) animaciones de clic para botones (boing, pop, shake...):
	                     NO lo usa ningún script ahora (UiVfxController lo sustituye)

--------------------------------------------------------------------------------
6.6 CONTROLADORES DEL CLIENTE (ReplicatedStorage > Shared > Controllers)
--------------------------------------------------------------------------------
	DataController       copia local del perfil (DataRemote). Get · Changed · On(kind) ·
	                     Owns · HasPass · Notify
	InputController      dispositivo actual ("Keyboard" | "Touch" | "Gamepad"), atributo
	                     InputMode. GetMode · Changed · KeyLabel · KeyImage · ApplyBadge
	                     (insignias de tecla: letra con teclado, icono del botón del mando
	                     en el hijo PadIcon, nada en táctil)
	PanelController      paneles del menú (uno abierto a la vez, Back, OpensPanel, mando).
	                     Register · Open · Close · Toggle · CloseAll · Back · IsOpen ·
	                     AnyOpen · LobbyOnly · SetTabSelected · SetHubAvailable.
	                     "En el lobby" = lobby, noplay o spectator (muertos esperando).
	SfxController        efectos de sonido 2D/3D (SoundLibrary / Fallbacks) y grupos.
	                     Play · PlayAt · SetGroupEnabled · SetGroupVolume · IsAvailable
	MusicController      música por situación (Lobby/Survivor/Blind/Final) con fundidos y
	                     ambiente. Start · SetEnabled · GetCurrentTitle · PlaySting
	VfxController        partículas de ReplicatedStorage > Assets > VFX > Gameplay.
	                     Play(id, at, {Follow, Scale, Direction}) · Has · SetEnabled
	UiVfxController      efectos de UI: partículas, Ring, Pop, Shake, Pulse, Stagger,
	                     OpenPanel/ClosePanel, BindButton/AutoBind (todo botón suena y rebota)
	UiAnimator           animaciones por atributos (Anim, Entrance...) — ver UiAnimClient
	GuiVisibilityController oculta el HUD mientras algo ocupa la pantalla. Hide · Show
	TransitionController cortina de transición. Cover · Reveal · Flash · IsCovered
	CorrectionController mitad cliente de CorrectionService. Guard · OnCancel
	EmotePreviewController icono de emote = tu personaje bailando en un ViewportFrame
	ExplosionFx          cohete y explosiones dibujados en el cliente. Explode · Rocket · StopRocket

--------------------------------------------------------------------------------
6.7 SISTEMA DE MOVIMIENTO (StarterPlayerScripts > CustomMovementController)
--------------------------------------------------------------------------------
	CustomMovementController (LocalScript) punto de entrada: inicializa los módulos, ata
	  el personaje y fija el orden de cada frame:
	    RenderStep (Camera+1): ShiftLock.Update → Camera.Update → ShiftLock.ApplyOrientation
	                           → Crosshair.Update
	    PreSimulation:         Dash.Update → Movement.Update → Animation.Step
	Modules
	  MovementController   WalkSpeed por estado (andar/correr/sprint/nadar), multiplicadores
	                       (SpeedAttributes), inmovilizado (StunnedUntil/MovementLocked/
	                       Frozen) y snapshot del estado para cámara y animación
	  CameraController     ÚNICO que escribe la cámara y el ratón: órbita, zoom, hombro,
	                       colisión, FOV, BlendFrom (vuelo desde el menú), Suspend
	  ShiftLockController  Shift Lock propio con AlignOrientation; RequestMouseRelease
	  CrosshairController  punto central del Shift Lock
	  DashController       impulsos (dash, slide, supersalto, embestida) con LinearVelocity;
	                       se cortan con HitStamp, aturdimiento o bloqueo
	  AnimatorModule       Animator de Roblox para el local (y NPC AnimatedNPC):
	                       locomoción por estado (con Fallbacks y escala de velocidad),
	                       dash, ataques (AttackStamp), emotes, Hit, slide, herramienta.
	                       Valida rutas/IDs, precarga y marca animaciones fallidas.
	                       PlayLocalDash/Slide/Attack/Emote · StopLocalEmote · SetSuppressed
	                       (el antiguo animador procedural está en ServerStorage > OldAssets)
	  R6Rig                valida el rig R6 (6 Motor6D)
	  Util                 Maid, Signal, suavizados y avisos sin inundar la consola

--------------------------------------------------------------------------------
6.8 LOCALSCRIPTS DEL CLIENTE (StarterPlayerScripts > Client)
--------------------------------------------------------------------------------
	Menús y flujo
	  MainMenuClient      menú principal (JUGAR, ajustes, créditos, cámara por el lobby)
	  MenuClient          barra de la izquierda (MENU, SHOP, Jugando/No juego, Ir al lobby
	                      x2, Ajustes, Diario, Emotes, Espectear) y panel MENÚ (Hub)
	  Client > RoundGuiScript  estado de la ronda arriba, tiempo debajo, tu equipo en grande
	                      al empezar (teamText / showTeam) y el ganador para el lobby
	  MatchLoadingClient  pantalla de carga de la partida y "MatchReady"
	  TransitionClient    cuándo sale la cortina (servidor, muerte, reaparición, final)
	  CutsceneClient      cinemática de ganadores y tabla de resultados
	  DeathClient         pantalla de muerte con repetición y REVIVE
	  SpectateClient      espectear desde el lobby
	  ModeVoteClient      cartas de votación del modo
	  TutorialClient      pregunta inicial, tarjeta de pasos, guía, avisos y final del tutorial
	Partida
	  AbilitiesClient     teclas de dash (E), habilidades (Q R T), slide (C) y HUD de ranuras;
	                      cuenta atrás del silbido debajo del tiempo
	  CatchClient         atrapar con clic al vacío / toque / RT en Tag y King
	  MeleeClient         controles y hitbox por rayos del combate cuerpo a cuerpo
	  WeaponClient        armas a distancia (apuntar, disparar, trazadoras, skin arcoíris)
	  WeaponSlotClient    botón del arma (tecla F, cruceta izquierda); oculto sin arma
	  HitboxClient        manda tu posición cada frame (HitboxRemote)
	  NoiseClient         sonidos 3D e indicadores de dirección de los ruidos
	  NoiseMeterClient    aguja del sound-o-meter (NoiseLevel)
	  FootprintClient     huellas y pasos
	  BlindVisionClient   activa BlindVision con el atributo Blind
	  EffectsClient       efectos del servidor, eliminaciones, llegadas y saltos
	  ExplosionFxClient   cohetes y explosiones (RPG_GlobalFX)
	  WorldFxClient       monedas que giran (y se desvanecen cerca de la cámara), escudos,
	                      fantasma, minas y autodestrucción
	  PlayerListClient    lista de jugadores por equipos (Tab), fondo transparente y
	                      barrita gris por jugador
	  AdminFlyClient      vuelo del comando fly (cámara + movimiento de cualquier
	                      dispositivo; Espacio/A sube, Ctrl/Q/B baja)
	  AdminAbuseClient    banner con cuenta atrás del Admin Abuse (StarterGui > AdminAbuseGui)
	  ScrollCanvasClient  altura correcta de todas las listas con scroll (CanvasSize a mano)
	  SafetyClient        avisa al servidor si en tu pantalla caíste al vacío
	HUD y paneles
	  HudClient           vida, monedas/victorias, avisos, barra de estado, música, [VIP]
	  ShopClient          tienda (diaria, rolls, pases, monedas), animación del giro,
	                      botón REROLL en el resultado y Blocker (no se pulsa lo de detrás)
	  InventoryClient     inventario de habilidades
	  ArmoryClient        armas y skins
	  EmotesClient        rueda de emotes (G) y su sección del menú
	  SettingsClient      panel AJUSTES y aplicar cada ajuste
	  DailyRewardsClient  recompensas diarias (reclamar, salvar racha, saltar día)
	  CodesClient         canjear códigos
	  SocialRewardsClient premios de grupo e invitaciones (cabinas del lobby)
	  LeaderboardClient   tablas globales
	  CreditsClient       panel de créditos
	  AnnouncementClient  banner de anuncios globales
	  PlatformControlsClient  colocación y letras de botones en móvil y mando
	  AdminClient         activa la consola Cmdr si tienes AdminLevel
	  IntegrityClient     latidos anti-trampas
	  UiAnimClient        arranca UiAnimator sobre PlayerGui

--------------------------------------------------------------------------------
6.9 OTROS
--------------------------------------------------------------------------------
	ReplicatedFirst > LoadingScreen   pantalla de carga inicial: precarga imágenes,
	                                  sonidos y animaciones y marca AssetsLoaded
	StarterCharacterScripts > Animate vacío a propósito (quita el Animate de Roblox)


================================================================================
7. RECETAS
================================================================================
	Nuevo modo de juego
	  1. ModesConfig.Modes.<Id> (nombre, descripción, color, MinPlayers; Catch si es de atrapar).
	  2. ServerScriptService > Server > Modules > GameModes > <Id> con Setup, CheckWinner,
	     OnTimeUp (+ Rule/OnHit/OnKilled/Rescue/Cleanup si hace falta).
	  3. Nombre del equipo al empezar: RoundGuiScript (teamText).
	Nuevo modo de ATRAPAR: Catch = { By = "blind" | "survivor" } en ModesConfig, no des
	  armas en Setup (ctx.StripWeapons) y usa Rule "push" + OnHit.
	Nueva habilidad: AbilitiesConfig (+ Handler en AbilityService y, si tiene efecto
	  local, en AbilitiesClient HANDLERS); ruido en GameplayConfig.Noises si suena.
	Nuevo logro: créalo en el dashboard (5 gratis al día), pon su Id en BadgesConfig y su
	  condición en BadgeAwardService.
	Nuevo ajuste del jugador: PlayerSettingsConfig + lo que hace en SettingsClient (APPLY).
	Nuevo pase o producto: créalo en el dashboard, Id en ShopConfig y, si da algo
	  especial, en DataService.ApplyPassPerks o con ShopService.RegisterProductHandler.
	Nueva animación: AnimationsConfig (clip en Shared > Animations o rbxassetid).
	Nuevo panel de menú: GUI en StarterGui + PanelController.Register en su LocalScript.
	Cambiar números del juego: siempre en Settings (*Config), nunca en la lógica.
	Nuevo comando de admin: AdminCommands > <Grupo> > <nombre> (definición) + <nombre>Server
	  (lo que hace). Si mueve jugadores usa AdminFun.Move. Nivel por grupo en AdminConfig.
	Nuevo evento global: GlobalEventsService (mensaje por MessagingService + DataStore si
	  debe durar) y un comando en LiveOps.
	Después de cambiar código: regenera la referencia (sección 10).


================================================================================
8. FUERA DE STUDIO (carpeta del proyecto)
================================================================================
	src/              espejo de los scripts de Studio (Studio manda: ver AGENTS)
	tools/ui/         constructores de UI que se ejecutan en Studio (build_tutorial_ui,
	                  build_results_v2, build_top_noise, build_shop_v5...)
	tools/world/      constructores del mundo (build_tutorial, build_world...)
	tools/assets/     generadores (SoundLibrary, UiEffectData)
	tools/docs/       build_reference.luau (generador de la referencia) y Descripciones.lua
	tools/studio_sync_server.py  servidor local para pasar archivos a Studio
	tools/studio_dump/           última copia de los scripts sacada de Studio
	assets/ui/        imágenes propias (dial y aguja del sound-o-meter, corona)
	TODO.md           pendientes (logros que faltan por crear, pruebas, etc.)


================================================================================
9. TERCEROS, RESTOS Y COMENTARIOS DESACTUALIZADOS
================================================================================
	Terceros (no tocar salvo actualizarlos enteros):
	  ServerScriptService > Cmdr          consola de admin (evaera/Cmdr)
	  ReplicatedStorage > EchoFXPack      pack de efectos ECHO (los presets se generaron
	                                      a UiEffectData / VFX)
	Restos sin uso: ServerScriptService > Server > Modules > ModuleScript (vacío),
	  Shared > Modules > ClickAnimationModule, ServerStorage > EchoBackup_*, OldAssets
	  (corona vieja), UIBackup_Hybrid, new (modelos originales de los puños y la Tool),
	  StarterGui > ScreenGui y StarterGui > Modules (vacíos), Workspace > first person use
	  (los scripts originales de primera persona del dueño: referencia, no se ejecutan ahí).
	UICorrectionController (quitado a propósito en Studio: la UI es 100 % Scale) ya no está
	  en src/: su última copia está en backups/2026-11-07_src_antes_de_sincronizar.
	Comentarios de cabecera desactualizados: corregidos el 2026-11-07 (silbido automático,
	  teclas F = arma y C = slide, Id reales de pases y productos, King sin armas, primera
	  persona sin tecla, HotbarClient → WeaponSlotClient, rutas a Settings).
	Pase VIP: desde el 2026-11-07 su texto dice "Golden name in the player list" (los
	  nombres sobre la cabeza son los de Roblox desde que se quitó NameTagClient).
	src/ (copia local): sincronizada con Studio el 2026-11-07 (321 scripts, también la
	  GUIA). Studio sigue mandando (ver AGENTS).

================================================================================
10. REFERENCIA COMPLETA GENERADA (ServerStorage > Docs > Reference)
================================================================================
	(La explicación narrativa de cada sistema está en Docs > GUIA; esto es el catálogo.)
	Cinco ModuleScripts de solo comentarios, generados leyendo el código de Studio:
	  1_Servidor    ServerScriptService > Server (servicios, modos, Main)
	  2_Comandos    AdminCommands (cada comando y su Server)
	  3_Ajustes     ReplicatedStorage > Settings
	  4_Compartido  ReplicatedStorage > Shared (Modules y Controllers)
	  5_Cliente     StarterPlayer (CustomMovementController y Client) y ReplicatedFirst
	Para CADA script: cabecera, módulos que usa, remotos, atributos que escribe y lee,
	eventos que conecta al cargar y número de funciones.
	Para CADA función: firma y tipo devuelto, si es PÚBLICA o interna, líneas, qué hace
	(su comentario, la línea de la cabecera que la describe o la descripción escrita a
	mano en Descripciones), cómo lo hace (los pasos comentados de dentro, en orden), a qué
	funciones de otros módulos llama, qué funciones internas usa, qué envía por remoto,
	qué atributos toca, qué eventos escucha y si espera (yield).

	Regenerar (después de cambiar código), en la barra de comandos de Studio:
	  require(game.ServerStorage.Docs.Reference.Generator:Clone())
	Descripciones a mano de funciones sin comentario: Docs > Reference > Descripciones
	(tabla "Modulo.funcion" = "texto"). Mejor aún: pon el comentario encima de la función
	en el código, que manda sobre todo lo demás.
]=]

return nil
