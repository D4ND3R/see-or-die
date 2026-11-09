--!strict
--[[
	GlobalStatsService
	Tipo: ModuleScript (servidor)
	Ruta: ServerScriptService > Server > Modules > GlobalStatsService

	Tablas globales de todos los servidores (Settings > LeaderboardsConfig):
	  · Cada UploadInterval sube las estadísticas de los jugadores conectados a un
	    OrderedDataStore por tabla ("Leaderboard_<Id>_<StoreVersion>"), solo si cambiaron.
	    También al salir del juego.
	  · Cada RefreshInterval descarga las Size primeras posiciones de cada tabla y guarda
	    los nombres (Players:GetNameFromUserIdAsync, con caché).
	  · Los clientes las piden con StatsRemote (RemoteFunction) "Leaderboards":
	      { UpdatedAt = os.time(), Boards = { [Id] = { { Rank, UserId, Name, Value } } } }
	Todo va protegido con pcall: si el DataStore falla (o en Studio sin acceso a la API),
	las tablas simplemente salen vacías.
]]

local Players = game:GetService("Players")
local DataStoreService = game:GetService("DataStoreService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SettingsFolder = ReplicatedStorage:WaitForChild("Settings")

assert(RunService:IsServer(), "GlobalStatsService solo funciona en el servidor")

local Config = require(SettingsFolder:WaitForChild("LeaderboardsConfig")) :: any
local DataService = require(script.Parent:WaitForChild("DataService"))
local AntiCheatService = require(script.Parent:WaitForChild("AntiCheatService"))
local StatsRemote = ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Remotes"):WaitForChild("StatsRemote") :: RemoteFunction

type Entry = { Rank: number, UserId: number, Name: string, Value: number }

local GlobalStatsService = {}

local stores: { [string]: OrderedDataStore } = {}
local boards: { [string]: { Entry } } = {}
local uploaded: { [Player]: { [string]: number } } = {}
local names: { [number]: string } = {}
local updatedAt = 0
local started = false

local function storeFor(boardId: string): OrderedDataStore?
	if stores[boardId] then
		return stores[boardId]
	end
	local ok, store = pcall(function()
		return DataStoreService:GetOrderedDataStore(("Leaderboard_%s_%s"):format(boardId, Config.StoreVersion))
	end)
	if ok and store then
		stores[boardId] = store
		return store
	end
	return nil
end

-- Valor de una estadística del perfil ("Wins" o "Stats.Kills")
local function statValue(profile: any, path: string): number
	local value: any = profile
	for key in string.gmatch(path, "[^%.]+") do
		if type(value) ~= "table" then
			return 0
		end
		value = value[key]
	end
	return if type(value) == "number" then math.max(0, math.floor(value)) else 0
end

local function upload(player: Player)
	local profile = DataService.Get(player)
	if not profile then
		return
	end
	local last = uploaded[player] or {}
	uploaded[player] = last
	for _, board in Config.Boards do
		local value = statValue(profile, board.Stat)
		if last[board.Id] ~= value and value > 0 then
			local store = storeFor(board.Id)
			if store then
				local ok = pcall(function()
					(store :: OrderedDataStore):SetAsync(tostring(player.UserId), value)
				end)
				if ok then
					last[board.Id] = value
				end
			end
		end
	end
end

local function nameOf(userId: number): string
	if names[userId] then
		return names[userId]
	end
	local online = Players:GetPlayerByUserId(userId)
	if online then
		names[userId] = online.DisplayName
		return online.DisplayName
	end
	local ok, name = pcall(function()
		return Players:GetNameFromUserIdAsync(userId)
	end)
	local result = if ok and type(name) == "string" then name else ("Player " .. userId)
	names[userId] = result
	return result
end

local function refresh()
	for _, board in Config.Boards do
		local store = storeFor(board.Id)
		if not store then
			continue
		end
		local ok, pages = pcall(function()
			return (store :: OrderedDataStore):GetSortedAsync(false, math.clamp(Config.Size, 1, 100))
		end)
		if not ok or not pages then
			continue
		end
		local page = (pages :: DataStorePages):GetCurrentPage()
		local list: { Entry } = {}
		for rank, item in page do
			local userId = tonumber(item.key)
			if userId then
				table.insert(list, { Rank = rank, UserId = userId, Name = nameOf(userId), Value = item.value })
			end
		end
		boards[board.Id] = list
	end
	updatedAt = os.time()
end

function GlobalStatsService.GetBoards(): { [string]: { Entry } }
	return boards
end

function GlobalStatsService.Start()
	if started or not Config.Enabled then
		return
	end
	started = true
	StatsRemote.OnServerInvoke = function(player: Player, action: unknown): any
		if action ~= "Leaderboards" or not AntiCheatService.Throttle(player, "StatsRemote") then
			return nil
		end
		return { UpdatedAt = updatedAt, Boards = boards }
	end
	Players.PlayerRemoving:Connect(function(player)
		pcall(upload, player)
		uploaded[player] = nil
	end)
	task.spawn(function()
		task.wait(10) -- que carguen los perfiles
		local sinceUpload, sinceRefresh = Config.UploadInterval, Config.RefreshInterval
		while true do
			if sinceUpload >= Config.UploadInterval then
				sinceUpload = 0
				for _, player in Players:GetPlayers() do
					pcall(upload, player)
				end
			end
			if sinceRefresh >= Config.RefreshInterval then
				sinceRefresh = 0
				pcall(refresh)
			end
			task.wait(5)
			sinceUpload += 5
			sinceRefresh += 5
		end
	end)
end

return GlobalStatsService
