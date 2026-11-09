--!strict
--[[
	AdminService
	Tipo: ModuleScript (servidor)
	Ruta: ServerScriptService > Server > Modules > AdminService

	Consola de admin con Cmdr (https://github.com/evaera/Cmdr, ServerScriptService > Cmdr).
	  · Permisos: Settings > AdminConfig (rango en el grupo o UserId → nivel 1-3). Cada
	    comando tiene un Group y AdminConfig.CommandLevels dice qué nivel necesita. Se
	    comprueba en el servidor (hook BeforeRun), así que el cliente no puede saltárselo.
	  · El nivel se publica en el atributo del jugador "AdminLevel" (AdminClient lo usa para
	    activar la consola solo a quien puede usarla).
	  · Comandos propios: ServerScriptService > Server > AdminCommands (cada comando es un
	    ModuleScript con su definición + otro "<nombre>Server" con lo que hace).
	  · Tipos propios: ServerScriptService > Server > AdminTypes (mode, weapon, pass, itemKind).
	  · Anti-trampas: los comandos usan AntiCheatService y, cuando el anti-trampas avisa,
	    los admins conectados lo ven en pantalla (AdminConfig.AntiCheatAlerts). Tras
	    cualquier comando se da tiempo de gracia al movimiento de todos (teletransportes de
	    los comandos tp, bring, to... no cuentan como trampa).
	  · Todo lo que se ejecuta queda en la consola del servidor ("[Admin] ...").

	  AdminService.Start()
	  AdminService.GetLevel(player) -> 0..3
	  AdminService.Services            servicios del juego que usan los comandos
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")
local SettingsFolder = ReplicatedStorage:WaitForChild("Settings")

local AdminConfig = require(SettingsFolder:WaitForChild("AdminConfig")) :: any

local AdminService = {}
AdminService.Services = {} :: { [string]: any }

local started = false

local function computeLevel(player: Player): number
	-- Solo los jugadores de prueba locales de Studio (UserId <= 0). Antes cualquiera en
	-- Studio era Owner, también las cuentas reales de los testers en un Team Test
	if RunService:IsStudio() and player.UserId <= 0 then
		return AdminConfig.StudioLevel or 3
	end
	local fixed = AdminConfig.Users[player.UserId]
	if type(fixed) == "number" then
		return fixed
	end
	local rank = 0
	pcall(function()
		rank = player:GetRankInGroup(AdminConfig.GroupId)
	end)
	for _, entry in AdminConfig.GroupRanks do
		if rank >= entry.MinRank then
			return entry.Level
		end
	end
	return 0
end

function AdminService.GetLevel(player: Player): number
	local level = player:GetAttribute("AdminLevel")
	return if type(level) == "number" then level else 0
end

-- Avisos del anti-trampas para los admins conectados
local function connectAlerts()
	local alerts = AdminConfig.AntiCheatAlerts
	local AntiCheatService = AdminService.Services.AntiCheatService
	local DataService = AdminService.Services.DataService
	if not alerts or not alerts.Enabled or not AntiCheatService or not DataService then
		return
	end
	AntiCheatService.Flagged:Connect(function(player: Player, points: number, reason: string, detail: string?, score: number)
		if points < alerts.MinPoints then
			return
		end
		local text = ("[AntiCheat] %s +%d %s (%d)"):format(player.Name, points, reason, math.floor(score))
		for _, admin in Players:GetPlayers() do
			if admin ~= player and AdminService.GetLevel(admin) >= alerts.MinLevel then
				DataService.Notify(admin, "Toast", { Text = text, Icon = "IconWarning" })
			end
		end
	end)
end

-- services: { AntiCheatService, DataService, RoundSystem, WeaponService, PlayerManager, ... }
function AdminService.Start(services: { [string]: any })
	if started then
		return
	end
	started = true
	AdminService.Services = services

	local Cmdr = require(ServerScriptService:WaitForChild("Cmdr")) :: any
	local registry = Cmdr.Registry
	-- Tipos propios (mode, weapon, pass, itemKind): Cmdr los replica también al cliente
	registry:RegisterTypesIn(ServerScriptService:WaitForChild("Server"):WaitForChild("AdminTypes"))
	-- Los propios primero: si alguno se llama como uno de Cmdr, gana el nuestro
	registry:RegisterCommandsIn(ServerScriptService:WaitForChild("Server"):WaitForChild("AdminCommands"))
	registry:RegisterDefaultCommands()

	-- Permisos (en el servidor: el cliente no puede saltárselo)
	registry:RegisterHook("BeforeRun", function(context: any): string?
		if context.Executor == nil then
			return nil -- lo ejecuta el propio servidor
		end
		local needed = AdminConfig.CommandLevels[context.Group] or 3
		if AdminService.GetLevel(context.Executor) < needed then
			return "You don't have permission to run this command."
		end
		return nil
	end, 0)

	-- Registro + gracia de movimiento para todos (los teletransportes de admin no son trampa)
	registry:RegisterHook("AfterRun", function(context: any): string?
		if context.Group ~= "DefaultUtil" then -- "var", "alias"... los lanza la propia consola
			print(("[Admin] %s: %s"):format(if context.Executor then context.Executor.Name else "server", context.RawText))
		end
		local now = workspace:GetServerTimeNow()
		for _, player in Players:GetPlayers() do
			local character = player.Character
			if character then
				character:SetAttribute("TeleportedAt", now)
			end
		end
		return nil
	end, 100)

	local function onPlayer(player: Player)
		local level = computeLevel(player)
		player:SetAttribute("AdminLevel", level)
		if level > 0 then
			print(("[Admin] %s (%d) entra con nivel %d"):format(player.Name, player.UserId, level))
		end
	end
	Players.PlayerAdded:Connect(onPlayer)
	for _, player in Players:GetPlayers() do
		task.spawn(onPlayer, player)
	end
	connectAlerts()
end

return AdminService
