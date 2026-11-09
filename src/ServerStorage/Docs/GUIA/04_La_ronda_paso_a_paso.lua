--[==[
================================================================================
	GUÍA DE SEE OR DIE — 04 · LA RONDA PASO A PASO
	ServerScriptService > Server > Modules > RoundModule (el corazón del juego)
================================================================================

	RoundModule es un bucle infinito que corre en el servidor. Cada vuelta del bucle
	es una ronda. Al empezar, RoundSystem:Start() (desde Main) hace la preparación y
	lanza el bucle con task.spawn.

--------------------------------------------------------------------------------
1. LAS FASES (atributo RoundStatus del Workspace)
--------------------------------------------------------------------------------
	waiting       no hay jugadores elegibles suficientes (MIN_PLAYERS = 2)
	intermission  descanso en el lobby                    INTERMISSION_TIME = 60 s
	mapvote       votación del mapa en las plataformas    MAP_VOTE_TIME     = 20 s
	modevote      votación del modo con cartas            MODE_VOTE_TIME    = 12 s
	loading       en el mapa, congelados, cargando        MATCH_LOADING_TIMEOUT = 15 s
	ingame        la partida                              ROUND_TIME        = 180 s
	gameover      cinemática + tabla de resultados        WINNING_TIME      = 15 s
	                                                      (CUTSCENE_TIME = 10 s de ella)
	(todos los tiempos están en Settings > RoundConfig)

	Si en intermission o mapvote dejan de quedar jugadores suficientes, la cuenta
	atrás se cancela y se vuelve a waiting.

--------------------------------------------------------------------------------
2. CÓMO SE CUENTA EL TIEMPO Y CÓMO LO VEN LOS CLIENTES
--------------------------------------------------------------------------------
	countdown(duración, cancelar?) es la función que hace esperar cada fase:
	  · Pone en el Workspace PhaseDuration (cuánto dura) y PhaseEndsAt (hora del
	    servidor en la que acaba). Con eso el reloj de arriba (RoundGuiScript) da una
	    vuelta entera exacta sin preguntar nada más.
	  · Cada 0.2 s actualiza el tiempo y llama a publish().
	  · Si la función "cancelar" devuelve true, la fase termina antes (por ejemplo,
	    cuando el modo ya tiene ganador).
	  · RoundSystem:SkipPhase() (comando skipphase) la termina ya.

	publish() escribe en el Workspace: RoundStatus, RoundTime, RoundWinner,
	MinPlayers, EligiblePlayers, y manda RoundGuiRemote (estado, segundos, info) a
	todos. setStatus(fase, info) cambia de fase y publica al momento.

--------------------------------------------------------------------------------
3. UNA VUELTA DEL BUCLE, EN ORDEN
--------------------------------------------------------------------------------
	1) waiting: espera (cada 0.5 s) hasta que haya MIN_PLAYERS elegibles.
	   Elegible = no está en "noplay", ni en el menú principal, ni en el tutorial, y
	   tiene personaje vivo (getEligiblePlayers).

	2) intermission: countdown(60 s). Si baja de MIN_PLAYERS → vuelta a waiting.

	3) mapvote:
	   · getVoteOptions elige 3 mapas al azar de ServerStorage > Maps (hacen falta al
	     menos 3 modelos).
	   · VotationManager.Start enciende los carteles de Workspace > MapChoose > A/B/C
	     (MapName > SurfaceGui: imagen del atributo Thumbnail del mapa, nombre, votos).
	   · Se vota TOCANDO la plataforma "Vote" de cada stand (evento Touched). El voto de
	     un VIP vale 2. Puedes cambiar de plataforma.
	   · Al acabar: gana el más votado; sin votos, uno al azar. Los carteles se apagan.
	   · Si un admin usó "choosemap", ese mapa manda (RoundSystem:SetNextMap).

	4) modevote (chooseMode):
	   · Si un admin usó "nextmode" → ese modo, sin votar.
	   · En Studio, si RoundConfig.FORCE_MODE tiene un modo → ese modo, sin votar.
	   · Si no: ModeVoteService.Start saca 3 modos al azar entre los que admiten el
	     número de jugadores (ModesConfig.Modes.<Id>.MinPlayers) y manda RoundRemote
	     "ModeVote" a todos. ModeVoteClient enseña las cartas; cada clic manda
	     RoundRemote "Vote". VIP x2. Empate o sin votos: al azar entre los primeros.
	   · Al acabar: "ModeVoteEnd" con el ganador y 1.4 s para verlo.

	5) Cargar el mapa (loadMap):
	   · MapManager.LoadMap copia el modelo al Workspace y lo mueve a x = 2500 (lejos
	     del lobby: desde un sitio no se ve el otro ni se puede caer de uno al otro).
	   · Ancla TODAS las piezas (una suelta se caería al vacío) y cuenta cuántas hay
	     (atributo PartCount: así los clientes saben cuándo lo tienen entero).
	   · Comprueba que el mapa tenga RoundSpawns > Blind y RoundSpawns > Survivors
	     (dos Parts). Si no, avisa en la consola y salta la ronda.
	   · SafetyService.SetMap: calcula la altura del vacío de este mapa.
	   · Vuelve a mirar quién es elegible (alguien pudo irse durante la votación).

	6) playRound(modo, mapa, jugadores...) — la ronda en sí, dentro de un pcall: si
	   algo da error, se avisa en la consola y todos vuelven al lobby.

