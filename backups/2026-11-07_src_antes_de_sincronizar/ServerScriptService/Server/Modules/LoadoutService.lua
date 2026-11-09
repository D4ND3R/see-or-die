--!strict
--[[
	LoadoutService
	Tipo: ModuleScript (servidor)
	Ruta: ServerScriptService > Server > Modules > LoadoutService

	Qué lleva equipado cada jugador (los datos los guarda DataService). Solo se puede
	equipar lo que se tiene, y las habilidades y el arma solo se cambian en el lobby.

	LoadoutRemote (RemoteFunction) -> (ok, motivo?)
	  ("SetAbilities", "Survivor" | "Blind", { ids... })   orden = teclas Q, R, T
	  ("EquipWeapon", weaponId)
	  ("EquipSkin", skinId)
	  ("SetEmoteSlot", índice, emoteId | false)
	  ("Setting", clave de SettingsConfig, valor)
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SettingsFolder = game:GetService("ReplicatedStorage"):WaitForChild("Settings")

assert(RunService:IsServer(), "LoadoutService solo funciona en el servidor")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local AbilitiesConfig = require(SettingsFolder:WaitForChild("AbilitiesConfig"))
local WeaponsConfig = require(SettingsFolder:WaitForChild("WeaponsConfig"))
local SkinsConfig = require(SettingsFolder:WaitForChild("SkinsConfig"))
local EmotesConfig = require(SettingsFolder:WaitForChild("EmotesConfig"))
local SettingsConfig = require(SettingsFolder:WaitForChild("PlayerSettingsConfig"))
local DataService = require(script.Parent:WaitForChild("DataService"))
local AntiCheatService = require(script.Parent:WaitForChild("AntiCheatService"))
local LoadoutRemote = Shared:WaitForChild("Remotes"):WaitForChild("LoadoutRemote") :: RemoteFunction

local LOBBY_ONLY = "You can only change it in the lobby"

local LoadoutService = {}
local started = false

-- Habilidades activas del jugador ahora mismo (para AbilityService)
function LoadoutService.GetActiveAbilities(player: Player): { string }
	local profile = DataService.Get(player)
	return AbilitiesConfig.GetActive(player, profile and profile.Loadout, DataService.HasPass(player, "ThreeAbilities"))
end

function LoadoutService.GetWeapon(player: Player): string
	local profile = DataService.Get(player)
	local weapon = profile and profile.Weapon
	return if weapon and WeaponsConfig[weapon] then weapon else "Espada"
end

function LoadoutService.GetSkin(player: Player): string
	local profile = DataService.Get(player)
	local skin = profile and profile.Skin
	return if skin and SkinsConfig[skin] then skin else "Default"
end

local function setAbilities(player: Player, slot: unknown, list: unknown): (boolean, string?)
	local profile = DataService.Get(player)
	if not profile or type(slot) ~= "string" or not AbilitiesConfig.Slots[slot] or type(list) ~= "table" then
		return false, "Invalid data"
	end
	if not AbilitiesConfig.CanChangeLoadout(player) then
		return false, LOBBY_ONLY
	end
	local max = AbilitiesConfig.MaxFor(DataService.HasPass(player, "ThreeAbilities"))
	local clean: { string } = {}
	for _, id in list :: { any } do
		if type(id) ~= "string" then
			return false, "Invalid data"
		end
		local ability = AbilitiesConfig.Abilities[id]
		if not ability or ability.Category ~= slot then
			return false, "That ability doesn't belong to this inventory"
		end
		if not DataService.Owns(player, "Abilities", id) then
			return false, "You don't own that ability"
		end
		if table.find(clean, id) then
			continue
		end
		table.insert(clean, id)
	end
	if #clean == 0 then
		return false, "Bring at least one ability"
	end
	if #clean > max then
		return false, ("You can only bring %d (the 3 Abilities pass gives one more)"):format(max)
	end
	profile.Loadout[slot] = clean
	DataService.MarkDirty(player)
	return true, nil
end

local function equipWeapon(player: Player, weaponId: unknown): (boolean, string?)
	local profile = DataService.Get(player)
	if not profile or type(weaponId) ~= "string" or not WeaponsConfig[weaponId] then
		return false, "Invalid data"
	end
	if not DataService.Owns(player, "Weapons", weaponId) then
		return false, "You don't own that weapon"
	end
	if not AbilitiesConfig.CanChangeLoadout(player) then
		return false, LOBBY_ONLY
	end
	profile.Weapon = weaponId
	DataService.MarkDirty(player)
	return true, nil
end

local function equipSkin(player: Player, skinId: unknown): (boolean, string?)
	local profile = DataService.Get(player)
	if not profile or type(skinId) ~= "string" or not SkinsConfig[skinId] then
		return false, "Invalid data"
	end
	if not DataService.Owns(player, "Skins", skinId) then
		return false, "You don't own that skin"
	end
	profile.Skin = skinId
	DataService.MarkDirty(player)
	return true, nil
end

local function setEmoteSlot(player: Player, index: unknown, emoteId: unknown): (boolean, string?)
	local profile = DataService.Get(player)
	if not profile or type(index) ~= "number" or index % 1 ~= 0 then
		return false, "Invalid data"
	end
	local slots = EmotesConfig.SlotsFor(DataService.HasPass(player, "DoubleEmotes"))
	if index < 1 or index > slots then
		return false, "That slot needs the Double emote capacity pass"
	end
	if emoteId == false then
		profile.EmoteSlots[tostring(index)] = nil
	else
		if type(emoteId) ~= "string" or not EmotesConfig.Emotes[emoteId] then
			return false, "Invalid data"
		end
		if not DataService.Owns(player, "Emotes", emoteId) then
			return false, "You don't own that emote"
		end
		-- Un emote solo ocupa un hueco: si ya estaba en otro, se mueve
		for slotKey, id in profile.EmoteSlots do
			if id == emoteId then
				profile.EmoteSlots[slotKey] = nil
			end
		end
		profile.EmoteSlots[tostring(index)] = emoteId
	end
	DataService.MarkDirty(player)
	return true, nil
end

local function setSetting(player: Player, settingKey: unknown, value: unknown): (boolean, string?)
	local profile = DataService.Get(player)
	local clean = if type(settingKey) == "string" then SettingsConfig.Sanitize(settingKey, value) else nil
	if not profile or clean == nil then
		return false, "Invalid data"
	end
	profile.Settings[settingKey :: string] = clean
	DataService.MarkDirty(player)
	return true, nil
end

function LoadoutService.Start()
	if started then
		return
	end
	started = true

	LoadoutRemote.OnServerInvoke = function(player: Player, action: unknown, a: unknown, b: unknown): (boolean, string?)
		if not AntiCheatService.Throttle(player, "LoadoutRemote") then
			return false, "Slow down"
		end
		if not DataService.IsLoaded(player) then
			return false, "Your data is still loading"
		end
		if action == "SetAbilities" then
			return setAbilities(player, a, b)
		elseif action == "EquipWeapon" then
			return equipWeapon(player, a)
		elseif action == "EquipSkin" then
			return equipSkin(player, a)
		elseif action == "SetEmoteSlot" then
			return setEmoteSlot(player, a, b)
		elseif action == "Setting" then
			return setSetting(player, a, b)
		end
		return false, "Unknown action"
	end
end

return LoadoutService
