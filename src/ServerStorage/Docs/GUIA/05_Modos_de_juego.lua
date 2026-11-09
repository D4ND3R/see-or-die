--[==[
================================================================================
	GUÍA DE SEE OR DIE — 05 · MODOS DE JUEGO
	Server > Modules > GameModes > <Modo>  (reglas)  ·  Settings > ModesConfig (lo
	que se ve: nombre, descripción, color, mínimo de jugadores)
================================================================================

--------------------------------------------------------------------------------
1. LA IDEA
--------------------------------------------------------------------------------
	RoundModule sabe hacer una ronda, pero NO sabe quién es ciego, quién gana ni si
	un golpe hace daño. Eso lo decide el MODO. Cada modo es un ModuleScript hijo de
	GameModes que devuelve una tabla de funciones. RoundModule las llama en
	momentos fijos, como "preguntas":

	  Setup(ctx)                 ¿cómo empieza? (papeles, equipos, armas, posiciones)
	  Rule(ctx, atacante, objetivo)   (opcional) ¿qué hace este golpe?
	                             "damage" = hace daño · "push" = solo empuja (y avisa
	                             a OnHit) · "none" = nada
	  OnHit(ctx, atacante, objetivo, info, resultado)  (opcional) algo golpeó a
	                             alguien (robar la corona, pasarla en Tag...)
	  OnKilled(ctx, asesino, víctima)  (opcional) alguien murió. Devuelve true si el
	                             modo se encarga (no queda eliminado)
	  Rescue(ctx, jugador)       (opcional) se cayó al vacío: devuelve un CFrame
	                             del mapa para devolverlo en vez de matarlo
	  CheckWinner(ctx)           ¿ya hay ganador? Devuelve un Result o nil.
	                             Se pregunta cada 0.2 s
	  OnTimeUp(ctx)              se acabó el tiempo: devuelve el Result
	  Cleanup(ctx)               (opcional) recoger lo suyo al final

	Result (lo que devuelven CheckWinner y OnTimeUp):
	  { Winners = { jugadores }, Title = "SURVIVORS WIN!", Subtitle = "...",
	    Color = Color3, Draw = true/nil }
	  Title y Subtitle salen en la cinemática (en inglés: lo ve el jugador).

	Si una función del modo da error, RoundModule lo captura con pcall: avisa en la
	consola y sigue (en el peor caso todos vuelven al lobby).

--------------------------------------------------------------------------------
2. ctx: LA CAJA DE HERRAMIENTAS QUE RECIBE EL MODO
--------------------------------------------------------------------------------
	RoundModule.buildContext crea "ctx" para cada ronda. Un modo NUNCA toca
	PlayerManager, TeamService o WeaponService directamente: usa ctx.

	Datos
	  ctx.ModeId            "Classic", "Tag"...
	  ctx.Map               el modelo del mapa en el Workspace
	  ctx.Players           los que empezaron la ronda (lista)
	  ctx.Solo / SoloRole   prueba en solitario en Studio y el papel elegido
	  ctx.Random            un Random propio de la ronda
	  ctx.Data              tabla LIBRE para el modo (quién es el rey, inmunidades...).
	                        Se borra con la ronda
	Papeles y armas
	  ctx.SetRole(jugador, papel, equipo, velocidad?)
	        papel "blind" | "survivor"; equipo = clave de ModesConfig.Teams; velocidad
	        = multiplicador (1.15 = 15 % más rápido; atributo RoleSpeedMultiplier).
	        Pone Status "game", el equipo (colisiones), y lo apunta en RoundStats.
	  ctx.GiveWeapon(jugador, arma?)   quita las que tenga y le da una. arma nil = la
	        que lleva equipada en su inventario (LoadoutService), con su skin
	  ctx.StripWeapons(jugador)        sin armas
	Posiciones
	  ctx.SpawnFor(tipo, número) → CFrame
	        "Blind"    alrededor de RoundSpawns > Blind (en filas de 3)
	        "Survivor" alrededor de RoundSpawns > Survivors (filas de 4)
	        "Spread"   repartidos por las partes de la carpeta "Spawns" del mapa (si no
	                   existe, entre Blind y Survivors)
	  ctx.Teleport(jugador, cframe)    lo mueve (marca TeleportedAt: el anti-trampas no
	                                   lo cuenta)
	  ctx.Respawn(jugador, alAparecer, cframe?)   personaje nuevo DURANTE la ronda y
	        luego llama alAparecer(personaje) (p. ej. darle arma y llevarlo al mapa)
	Consultas
	  ctx.IsAlive(jugador)   en la ronda, Status "game", Alive y con personaje vivo
	  ctx.Alive(papel?)      lista de vivos (de ese papel, o todos)
	  ctx.AliveInTeam(equipo)
	Otros
	  ctx.Eliminate(jugador) eliminarlo a mano (p. ej. el que la lleva al final en Tag)
	  ctx.Announce(jugadores?, texto, icono?)  aviso en pantalla (nil = todos)

	Utilidades de GameModes (el padre):
	  GameModes.Shuffle(lista, random)              copia barajada
	  GameModes.SetupBlindVsSurvivors(ctx, cuántosCiegos, velocidadCiego, armasParaSupervivientes)
	        el reparto clásico: baraja, los primeros son ciegos (con arma) y el resto
	        supervivientes; los coloca en sus puntos de salida.

--------------------------------------------------------------------------------
3. LOS 7 MODOS
--------------------------------------------------------------------------------
	Classic ("Classic")
	  Setup: 1 ciego con su arma (1.15 de velocidad); supervivientes SIN arma.
	  Gana el ciego si no queda ningún superviviente. Ganan los supervivientes vivos
	  si muere el ciego o se acaba el tiempo. Los dos a 0 → empate.

	Infection ("Infection")
	  Setup: 1 ciego (2 con 8 jugadores o más), supervivientes sin arma.
	  OnKilled: quien muere pasa a ciego y a los 2.5 s vuelve al mapa con su arma
	  ("YOU'VE BEEN INFECTED!"). Nadie queda eliminado.
	  Rescue: caer al vacío no infecta. Ganan los ciegos si no queda ningún
	  superviviente; los supervivientes vivos si se acaba el tiempo.

	Juggernaut ("Juggernaut")
	  Setup: 1 ciego con 200 + 120 × supervivientes de vida, 1.05 de velocidad,
	  atributo "Juggernaut" y SUS habilidades (AbilitiesConfig.ModeOverrides:
	  Brutal Charge, Earthquake, Roar). Los supervivientes SÍ llevan su arma.
	  Ganan los supervivientes (todos, también los muertos) si lo derriban; el
	  juggernaut si elimina a todos o se acaba el tiempo.

	PureBlindness ("Total Blindness")
	  Setup: TODOS ciegos, equipo "Solo" (chocan y se dañan entre todos), cada uno
	  con su arma, repartidos ("Spread"). Nadie tiene que silbar (solo silban los
	  supervivientes). Gana el último en pie; al acabar el tiempo, el vivo con más
	  eliminaciones.

	TeamBlindness ("Blind War")
	  Setup: dos equipos (Red / Blue) alternos, todos ciegos y con arma. Cada uno ve
	  siempre a sus compañeros en verde (BlindVision). Gana el equipo que deja sin
	  nadie al otro (gana TODO el equipo: se guarda en ctx.Data.TeamOf). Al acabar el
	  tiempo, el equipo con más vivos; igualados = empate.

	King ("King") — modo de ATRAPAR (ModesConfig: Catch = { By = "survivor" })
	  Setup: todos "Challenger" (supervivientes) sin armas; uno al azar es el REY:
	  papel ciego, equipo "King", 1.15 de velocidad y una corona 3D en la cabeza
	  (ReplicatedStorage > Assets > Crown). Workspace.KingUserId = el rey.
	  Rule: nadie hace daño, solo empujones ("push").
	  Atrapar al rey (clic, CatchService) le roba la corona: el que atrapa pasa a ser
	  el rey ciego y tiene 3 s de inmunidad. RoundStats cuenta el tiempo de rey
	  (premio por cada 10 s). Si alguien se cae, vuelve con su papel.
	  Gana quien sea rey al acabar el tiempo. Cleanup quita la corona.

	Tag ("Tag") — modo de ATRAPAR (Catch = { By = "blind" })
	  Setup: uno al azar "la lleva" (ciego, 1.15) y el resto corren. Sin armas.
	  Rule: solo el que la lleva puede "empujar" a un superviviente no inmune.
	  OnHit: se cambian los papeles; el que la soltó tiene 3 s de inmunidad.
	  Si el que la lleva se va del juego, la lleva otro al azar.
	  Al acabar el tiempo el que la lleva queda eliminado y ganan todos los demás.

--------------------------------------------------------------------------------
4. EQUIPOS Y COLISIONES (Settings > ModesConfig > Teams)
--------------------------------------------------------------------------------
	Lobby · Blind · Survivor · Red · Blue · King · Challenger · Solo
	Cada equipo: Name (lo que se lee en la lista de jugadores), Color, Icon, Order y
	Collide:
	  Collide = false   los del mismo equipo se ATRAVIESAN y no se dañan
	                    (DamageService.DefaultRule mira ModesConfig.SameSide)
	  Collide = true    los del mismo equipo chocan (King, Challenger, Solo)
	El equipo lo pone ctx.SetRole → TeamService.SetTeam: atributo "Team" del jugador y
	grupo de colisión "Team_<equipo>" en todas las piezas de su personaje.
	"Solo" nunca cuenta como mismo bando (todos contra todos).

	El título grande del principio ("YOU ARE ONE OF THE / SURVIVORS") NO sale de
	ModesConfig: lo elige RoundGuiScript (función teamText) según el modo, el papel y
	el equipo. Si creas un modo con un nombre de equipo especial, añádelo ahí.

--------------------------------------------------------------------------------
5. MODOS DE ATRAPAR (Tag, King)
--------------------------------------------------------------------------------
	En ModesConfig el modo lleva Catch = { By = "blind" | "survivor" } (qué papel
	atrapa). Entonces:
	  (cliente) CatchClient: clic al vacío / toque / RT → animación de atrapar →
	            CatchRemote:FireServer("Catch")
	  (servidor) CatchService: ¿el modo es de atrapar? ¿tienes el papel que atrapa?
	            ¿cooldown? ¿vivo, sin aturdir? → busca al jugador más cercano de OTRO
	            papel en tu alcance (posición rebobinada con LagCompensation) →
	            DamageService.Apply(tú, él, 0 de daño, { Source = "Catch", Melee = true })
	  → la regla del modo devuelve "push" → DamageService.Hit → RoundModule llama a
	    mode.OnHit → el modo hace el cambio (pasarla, robar la corona).
	Ajustes del alcance y el cooldown: Settings > GameplayConfig > Catch.

--------------------------------------------------------------------------------
6. LO QUE SE VE DE CADA MODO (Settings > ModesConfig > Modes)
--------------------------------------------------------------------------------
	Id           igual que el nombre del ModuleScript en GameModes
	Name/Short   nombre en la votación, el HUD y la carga
	Description  texto de la carta de votación
	Icon         clave de AssetIds.Images (ahora "IconQuestion" = sin icono todavía)
	Color        color de la carta y de los textos del modo
	MinPlayers   mínimo de jugadores para que salga en la votación
	Order        orden en listas
	Catch        solo modos de atrapar
	NoRevive     (opcional) true = en este modo no se puede revivir
	ModesConfig.VoteOptions = 3 (cartas que salen) · ModesConfig.VoteTime = 12

	Cómo crear un modo nuevo, con el código completo: 15_Recetas.
]==]

return nil