--------------------------------------------------------------------------------
4. playRound: LA CARGA (fase "loading")
--------------------------------------------------------------------------------
	a) Prepara: lista de participantes, RoundStats.Begin, y el CONTEXTO del modo
	   (buildContext → "ctx": la caja de herramientas del modo, parte 05).
	b) Nadie hace daño: DamageService.SetRule(siempre "none").
	c) Quita la oscuridad del ciego (PlayerManager:SetBlindVision(false)).
	d) Manda la cortina "GET READY!" + nombre del modo (RoundRemote "Transition") y
	   espera a que tape la pantalla (0.55 s).
	e) setStatus("loading"). Congela a todos (PlayerManager:SetFrozen: raíz anclada +
	   atributo "Frozen" en el personaje).
	f) mode.Setup(ctx): el modo reparte papeles, equipos y armas y lleva a cada uno a
	   su punto de salida.
	g) Manda a cada uno RoundRemote "MatchLoading" { Map, Parts, Mode }.
	   (cliente) MatchLoadingClient enseña la pantalla de carga, espera a tener
	   PartCount piezas del mapa y precarga sus texturas → RoundRemote "MatchReady".
	h) countdown(MATCH_LOADING_TIMEOUT) que termina antes cuando TODOS están listos
	   (y al menos 2.5 s, para que la pantalla no parpadee).
	i) Descongela a todos.

--------------------------------------------------------------------------------
5. playRound: LA PARTIDA (fase "ingame")
--------------------------------------------------------------------------------
	a) La regla de daño pasa a ser la del modo: DamageService.SetRule(...) usa
	   mode.Rule si existe; si no, DamageService.DefaultRule (daño solo entre
	   jugadores vivos en partida de bandos distintos).
	b) Escucha cada golpe (DamageService.Hit) para avisar al modo (mode.OnHit) y cada
	   moneda recogida (CoinService.Collected → RoundStats.AddCoins).
	c) En Studio en solitario (STUDIO_SOLO_TEST) pone un muñeco de pruebas.
	d) CutsceneService.Snapshot: guarda una copia del personaje de cada uno (para la
	   cinemática, aunque muera o se vaya).
	e) CoinService.SpawnForRound: reparte monedas por el mapa.
	f) Vuelve la oscuridad del ciego, empieza el reloj de RoundStats, setStatus
	   ("ingame"). En los clientes: cae la cortina, sale tu equipo en grande
	   (RoundGuiScript) y empieza la música de partida.
	g) countdown(ROUND_TIME) que cada 0.2 s pregunta al modo mode.CheckWinner(ctx).
	   Si devuelve un resultado, la partida acaba ya. Si se acaba el tiempo, se pide
	   mode.OnTimeUp(ctx).

