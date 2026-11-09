--[==[
================================================================================
	GUÍA DE SEE OR DIE — 12 · ADMIN Y EVENTOS GLOBALES
	AdminService · AdminCommands · AdminTypes · AdminFun · LiveOpsService ·
	GlobalEventsService · GlobalAbuseService · Settings > AdminConfig
================================================================================

--------------------------------------------------------------------------------
1. LA CONSOLA (Cmdr)
--------------------------------------------------------------------------------
	Se abre con F2 o escribiendo /cmdr en el chat (vale en móvil y consola). Escribe
	"help" para ver los comandos. Solo sale si tienes nivel de admin.
	Cmdr es una librería de terceros (ServerScriptService > Cmdr): no la toques.
	Los comandos PROPIOS del juego están en ServerScriptService > Server >
	AdminCommands > <Grupo>.

	Niveles (Settings > AdminConfig):
	  1 Moderator   expulsar, banear, avisar, ver el anti-trampas, mover jugadores
	  2 Admin       además: monedas, objetos, pases, rondas, diversión, LiveOps
	  3 Owner       todo (incluidos los comandos peligrosos de Cmdr)
	Quién tiene nivel:
	  · GroupRanks: rango en el grupo IFD Studios → nivel (ahora solo el dueño, rango
	    255 = nivel 3).
	  · Users: UserIds con nivel fijo. PARA HACER ADMIN A ALGUIEN, añade aquí
	    [SuUserId] = 2 (o 1 para moderador).
	  · En Studio, los jugadores de prueba locales (Player1, Player2...) tienen
	    StudioLevel = 3.
	  · setadmin <jugador> <nivel> lo cambia solo durante esta sesión.
	Qué nivel pide cada grupo de comandos: AdminConfig.CommandLevels.

	SEGURIDAD: el permiso se comprueba en el SERVIDOR (AdminService, hook BeforeRun
	de Cmdr) antes de ejecutar CUALQUIER comando. El cliente solo decide si enseña la
	consola (AdminClient, atributo "AdminLevel"). Todo lo que se ejecuta queda en la
	consola del servidor como "[Admin] ...".

--------------------------------------------------------------------------------
2. LOS COMANDOS DEL JUEGO (entre paréntesis, otros nombres que valen)
--------------------------------------------------------------------------------
	Players     fly, unfly(land), tp(teleportto), bring, bringall, tpall,
	            speed(walkspeed), god(godmode), invisible(invis), size(scale), jail,
	            unjail(free), freeze, heal, info(whois), respawn(re)
	Round       choosemap(nextmap), listmaps(maps), nextmode(choosegamemode,
	            choosemode), roundinfo(round), skipphase(skip)
	Economy     givecoins(coins), setcoins, giveitem(item), giveability,
	            giveskin, giveweapon, giveemote, giveeverything, givespin,
	            removeitem(takeitem), givepass, revokepass, givewins(wins), boost,
	            weapon (darle un arma YA, en la partida)
	Fun         adminabuse(abuse) / stopabuse, globaladminabuse(gabuse) /
	            stopglobalabuse, launch(yeet), explode(boom), rocket, smite,
	            slap, banana(slip), spin(beyblade), bighead, dance(party),
	            coinrain(makeitrain)
	LiveOps     globalannounce(ga), addcode(newcode), removecode(delcode),
	            listcodes(codes), globalcoinmultiplier(gcm), stopglobalmultiplier,
	            globalcoins, globalspin, globalgive, globalstatus(globalevents)
	AntiCheat   acscore(acs), acreset, acexempt, aclog, acflag
	Moderation  ban, banid (0 horas = para siempre), unban, warn
	Owner       setadmin, shutdown
	Más los de Cmdr: kick, kill, to, announce, etc.

	Ejemplos:
	  givecoins me 500
	  nextmode Tag                 (la próxima ronda será Tag, sin votar)
	  choosemap Arena
	  skipphase                    (acaba la fase actual: útil para probar)
	  adminabuse 10 2 1.5 0.6 true Party!   (10 min, monedas x2, velocidad 1.5,
	                               gravedad 0.6, disco, mensaje) en ESTE servidor
	  addcode SUMMER 500 1 0 None None None None 0 48   (500 monedas, sin boost ni
	                               objetos, usos ilimitados, dura 48 h, en TODOS los
	                               servidores)
	  gcm 2 30                     (monedas x2 para todos en todos los servidores 30 min)

--------------------------------------------------------------------------------
3. CÓMO ESTÁ HECHO UN COMANDO (dos ModuleScripts por comando)
--------------------------------------------------------------------------------
	AdminCommands > Economy > givecoins          (la DEFINICIÓN: nombre y argumentos)
		return {
			Name = "givecoins",
			Aliases = { "coins" },
			Description = "Gives coins (negative = takes them).",
			Group = "Economy",                -- decide el nivel (AdminConfig)
			Args = {
				{ Type = "players", Name = "Players", Description = "Who." },
				{ Type = "integer", Name = "Amount", Description = "How many." },
			},
		}
	AdminCommands > Economy > givecoinsServer    (lo que HACE, en el servidor)
		local AdminService = require(game:GetService("ServerScriptService").Server.Modules.AdminService)
		local S = AdminService.Services       -- los servicios del juego

		return function(_, players: { Player }, amount: number)
			for _, player in players do
				S.DataService.AddCoins(player, amount, false)
			end
			return ("%+d coins to %d player(s)."):format(amount, #players)
		end
	El texto que devuelve es lo que ve el admin en la consola.
	AdminService.Services: AntiCheatService, DataService, RoundSystem, WeaponService,
	PlayerManager (los pasa Main). Otros módulos se pueden pedir con require.
	Tipos de argumento: los de Cmdr (player, players, string, number, integer,
	boolean...) y los del juego en AdminTypes > GameTypes: mode, weapon, pass,
	itemKind, skin, ability, emote, spin, skinOrNone, weaponOrNone, abilityOrNone,
	emoteOrNone, spinOrNone, coinMultiplier (autocompletan con los Config).

	Reglas para comandos nuevos:
	  · Si MUEVES a alguien, usa AdminFun.Move(jugador, cframe) (o AdminFun.Grace):
	    si no, el anti-trampas lo toma por un teletransporte ilegal.
	  · Si un texto lo ven otros jugadores, fíltralo (TextService), como hacen warn y
	    globalannounce.
	  · Si da algo, usa las funciones de DataService (guardan y avisan al jugador).

--------------------------------------------------------------------------------
4. AYUDAS DE LOS COMANDOS (AdminFun)
--------------------------------------------------------------------------------
	Grace(jugador, s)        el anti-trampas no mira su movimiento esos segundos
	Move(jugador, cframe)    teletransporte "limpio"
	SetFly(jugador, sí/no, velocidad?)  vuelo (atributo AdminFly; lo maneja
	                         AdminFlyClient en su cliente: Espacio/A sube, Ctrl o Q/B baja)
	Jail / Unjail            cárcel
	StartAbuse(opciones) / StopAbuse()  ADMIN ABUSE en este servidor: gravedad,
	                         velocidad, monedas xN, disco y banner (atributos del
	                         Workspace AdminAbuse, AdminAbuseEndsAt, AdminAbuseTitle →
	                         AdminAbuseClient)

--------------------------------------------------------------------------------
5. EN DIRECTO EN TODOS LOS SERVIDORES
--------------------------------------------------------------------------------
	Todos usan MessagingService (mensajes entre servidores) y, lo que debe durar, un
	DataStore (para que los servidores que abran después también se enteren).

	LiveOpsService
	  · Anuncio global (globalannounce "texto" [segundos]): se filtra, se manda a
	    todos los servidores y cada uno lo enseña (AnnounceRemote →
	    AnnouncementClient: banner + chat). Llevan un Id para no salir dos veces.
	  · Códigos en directo (addcode / removecode / listcodes): DataStore
	    "LiveOps_v1"; los servidores recargan al momento y cada 2 min por si acaso.
	    Los usos máximos son globales (IncrementAsync). removecode también desactiva
	    uno fijo de RewardsConfig.Codes.
	GlobalEventsService
	  · Multiplicador global de monedas (gcm): DataStore "GlobalEvents_v1"; se suma a
	    los demás multiplicadores; el HUD lo enseña (atributos del Workspace
	    GlobalCoinMultiplier y GlobalCoinMultiplierEndsAt).
	  · Regalos a todos los conectados: globalcoins, globalspin, globalgive.
	  · globalstatus: qué hay en marcha.
	GlobalAbuseService (globaladminabuse / stopglobalabuse)
	  · El Admin Abuse en TODOS los servidores, con extras: monedas cada minuto, un
	    giro gratis, "caos" (cosas graciosas a jugadores al azar cada X s), fuegos
	    artificiales. DataStore "GlobalAbuse_v1": los servidores nuevos se unen con
	    el tiempo que quede.

	OJO al probar en Studio: para usar DataStores y MessagingService hace falta
	"Enable Studio Access to API Services" (Game Settings > Security), y entonces
	tocas los datos REALES del juego (códigos, multiplicadores...).

--------------------------------------------------------------------------------
6. BANEOS
--------------------------------------------------------------------------------
	ban / banid / unban usan la API de baneos de Roblox (Players:BanAsync): sirven en
	todos los servidores, se guardan solos y NO funcionan en Studio sin publicar.
	AntiCheatService.Ban / Unban son lo mismo desde código. El anti-trampas por sí
	solo nunca banea (su ban temporal está apagado en AntiCheatConfig).
]==]

return nil
