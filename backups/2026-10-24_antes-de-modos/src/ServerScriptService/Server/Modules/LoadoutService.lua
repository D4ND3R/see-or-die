--!strict
--[[
	LoadoutService
	Tipo: ModuleScript (servidor)
	Ruta: ServerScriptService > Server > Modules > LoadoutService

	Inventario de habilidades y ajustes de cada jugador.

	  · Equipa una habilidad por inventario (General / Survivor / Blind) y la publica en
	    los atributos del jugador "Ability_General", "Ability_Survivor", "Ability_Blind".
	  · Solo se puede cambiar en el lobby (Status "lobby" o "noplay").
	  · Ajustes de audio: atributos "Setting_Music" y "Setting_Sfx".
	  · Todo se guarda en el DataStore "PlayerData_v1" (si Studio no tiene acceso a la
	    API, funciona igual pero sin guardar).

	LoadoutRemote (RemoteFunction):
	  ("Equip", slot, abilityId) -> (ok, motivo?)
	  ("Setting", "Music" | "Sfx", boolean) -> ok
]]

local Players = game:GetService("Players")
local DataStoreService = game:GetService("DataStoreService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

assert(RunService:IsServer(), "LoadoutService solo funciona en el servidor")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local AbilitiesConfig = require(Shared:WaitForChild("Modules"):WaitForChild("AbilitiesConfig"))
local LoadoutRemote = Shared:WaitForChild("Remotes"):WaitForChild("LoadoutRemote") :: RemoteFunction

type SaveData = {
	Loadout: { [string]: string },
	Settings: { [string]: boolean },
}

local STORE_NAME = "PlayerData_v1"
local SETTINGS = { "Music", "Sfx" }

local LoadoutService = {}

local store: DataStore? = nil
local storeWarned = false
local data: { [Player]: SaveData } = {}
local dirty: { [Player]: boolean } = {}
local started = false

local function getStore(): DataStore?
	if store then
		return store
	end
	local ok, result = pcall(function()
		return DataStoreService:GetDataStore(STORE_NAME)
	end)
	if ok then
		store = result
		return result
	end
	if not storeWarned then
		storeWarned = true
		warn("[LoadoutService] Sin DataStore (en Studio: Game Settings > Security > Enable Studio Access to API Services). Las habilidades no se guardarán.")
	end
	return nil
end

local function defaultData(): SaveData
	local loadout = {}
	for slot, slotConfig in AbilitiesConfig.Slots do
		loadout[slot] = slotConfig.Default
	end
	return { Loadout = loadout, Settings = { Music = true, Sfx = true } }
end

-- Mezcla lo guardado con los valores por defecto y descarta habilidades que ya no existen.
local function sanitize(saved: any): SaveData
	local result = defaultData()
	if type(saved) ~= "table" then
		return result
	end
	if type(saved.Loadout) == "table" then
		for slot in AbilitiesConfig.Slots do
			local id = saved.Loadout[slot]
			local ability = type(id) == "string" and AbilitiesConfig.Abilities[id]
			if ability and ability.Category == slot then
				result.Loadout[slot] = id
			end
		end
	end
	if type(saved.Settings) == "table" then
		for _, key in SETTINGS do
			if type(saved.Settings[key]) == "boolean" then
				result.Settings[key] = saved.Settings[key]
			end
		end
	end
	return result
end

local function publish(player: Player, saveData: SaveData)
	for slot, id in saveData.Loadout do
		player:SetAttribute(AbilitiesConfig.AttributeFor(slot), id)
	end
	for key, value in saveData.Settings do
		player:SetAttribute("Setting_" .. key, value)
	end
end

local function load(player: Player)
	local saveData = defaultData()
	data[player] = saveData
	publish(player, saveData)
	local dataStore = getStore()
	if not dataStore then
		return
	end
	local ok, saved = pcall(function()
		return dataStore:GetAsync("u_" .. player.UserId)
	end)
	if not ok then
		if not storeWarned then
			storeWarned = true
			warn("[LoadoutService] No se pudo leer el DataStore: " .. tostring(saved))
		end
		return
	end
	if player.Parent ~= Players or data[player] ~= saveData then
		return
	end
	-- Si cambió algo mientras cargaba, gana lo que eligió el jugador
	if not dirty[player] then
		saveData = sanitize(saved)
		data[player] = saveData
		publish(player, saveData)
	end
end

local function save(player: Player)
	local saveData = data[player]
	local dataStore = getStore()
	if not saveData or not dirty[player] or not dataStore then
		return
	end
	dirty[player] = nil
	local ok, err = pcall(function()
		dataStore:SetAsync("u_" .. player.UserId, saveData)
	end)
	if not ok then
		warn("[LoadoutService] No se pudo guardar: " .. tostring(err))
	end
end

local function equip(player: Player, slot: unknown, abilityId: unknown): (boolean, string?)
	local saveData = data[player]
	if not saveData or type(slot) ~= "string" or type(abilityId) ~= "string" then
		return false, "Datos no válidos"
	end
	local ability = AbilitiesConfig.Abilities[abilityId]
	if not AbilitiesConfig.Slots[slot] or not ability or ability.Category ~= slot then
		return false, "Esa habilidad no es de este inventario"
	end
	if not AbilitiesConfig.CanChangeLoadout(player) then
		return false, "Solo puedes cambiar tus habilidades en el lobby"
	end
	saveData.Loadout[slot] = abilityId
	dirty[player] = true
	player:SetAttribute(AbilitiesConfig.AttributeFor(slot), abilityId)
	return true, nil
end

local function setSetting(player: Player, key: unknown, value: unknown): boolean
	local saveData = data[player]
	if not saveData or type(key) ~= "string" or type(value) ~= "boolean" or not table.find(SETTINGS, key) then
		return false
	end
	saveData.Settings[key] = value
	dirty[player] = true
	player:SetAttribute("Setting_" .. key, value)
	return true
end

function LoadoutService.Start()
	if started then
		return
	end
	started = true

	LoadoutRemote.OnServerInvoke = function(player: Player, action: unknown, a: unknown, b: unknown): (boolean, string?)
		if action == "Equip" then
			return equip(player, a, b)
		elseif action == "Setting" then
			return setSetting(player, a, b), nil
		end
		return false, "Acción desconocida"
	end

	Players.PlayerAdded:Connect(load)
	for _, player in Players:GetPlayers() do
		task.spawn(load, player)
	end
	Players.PlayerRemoving:Connect(function(player)
		save(player)
		data[player] = nil
		dirty[player] = nil
	end)
	game:BindToClose(function()
		for _, player in Players:GetPlayers() do
			task.spawn(save, player)
		end
		task.wait(2)
	end)
end

return LoadoutService