--------------------------------------------------------------------------------
6. CUANDO ALGUIEN MUERE EN LA PARTIDA (onParticipantDied)
--------------------------------------------------------------------------------
	watchCharacter vigila Humanoid.Died y también que el personaje desaparezca sin
	morir (una caída al vacío puede borrarlo). Cuando pasa, en este orden:

	1. ¿Quién lo mató? DamageService.GetKiller: el último que le golpeó en los
	   últimos 10 s. Si era otro participante → RoundStats.AddKill(asesino).
	2. ¿El modo se encarga? Si el modo tiene OnKilled y devuelve true, el jugador NO
	   queda eliminado: el modo decide (Infection lo convierte en ciego y lo devuelve
	   al mapa; Tag y King lo devuelven con su papel).
	3. Si no: se guarda cómo estaba (papel, equipo, arma) por si revive, y se le
	   ELIMINA (eliminate): sin armas, RoundStats.MarkDeath, Status "spectator" (o
	   "noplay" si lo había pedido), equipo "Lobby".
	4. ¿Pantalla de muerte? Solo si RoundConfig.DEATH_CAM_ENABLED y quedan más de
	   DEATH_CAM_SKIP_LAST_DEATHS (2) vivos: los últimos en morir van directos a la
	   cinemática. Se espera 0.6 s por si su muerte acaba la ronda.
	   → RoundRemote "Death" { quién, con qué, si se cayó, si puede revivir y cuánto
	   cuesta, la caja del mapa para la cámara } → DeathClient.
	5. A los 10 s (DEATH_SCREEN_TIME) le carga un personaje nuevo en el lobby
	   (loadCharacterLater). Sin pantalla de muerte, a los 4 s.

	REVIVIR (botón REVIVE de DeathClient):
	  RoundRemote "Revive" → requestRevive: comprueba canRevive → abre la compra del
	  producto "Revive" (ShopService.PromptProduct). Mientras la ventana de compra está
	  abierta no se le devuelve al lobby.
	  Al pagar, DataService.ProcessReceipt → el manejador "Revive" → revive(): mismo
	  papel, equipo y arma, aparece en un punto de salida del mapa → "Revived".
	  Si ya no se puede (la ronda acabó), se le dan monedas en su lugar.
	  canRevive exige: una sola vez por ronda, como mucho 30 s después de morir,
	  que la ronda siga, que el modo no tenga NoRevive y que siga en el servidor.

	ABANDONAR (botón "Back to lobby", dos pulsaciones, MenuClient):
	  RoundRemote "LeaveMatch" → leaveMatch: queda eliminado, va a la lista de
	  "quitters" (NO puede ganar), no ve la cinemática (CorrectionService.Exclude) y
	  recibe un personaje nuevo en el lobby.

	CAER AL VACÍO:
	  SafetyService lo detecta y pregunta a RoundModule (onVoid). Si el modo tiene
	  Rescue (Tag, King, Infection), Rescue devuelve un punto del mapa, se le
	  teletransporta, se marca "RescuedAt" y sale el aviso "You fell! Back into the
	  game". Si no, muere como siempre.

	LIMBO (sin personaje vivo demasiado tiempo, por cualquier fallo):
	  SafetyService → onLimbo: si jugaba se le elimina y se le carga un personaje.

