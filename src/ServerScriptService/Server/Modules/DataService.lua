--!strict
--[[
	DataService
	Tipo: ModuleScript (servidor)
	Ruta: ServerScriptService > Server > Modules > DataService

	Datos guardados de cada jugador (DataStore "PlayerData_v1"; los datos antiguos se
	convierten solos). Es el único que lee y escribe el DataStore.

	  Coins · Wins · Stats · Owned (Abilities, Skins, Emotes, Weapons) · Loadout
	  (Survivor/Blind) · Weapon · Skin · EmoteSlots · Settings · Boost (multiplicador de
	  monedas temporal) · Receipts (compras ya entregadas) · DailyBought · Rewards
	  (racha diaria, premio de grupo, códigos canjeados, amigos invitados y tutorial;
	  lo gestiona RewardService)

	Lo que ve cada cliente:
	  · Solo su propio perfil, por DataRemote ("Profile", copia) → DataController. Las
	    monedas no se publican a nadie más.
	  · Atributos públicos del jugador: "Wins" (lista de jugadores) y "VIP".

	Pases: HasPass(player, clave de ShopConfig.Gamepasses). Con Id = 0 (aún sin crear) en
	Studio se pueden "comprar" para probar (se guardan en StudioPasses, solo en Studio).

	Compras con Robux: MarketplaceService.ProcessReceipt vive aquí porque hay que guardar
	antes de confirmar la compra. ShopService registra con SetReceiptHandler qué se entrega.
]]

