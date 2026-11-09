--!strict
--[[
	DataService
	Tipo: ModuleScript (servidor)
	Ruta: ServerScriptService > Server > Modules > DataService

	Datos guardados de cada jugador (DataStore "PlayerData_v1"; los datos antiguos se
	convierten solos). Es el único que lee y escribe el DataStore.

	  Coins · Wins · Stats · Owned (Abilities, Skins, Emotes, Weapons) · Loadout
	  (Survivor/Blind) · Weapon · Skin · EmoteSlots · Settings · Boost (multiplicador de
	  monedas temporal) · Receipts (compras ya entregadas) · DailyBought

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

assert(RunService:IsServer(), "DataService solo funciona en el servidor")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local SharedModules = Shared:WaitForChild("Modules")
local AbilitiesConfig = require(SharedModules:WaitForChild("AbilitiesConfig"))
local WeaponsConfig = require(SharedModules:WaitForChild("WeaponsConfig"))
local SkinsConfig = require(SharedModules:WaitForChild("SkinsConfig"))
local EmotesConfig = require(SharedModules:WaitForChild("EmotesConfig"))
local ShopConfig = require(SharedModules:WaitForChild("ShopConfig"))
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
	Settings: { [string]: boolean },
	Boost: { Multiplier: number, Until: number },
	Receipts: { [string]: number },
	DailyBought: { Day: number, Items: { [string]: boolean } },
	StudioPasses: { [string]: boolean },
}

type ReceiptHandler = (player: Player, productKey: string, receipt: any) -> boolean

local STORE_NAME = "PlayerData_v1"
local VERSION = 2
local AUTOSAVE_INTERVAL = 90
local MAX_RECEIPTS = 60
local KINDS = { "Abilities", "Skins", "Emotes", "Weapons" }
local SETTINGS = { "Music", "Sfx" }

local DataService = {}
DataService.Changed = Instance.new("BindableEvent") -- (player, profile)

local store: DataStore? = nil
local storeWarned = false
local profiles: { [Player]: Profile } = {}
local loaded: { [Player]: boolean } = {}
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
		Settings = { Music = true, Sfx = true },
		Boost = { Multiplier = 1, Until = 0 },
		Receipts = {},
		DailyBought = { Day = 0, Items = {} },
		StudioPasses = {},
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
			if #clean > 0 then
				-- Completa con las de serie si quedaron huecos tras la conversión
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
		for _, settingKey in SETTINGS do
			if type(saved.Settings[settingKey]) == "boolean" then
				profile.Settings[settingKey] = saved.Settings[settingKey]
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
	if pass.Id == 0 then
		local profile = profiles[player]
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

-- Activa un pase en la caché (tras comprarlo) o, en Studio con Id = 0, lo simula.
function DataService.GrantPass(player: Player, passKey: string)
	local cache = passCache[player]
	local profile = profiles[player]
	if not cache or not profile then
		return
	end
	cache[passKey] = true
	if ShopConfig.Gamepasses[passKey] and ShopConfig.Gamepasses[passKey].Id == 0 and RunService:IsStudio() then
		profile.StudioPasses[passKey] = true
	end
	DataService.ApplyPassPerks(player)
	DataService.MarkDirty(player)
end

-- Lo que dan los pases: emotes del pack y la skin VIP
function DataService.ApplyPassPerks(player: Player)
	local profile = profiles[player]
	if not profile then
		return
	end
	if DataService.HasPass(player, "EmotePack") then
		for id, emote in EmotesConfig.Emotes do
			if emote.Pack == "EmotePack" then
				profile.Owned.Emotes[id] = true
			end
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
function DataService.GetCoinMultiplier(player: Player): number
	local profile = profiles[player]
	local multiplier = 1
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
local function save(player: Player, force: boolean?): boolean
	local profile = profiles[player]
	local dataStore = getStore()
	if not profile or not dataStore or not loaded[player] then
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
		local ok, saved = pcall(function()
			return dataStore:GetAsync(key(player))
		end)
		if not ok then
			warn("[DataService] No se pudo leer el DataStore: " .. tostring(saved))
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
				DataService.Notify(player, "Toast", { Text = ("¡Pase %s activado!"):format(pass.Name), Icon = pass.Icon })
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
		dirty[player] = nil
		passCache[player] = nil
	end)
	game:BindToClose(function()
		for _, player in Players:GetPlayers() do
			task.spawn(save, player)
		end
		task.wait(3)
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
