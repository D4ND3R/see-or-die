--[[
	AdminConfig
	Tipo: ModuleScript
	Ruta: ReplicatedStorage > Settings > AdminConfig

	Quién puede usar la consola de admin (Cmdr) y qué puede hacer. La lee AdminService.
	Niveles (cada uno puede hacer lo suyo y lo de los de debajo):
	  1 Moderator   expulsar, banear, avisar, ver el anti-trampas, mover jugadores
	  2 Admin       además: monedas, objetos, pases, rondas, comandos de depuración
	  3 Owner       todo (incluye los comandos peligrosos de Cmdr)
	Abrir la consola: tecla F2 (o escribir /cmdr en el chat, también en móvil).
]]

return {
	-- Rango en el grupo del juego → nivel. OJO: solo el dueño. Antes había reglas para los
	-- rangos 250 y 200 y el rol "High member" (rango 254) daba Admin a cualquiera que lo
	-- tuviera (así consiguió admin un tester). Los demás admins van por UserId en Users.
	GroupId = 16477195,
	GroupRanks = {
		{ MinRank = 255, Level = 3 }, -- dueño del grupo
	},
	-- UserIds con nivel fijo (mandan sobre el grupo): [UserId] = nivel
	Users = {
		-- [123456789] = 1, -- moderador
		-- [987654321] = 2, -- admin
	},
	-- En Studio, nivel de los jugadores de prueba LOCALES (Player1, Player2...: UserId
	-- negativo). Las cuentas reales (también en Team Test) siguen las reglas de arriba.
	StudioLevel = 3,

	-- Nivel necesario por grupo de comandos (el "Group" de cada comando)
	CommandLevels = {
		Help = 1,
		DefaultUtil = 1,
		Moderation = 1,
		AntiCheat = 1,
		Players = 1,
		Economy = 2,
		Round = 2,
		Fun = 2, -- explode, rocket, slap, adminabuse, coinrain, dance...
		LiveOps = 2, -- anuncios globales y códigos (afectan a TODOS los servidores)
		DefaultDebug = 2, -- position, uptime, version, fetch... de Cmdr
		DefaultAdmin = 1, -- kick, kill, teleport, bring, to, announce, respawn... de Cmdr
		Owner = 3,
	},

	-- Avisos del anti-trampas en pantalla para los admins conectados
	AntiCheatAlerts = {
		Enabled = true,
		MinPoints = 3, -- no avisa de los avisos pequeños (lag)
		MinLevel = 1,
	},

	ActivationKeys = { Enum.KeyCode.F2 },
	ChatCommand = "/cmdr",
}