local Players = game:GetService("Players")
local DataStoreService = game:GetService("DataStoreService")
local MarketplaceService = game:GetService("MarketplaceService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SettingsFolder = game:GetService("ReplicatedStorage"):WaitForChild("Settings")

assert(RunService:IsServer(), "DataService solo funciona en el servidor")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local AbilitiesConfig = require(SettingsFolder:WaitForChild("AbilitiesConfig"))
local WeaponsConfig = require(SettingsFolder:WaitForChild("WeaponsConfig"))
local SkinsConfig = require(SettingsFolder:WaitForChild("SkinsConfig"))
local EmotesConfig = require(SettingsFolder:WaitForChild("EmotesConfig"))
local ShopConfig = require(SettingsFolder:WaitForChild("ShopConfig"))
local SettingsConfig = require(SettingsFolder:WaitForChild("PlayerSettingsConfig"))
local DataRemote = Shared:WaitForChild("Remotes"):WaitForChild("DataRemote") :: RemoteEvent

export type Profile = {
	Version: number,
	Coins: number,
	Wins: number,
	Stats: { [string]: number },
	Owned: { [string]: { [string]: boolean } },
	Loadout: { [string]: { string } },
	Weapon: string,
	Skin: string,
	EmoteSlots: { [string]: string },
	Settings: { [string]: any }, -- SettingsConfig (números y sí/no)
	Boost: { Multiplier: number, Until: number },
	Receipts: { [string]: number },
	DailyBought: { Day: number, Items: { [string]: boolean } },
	StudioPasses: { [string]: boolean },
	-- Pases dados por comando de admin (o ya comprados): se guardan para no perderlos al salir
	GrantedPasses: { [string]: boolean },
	Rewards: Rewards,
}

-- Tutorial: "" = aún no se le ha preguntado, "declined" = dijo que no, "done" = terminado
export type Rewards = {
	Daily: { Streak: number, LastDay: number, RestoreUntil: number? }, -- RestoreUntil: hora (unix) en que caduca salvar la racha rota
	Group: boolean,
	Codes: { [string]: boolean },
	Invites: { Count: number },
	Tutorial: string,
}

type ReceiptHandler = (player: Player, productKey: string, receipt: any) -> boolean

local STORE_NAME = "PlayerData_v1"
local VERSION = 2
local AUTOSAVE_INTERVAL = 90
local MAX_RECEIPTS = 60
local LOAD_ATTEMPTS = 4
local KINDS = { "Abilities", "Skins", "Emotes", "Weapons" }

local DataService = {}
DataService.Changed = Instance.new("BindableEvent") -- (player, profile)

local store: DataStore? = nil
local storeWarned = false
local profiles: { [Player]: Profile } = {}
local loaded: { [Player]: boolean } = {}
-- No se pudieron leer sus datos guardados: se juega con un perfil nuevo pero NO se guarda
-- (si no, se borraría su progreso real)
local readOnly: { [Player]: boolean } = {}
local dirty: { [Player]: boolean } = {}
local passCache: { [Player]: { [string]: boolean } } = {}
local receiptHandler: ReceiptHandler? = nil
local started = false

--------------------------------------------------------------------------------
-- DataStore
--------------------------------------------------------------------------------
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
		warn("[DataService] Sin DataStore (en Studio: Game Settings > Security > Enable Studio Access to API Services). Los datos no se guardarán.")
	end
	return nil
end

local function key(player: Player): string
	return "u_" .. player.UserId
end

--------------------------------------------------------------------------------
-- Perfil por defecto y conversión de datos antiguos
--------------------------------------------------------------------------------
local function starterOwned(): { [string]: { [string]: boolean } }
	local owned = { Abilities = {}, Skins = {}, Emotes = {}, Weapons = {} }
	for _, slot in AbilitiesConfig.Slots do
		for _, id in slot.StarterOwned do
			owned.Abilities[id] = true
		end
	end
	for id, skin in SkinsConfig do
		if skin.StarterOwned then
			owned.Skins[id] = true
		end
	end
	for id, emote in EmotesConfig.Emotes do
		if emote.StarterOwned then
			owned.Emotes[id] = true
		end
	end
	for id, weapon in WeaponsConfig do
		if weapon.StarterOwned then
			owned.Weapons[id] = true
		end
	end
	return owned
end

local function defaultProfile(): Profile
	local emoteSlots = {}
	local index = 0
	for _, id in { "Wave", "Point", "Laugh", "Cheer" } do
		index += 1
		emoteSlots[tostring(index)] = id
	end
	return {
		Version = VERSION,
		Coins = ShopConfig.Economy.StartingCoins,
		Wins = 0,
		Stats = { Kills = 0, Deaths = 0, Rounds = 0, CoinsEarned = 0 },
		Owned = starterOwned(),
		Loadout = {
			Survivor = table.clone(AbilitiesConfig.Slots.Survivor.Default),
			Blind = table.clone(AbilitiesConfig.Slots.Blind.Default),
		},
		Weapon = "Espada",
		Skin = "Default",
		EmoteSlots = emoteSlots,
		Settings = SettingsConfig.Defaults(),
		Boost = { Multiplier = 1, Until = 0 },
		Receipts = {},
		DailyBought = { Day = 0, Items = {} },
		StudioPasses = {},
		GrantedPasses = {},
		Rewards = {
			Daily = { Streak = 0, LastDay = -1 },
			Group = false,
			Codes = {},
			Invites = { Count = 0 },
			Tutorial = "",
		},
	}
end

local function number(value: any, default: number): number
	return if type(value) == "number" and value == value then value else default
end

-- Mezcla lo guardado con los valores por defecto y descarta lo que ya no existe.
local function sanitize(saved: any): Profile
	local profile = defaultProfile()
	if type(saved) ~= "table" then
		return profile
	end
	profile.Coins = math.max(0, math.floor(number(saved.Coins, profile.Coins)))
	profile.Wins = math.max(0, math.floor(number(saved.Wins, 0)))
	if type(saved.Stats) == "table" then
		for statKey, value in saved.Stats do
			if type(statKey) == "string" and type(value) == "number" then
				profile.Stats[statKey] = value
			end
		end
	end
	local catalogs = {
		Abilities = AbilitiesConfig.Abilities,
		Skins = SkinsConfig,
		Emotes = EmotesConfig.Emotes,
		Weapons = WeaponsConfig,
	}
	if type(saved.Owned) == "table" then
		for _, kind in KINDS do
			local list = saved.Owned[kind]
			if type(list) == "table" then
				for id, value in list do
					if value == true and (catalogs :: any)[kind][id] then
						profile.Owned[kind][id] = true
					end
				end
			end
		end
	end
	-- Loadout: v2 = listas; v1 = una habilidad por inventario (se respeta y se regala)
	if type(saved.Loadout) == "table" then
		for slot in AbilitiesConfig.Slots do
			local value = saved.Loadout[slot]
			local list: { string } = {}
			if type(value) == "string" then
				list = { value }
			elseif type(value) == "table" then
				list = value
			end
			local clean: { string } = {}
			for _, id in list do
				local ability = type(id) == "string" and AbilitiesConfig.Abilities[id]
				if ability and ability.Category == slot and not table.find(clean, id) then
					if saved.Version == nil then
						profile.Owned.Abilities[id] = true -- lo tenía equipado en la versión anterior
					end
					if profile.Owned.Abilities[id] and #clean < AbilitiesConfig.MaxEquippedWithPass then
						table.insert(clean, id)
					end
				end
			end
			if saved.Version ~= nil and value ~= nil then
				-- v2: se respeta tal cual, también vacío (se pueden quitar todas)
				profile.Loadout[slot] = clean
			elseif #clean > 0 then
				-- v1: completa con las de serie si quedaron huecos tras la conversión
				for _, id in AbilitiesConfig.Slots[slot].Default do
					if #clean >= AbilitiesConfig.MaxEquipped then
						break
					end
					if not table.find(clean, id) and profile.Owned.Abilities[id] then
						table.insert(clean, id)
					end
				end
				profile.Loadout[slot] = clean
			end
		end
	end
	if type(saved.Weapon) == "string" and profile.Owned.Weapons[saved.Weapon] then
		profile.Weapon = saved.Weapon
	end
	if type(saved.Skin) == "string" and profile.Owned.Skins[saved.Skin] then
		profile.Skin = saved.Skin
	end
	if type(saved.EmoteSlots) == "table" then
		local slots = {}
		for slotKey, id in saved.EmoteSlots do
			local index = tonumber(slotKey)
			if index and index >= 1 and index <= EmotesConfig.SlotsFor(true) and type(id) == "string" and profile.Owned.Emotes[id] then
				slots[tostring(index)] = id
			end
		end
		profile.EmoteSlots = slots
	end
	if type(saved.Settings) == "table" then
		-- Versión anterior: música y sonido eran sí/no
		if saved.Settings.Music == false then
			profile.Settings.MusicVolume = 0
		end
		if saved.Settings.Sfx == false then
			profile.Settings.SfxVolume = 0
		end
		for _, setting in SettingsConfig.List do
			local value = SettingsConfig.Sanitize(setting.Key, saved.Settings[setting.Key])
			if value ~= nil then
				profile.Settings[setting.Key] = value
			end
		end
	end
	if type(saved.Boost) == "table" then
		profile.Boost = {
			Multiplier = math.clamp(number(saved.Boost.Multiplier, 1), 1, 10),
			Until = number(saved.Boost.Until, 0),
		}
	end
	if type(saved.Receipts) == "table" then
		for receiptId, time in saved.Receipts do
			if type(receiptId) == "string" and type(time) == "number" then
				profile.Receipts[receiptId] = time
			end
		end
	end
	if type(saved.DailyBought) == "table" and type(saved.DailyBought.Items) == "table" then
		profile.DailyBought = { Day = number(saved.DailyBought.Day, 0), Items = {} }
		for slotKey, value in saved.DailyBought.Items do
			if type(slotKey) == "string" and value == true then
				profile.DailyBought.Items[slotKey] = true
			end
		end
	end
	if type(saved.Rewards) == "table" then
		local rewards = saved.Rewards
		if type(rewards.Daily) == "table" then
			profile.Rewards.Daily = {
				Streak = math.clamp(math.floor(number(rewards.Daily.Streak, 0)), 0, 1000),
				LastDay = math.floor(number(rewards.Daily.LastDay, -1)),
				RestoreUntil = if type(rewards.Daily.RestoreUntil) == "number" then rewards.Daily.RestoreUntil else nil,
			}
		end
		profile.Rewards.Group = rewards.Group == true
		if type(rewards.Codes) == "table" then
			for code, value in rewards.Codes do
				if type(code) == "string" and value == true then
					profile.Rewards.Codes[code] = true
				end
			end
		end
		if type(rewards.Invites) == "table" then
			profile.Rewards.Invites.Count = math.max(0, math.floor(number(rewards.Invites.Count, 0)))
		end
		if rewards.Tutorial == "declined" or rewards.Tutorial == "done" then
			profile.Rewards.Tutorial = rewards.Tutorial
		end
	end
	if type(saved.GrantedPasses) == "table" then
		for passKey, value in saved.GrantedPasses do
			if type(passKey) == "string" and value == true and ShopConfig.Gamepasses[passKey] then
				profile.GrantedPasses[passKey] = true
			end
		end
	end
	if RunService:IsStudio() and type(saved.StudioPasses) == "table" then
		for passKey, value in saved.StudioPasses do
			if type(passKey) == "string" and value == true then
				profile.StudioPasses[passKey] = true
			end
		end
	end
	return profile
end

--------------------------------------------------------------------------------
-- Pases
--------------------------------------------------------------------------------
local function refreshPass(player: Player, passKey: string)
	local pass = ShopConfig.Gamepasses[passKey]
	local cache = passCache[player]
	if not pass or not cache then
		return
	end
	local profile = profiles[player]
	-- Dado por comando o ya comprado y guardado: no depende de la consulta a Roblox
	if profile and profile.GrantedPasses[passKey] == true then
		cache[passKey] = true
		return
	end
	if pass.Id == 0 then
		cache[passKey] = RunService:IsStudio() and profile ~= nil and profile.StudioPasses[passKey] == true
		return
	end
	local ok, owns = pcall(function()
		return MarketplaceService:UserOwnsGamePassAsync(player.UserId, pass.Id)
	end)
	if ok then
		cache[passKey] = owns == true
	end
end

function DataService.HasPass(player: Player, passKey: string): boolean
	local cache = passCache[player]
	return cache ~= nil and cache[passKey] == true
end

-- Se define más abajo (guardar en el DataStore)
local save: (Player, boolean?) -> boolean

-- Activa un pase (tras comprarlo o por comando de admin), lo guarda en el perfil y lo
-- graba al momento. Devuelve false si los datos del jugador aún no se cargaron o no se
-- pueden guardar (así el pase no se pierde sin avisar).
function DataService.GrantPass(player: Player, passKey: string): boolean
	local cache = passCache[player]
	local profile = profiles[player]
	if not cache or not profile or not ShopConfig.Gamepasses[passKey] then
		return false
	end
	if not loaded[player] then
		-- Aún cargando: se da cuando termine, sobre el perfil ya leído
		task.spawn(function()
			local deadline = os.clock() + 60
			while player.Parent == Players and not loaded[player] and os.clock() < deadline do
				task.wait(0.5)
			end
			if loaded[player] then
				DataService.GrantPass(player, passKey)
			end
		end)
		return false
	end
	cache[passKey] = true
	profile.GrantedPasses[passKey] = true
	if ShopConfig.Gamepasses[passKey] and ShopConfig.Gamepasses[passKey].Id == 0 and RunService:IsStudio() then
		profile.StudioPasses[passKey] = true
	end
	DataService.ApplyPassPerks(player)
	DataService.MarkDirty(player)
	if readOnly[player] then
		return false
	end
	task.spawn(save, player, true)
	return true
end

-- Quita un pase dado por comando (los comprados de verdad se mantienen: Roblox dice que
-- lo tienen). Devuelve true si lo tenía guardado.
function DataService.RevokePass(player: Player, passKey: string): boolean
	local profile = profiles[player]
	if not profile or not profile.GrantedPasses[passKey] then
		return false
	end
	profile.GrantedPasses[passKey] = nil
	profile.StudioPasses[passKey] = nil
	refreshPass(player, passKey)
	DataService.ApplyPassPerks(player)
	DataService.MarkDirty(player)
	task.spawn(save, player, true)
	return true
end

-- Lo que dan los pases: emotes del pack y la skin VIP
function DataService.ApplyPassPerks(player: Player)
	local profile = profiles[player]
	if not profile then
		return
	end
	-- Cada pack de emotes (EmotePack, EmotePack2, EmotePack3...) da los emotes con su clave
	for id, emote in EmotesConfig.Emotes do
		if emote.Pack and DataService.HasPass(player, emote.Pack) then
			profile.Owned.Emotes[id] = true
		end
	end
	if DataService.HasPass(player, "VIP") then
		for id, skin in SkinsConfig do
			if skin.Exclusive == "VIP" then
				profile.Owned.Skins[id] = true
			end
		end
	end
	player:SetAttribute("VIP", DataService.HasPass(player, "VIP"))
end

--------------------------------------------------------------------------------
-- Publicación
--------------------------------------------------------------------------------
local function snapshot(player: Player, profile: Profile): { [string]: any }
	local passes = {}
	for passKey in ShopConfig.Gamepasses do
		passes[passKey] = DataService.HasPass(player, passKey)
	end
	local emoteSlots = {}
	for index = 1, EmotesConfig.SlotsFor(true) do
		emoteSlots[index] = profile.EmoteSlots[tostring(index)] or false
	end
	return {
		Loaded = loaded[player] == true,
		Coins = profile.Coins,
		Wins = profile.Wins,
		Stats = table.clone(profile.Stats),
		Owned = {
			Abilities = table.clone(profile.Owned.Abilities),
			Skins = table.clone(profile.Owned.Skins),
			Emotes = table.clone(profile.Owned.Emotes),
			Weapons = table.clone(profile.Owned.Weapons),
		},
		Loadout = {
			Survivor = table.clone(profile.Loadout.Survivor),
			Blind = table.clone(profile.Loadout.Blind),
		},
		Weapon = profile.Weapon,
		Skin = profile.Skin,
		EmoteSlots = emoteSlots,
		Settings = table.clone(profile.Settings),
		Boost = { Multiplier = profile.Boost.Multiplier, Until = profile.Boost.Until },
		Passes = passes,
		DailyBought = { Day = profile.DailyBought.Day, Items = table.clone(profile.DailyBought.Items) },
		Rewards = {
			Daily = table.clone(profile.Rewards.Daily),
			Group = profile.Rewards.Group,
			Codes = table.clone(profile.Rewards.Codes),
			Invites = table.clone(profile.Rewards.Invites),
			Tutorial = profile.Rewards.Tutorial,
		},
	}
end

function DataService.Publish(player: Player)
	local profile = profiles[player]
	if not profile or player.Parent ~= Players then
		return
	end
	player:SetAttribute("Wins", profile.Wins)
	for settingKey, value in profile.Settings do
		player:SetAttribute("Setting_" .. settingKey, value)
	end
	DataRemote:FireClient(player, "Profile", snapshot(player, profile))
	DataService.Changed:Fire(player, profile)
end

function DataService.MarkDirty(player: Player)
	if profiles[player] then
		dirty[player] = true
		DataService.Publish(player)
	end
end

--------------------------------------------------------------------------------
-- API
--------------------------------------------------------------------------------
function DataService.Get(player: Player): Profile?
	return profiles[player]
end

function DataService.IsLoaded(player: Player): boolean
	return loaded[player] == true
end

function DataService.Owns(player: Player, kind: string, id: string): boolean
	local profile = profiles[player]
	local list = profile and profile.Owned[kind]
	return list ~= nil and list[id] == true
end

function DataService.Grant(player: Player, kind: string, id: string): boolean
	local profile = profiles[player]
	local list = profile and profile.Owned[kind]
	if not list or list[id] then
		return false
	end
	list[id] = true
	DataService.MarkDirty(player)
	return true
end

function DataService.AddCoins(player: Player, amount: number, countAsEarned: boolean?)
	local profile = profiles[player]
	if not profile or amount == 0 then
		return
	end
	profile.Coins = math.max(0, profile.Coins + math.floor(amount))
	if countAsEarned and amount > 0 then
		profile.Stats.CoinsEarned = (profile.Stats.CoinsEarned or 0) + math.floor(amount)
	end
	DataService.MarkDirty(player)
end

function DataService.SpendCoins(player: Player, amount: number): boolean
	local profile = profiles[player]
	if not profile or amount < 0 or profile.Coins < amount then
		return false
	end
	profile.Coins -= math.floor(amount)
	DataService.MarkDirty(player)
	return true
end

function DataService.AddStat(player: Player, stat: string, amount: number)
	local profile = profiles[player]
	if profile then
		profile.Stats[stat] = (profile.Stats[stat] or 0) + amount
		dirty[player] = true
	end
end

function DataService.AddWin(player: Player)
	local profile = profiles[player]
	if profile then
		profile.Wins += 1
		DataService.MarkDirty(player)
	end
end

-- Multiplicador total de monedas: VIP, pase Monedas x2 y multiplicador temporal.
-- Multiplicador global de monedas (GlobalEventsService, comando globalcoinmultiplier):
-- para todos los jugadores de todos los servidores hasta EndsAt (os.time)
local globalCoinMultiplier = 1
local globalCoinMultiplierEndsAt = 0

function DataService.SetGlobalCoinMultiplier(multiplier: number, endsAt: number)
	globalCoinMultiplier = multiplier
	globalCoinMultiplierEndsAt = endsAt
end

function DataService.GetCoinMultiplier(player: Player): number
	local profile = profiles[player]
	local multiplier = 1
	if globalCoinMultiplierEndsAt > os.time() then
		multiplier *= globalCoinMultiplier
	end
	if DataService.HasPass(player, "VIP") then
		multiplier *= ShopConfig.Economy.VipMultiplier
	end
	if DataService.HasPass(player, "DoubleCoins") then
		multiplier *= ShopConfig.Economy.DoubleCoinsMultiplier
	end
	if profile and profile.Boost.Until > os.time() then
		multiplier *= profile.Boost.Multiplier
	end
	return multiplier
end

-- Multiplicador temporal comprado: se suma al tiempo que quede si es el mismo valor.
function DataService.AddBoost(player: Player, multiplier: number, minutes: number)
	local profile = profiles[player]
	if not profile then
		return
	end
	local now = os.time()
	if profile.Boost.Until > now and profile.Boost.Multiplier == multiplier then
		profile.Boost.Until += minutes * 60
	else
		profile.Boost = { Multiplier = multiplier, Until = now + minutes * 60 }
	end
	DataService.MarkDirty(player)
end

function DataService.SetReceiptHandler(handler: ReceiptHandler)
	receiptHandler = handler
end

-- Mensaje para la interfaz del jugador (avisos de compras, premios...)
function DataService.Notify(player: Player, kind: string, payload: any)
	DataRemote:FireClient(player, kind, payload)
end

--------------------------------------------------------------------------------
-- Carga y guardado
--------------------------------------------------------------------------------
save = function(player: Player, force: boolean?): boolean
	local profile = profiles[player]
	local dataStore = getStore()
	if not profile or not dataStore or not loaded[player] or readOnly[player] then
		return false
	end
	if not dirty[player] and not force then
		return true
	end
	dirty[player] = nil
	local ok, err = pcall(function()
		dataStore:SetAsync(key(player), profile, { player.UserId })
	end)
	if not ok then
		dirty[player] = true
		warn("[DataService] No se pudo guardar: " .. tostring(err))
	end
	return ok
end

local function load(player: Player)
	local profile = defaultProfile()
	profiles[player] = profile
	passCache[player] = {}
	local dataStore = getStore()
	if dataStore then
		-- Varios intentos: si el DataStore falla un momento no se pierde nada
		local ok, saved = false, nil
		for attempt = 1, LOAD_ATTEMPTS do
			ok, saved = pcall(function()
				return dataStore:GetAsync(key(player))
			end)
			if ok or player.Parent ~= Players then
				break
			end
			warn(("[DataService] No se pudo leer el DataStore (intento %d): %s"):format(attempt, tostring(saved)))
			task.wait(attempt * 1.5)
		end
		if not ok then
			readOnly[player] = true
			if not RunService:IsStudio() then
				task.delay(8, function()
					if player.Parent == Players then
						DataService.Notify(player, "Toast", { Text = "Your data couldn't be loaded: this session won't be saved.", Icon = "IconWarning" })
					end
				end)
			end
		elseif player.Parent == Players and profiles[player] == profile then
			profile = sanitize(saved)
			profiles[player] = profile
		end
	end
	if player.Parent ~= Players then
		profiles[player] = nil
		passCache[player] = nil
		return
	end
	for passKey in ShopConfig.Gamepasses do
		refreshPass(player, passKey)
	end
	-- Sin el pase 3 Habilidades solo se llevan 2 de cada tipo (p. ej. si se probó el pase
	-- simulado en Studio y luego se juega en el juego publicado)
	if not DataService.HasPass(player, "ThreeAbilities") then
		for _, list in profile.Loadout do
			while #list > AbilitiesConfig.MaxEquipped do
				table.remove(list)
				dirty[player] = true
			end
		end
	end
	loaded[player] = true
	DataService.ApplyPassPerks(player)
	DataService.Publish(player)
end

local function processReceipt(receipt: any): Enum.ProductPurchaseDecision
	local player = Players:GetPlayerByUserId(receipt.PlayerId)
	local profile = player and profiles[player]
	if not player or not profile or not loaded[player] then
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end
	local receiptId = tostring(receipt.PurchaseId)
	if profile.Receipts[receiptId] then
		return Enum.ProductPurchaseDecision.PurchaseGranted
	end
	local productKey: string? = nil
	for productName, product in ShopConfig.Products do
		if product.Id ~= 0 and product.Id == receipt.ProductId then
			productKey = productName
			break
		end
	end
	if not productKey or not receiptHandler then
		warn(("[DataService] Compra de un producto desconocido: %s"):format(tostring(receipt.ProductId)))
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end
	local okGrant, granted = pcall(receiptHandler, player, productKey, receipt)
	if not okGrant or not granted then
		warn("[DataService] No se pudo entregar la compra: " .. tostring(granted))
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end
	profile.Receipts[receiptId] = os.time()
	-- Solo se recuerdan las últimas compras
	local ids = {}
	for id in profile.Receipts do
		table.insert(ids, id)
	end
	if #ids > MAX_RECEIPTS then
		table.sort(ids, function(a, b)
			return profile.Receipts[a] < profile.Receipts[b]
		end)
		for index = 1, #ids - MAX_RECEIPTS do
			profile.Receipts[ids[index]] = nil
		end
	end
	dirty[player] = true
	if not save(player, true) and getStore() then
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end
	DataService.Publish(player)
	return Enum.ProductPurchaseDecision.PurchaseGranted
end

function DataService.Start()
	if started then
		return
	end
	started = true

	MarketplaceService.ProcessReceipt = processReceipt
	MarketplaceService.PromptGamePassPurchaseFinished:Connect(function(player: Player, passId: number, purchased: boolean)
		if not purchased then
			return
		end
		for passKey, pass in ShopConfig.Gamepasses do
			if pass.Id ~= 0 and pass.Id == passId then
				DataService.GrantPass(player, passKey)
				DataService.Notify(player, "Toast", { Text = ("%s pass activated!"):format(pass.Name), Icon = pass.Icon })
			end
		end
	end)

	DataRemote.OnServerEvent:Connect(function(player: Player, action: unknown)
		if action == "Request" and loaded[player] then
			DataService.Publish(player)
		end
	end)

	Players.PlayerAdded:Connect(load)
	for _, player in Players:GetPlayers() do
		task.spawn(load, player)
	end
	Players.PlayerRemoving:Connect(function(player)
		save(player)
		profiles[player] = nil
		loaded[player] = nil
		readOnly[player] = nil
		dirty[player] = nil
		passCache[player] = nil
	end)
	-- Al cerrar el servidor se guarda a todos y se espera a que terminen (máx. 25 s)
	game:BindToClose(function()
		local pending = 0
		for _, player in Players:GetPlayers() do
			pending += 1
			task.spawn(function()
				save(player)
				pending -= 1
			end)
		end
		local deadline = os.clock() + 25
		while pending > 0 and os.clock() < deadline do
			task.wait(0.1)
		end
	end)

	task.spawn(function()
		while true do
			task.wait(AUTOSAVE_INTERVAL)
			for _, player in Players:GetPlayers() do
				if dirty[player] then
					task.spawn(save, player)
				end
			end
		end
	end)
end

return DataService