--------------------------------------------------------------------------------
7. EL FINAL (fase "gameover")
--------------------------------------------------------------------------------
	a) Fuera monedas del mapa (CoinService.Clear), habilidades reiniciadas
	   (AbilityService.ResetRound: minas, cuerdas, cargas y cooldowns), nadie hace daño.
	b) Ganadores = los del resultado del modo, quitando a los que abandonaron.
	c) Sin oscuridad (el ciego también ve su cinemática).
	d) RoundStats.Finish(ganadores, empate): calcula y PAGA los premios de cada uno
	   (participar 15, ganar 60, cada eliminación 15, cada minuto vivo 10, cada 10 s de
	   rey 4; todo × su multiplicador de monedas; ShopConfig.Economy.Rewards), suma la
	   victoria (Wins) y prepara un resumen por jugador.
	e) BadgeAwardService.OnRoundEnd: logros de fin de ronda.
	f) CutsceneService.Show: pone las copias de los ganadores en los podios de
	   Workspace > WinnerStage > Pads, celebrando.
	g) setStatus("gameover", { Winner = título... }) y a cada participante (menos los
	   excluidos) RoundRemote "Cutscene" { título, ganadores, nombres, duración, si
	   ganaste... } y "Summary" (su tabla). → CutsceneClient.
	h) countdown(WINNING_TIME).

	Vuelta al lobby:
	  · mode.Cleanup(ctx) si existe (King quita la corona).
	  · Se borran la copias, RoundStats, el atributo RoundMode.
	  · Cortina "BACK TO THE LOBBY" a quien seguía en el mapa.
	  · returnToLobby: a todos sin armas, Status "lobby" (o "noplay"), equipo
	    "Lobby", y a quien seguía en el mapa, personaje nuevo en LobbySpawn (sin la
	    vida extra del juggernaut ni atributos de la ronda).
	  · A los 2.5 s se destapa la pantalla. La regla de daño vuelve a la normal.
	  · El bucle descarga el mapa (unloadCurrentMap) y empieza otra vuelta.

--------------------------------------------------------------------------------
8. LO QUE PUEDE CAMBIAR UN ADMIN (API pública de RoundModule)
--------------------------------------------------------------------------------
	RoundSystem:GetStatus()          fase actual
	RoundSystem:GetTime()            segundos que quedan
	RoundSystem:SkipPhase()          acaba la fase ya              (comando skipphase)
	RoundSystem:SetNextMode(id)      próximo modo sin votar        (nextmode)
	RoundSystem:SetNextMap(nombre)   próximo mapa sin votar        (choosemap)
	RoundSystem:GetMapNames()        mapas disponibles             (listmaps)

--------------------------------------------------------------------------------
9. EN STUDIO (para probar solo)
--------------------------------------------------------------------------------
	Settings > RoundConfig:
	  STUDIO_SOLO_TEST = true     con 1 jugador la ronda empieza igual (MinPlayers 1)
	                              y aparece "MuñecoDePruebas" para golpear. La ronda
	                              en solitario solo acaba al morir o por tiempo.
	  STUDIO_SOLO_ROLE            "survivor" o "blind": tu papel en solitario
	  STUDIO_SOLO_DEATH_CAM       ver la pantalla de muerte al morir en solitario
	  FORCE_MODE = "Tag"          salta la votación de modo (nil = votar)
	Para ir rápido baja INTERMISSION_TIME y MAP_VOTE_TIME... y devuélvelos antes de
	publicar. Todo esto solo vale en Studio (RunService:IsStudio()).

--------------------------------------------------------------------------------
10. RESUMEN DE TODOS LOS MENSAJES DE LA RONDA (RoundRemote)
--------------------------------------------------------------------------------
	cliente → servidor
	  "Play"         MainMenuClient       salir del menú principal
	  "Vote", modo   ModeVoteClient       votar un modo
	  "MatchReady"   MatchLoadingClient   ya tengo el mapa cargado
	  "LeaveMatch"   MenuClient           Back to lobby
	  "Stuck"        SafetyClient         en mi pantalla me caí al vacío / me rompí
	  "Revive"       DeathClient          quiero revivir (Robux)
	servidor → cliente
	  "Transition"   TransitionClient     tapar/destapar la pantalla
	  "MatchLoading" MatchLoadingClient   enseña la carga del mapa
	  "ModeVote", "ModeVoteEnd"  ModeVoteClient
	  "Announce"     HudClient            aviso para algunos jugadores (p. ej. "You fell!")
	  "Death", "Revived", "ReviveFailed"  DeathClient
	  "Cutscene", "Summary"               CutsceneClient
	  "Cancel"       CorrectionController una operación tuya se ha cancelado
	Y RoundGuiRemote (estado, segundos, info) → RoundGuiScript en cada publish.
]==]

return nil
