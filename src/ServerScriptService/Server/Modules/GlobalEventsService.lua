--!strict
--[[
	GlobalEventsService
	Tipo: ModuleScript (servidor)
	Ruta: ServerScriptService > Server > Modules > GlobalEventsService

	Eventos de admin para TODOS los servidores (MessagingService):
	  · Multiplicador global de monedas (globalcoinmultiplier): se suma a los demás (VIP,
	    x2, boosts). Se guarda en un DataStore: los servidores que abren mientras dura
	    también lo aplican. El HUD lo enseña (atributos de workspace GlobalCoinMultiplier y
	    GlobalCoinMultiplierEndsAt, HudClient).
	  · Regalos para todos los que estén conectados en ese momento: monedas (globalcoins),
	    giro gratis (globalspin) u objeto (globalgive).

	  GlobalEventsService.Start()
	  GlobalEventsService.SetCoinMultiplier(multiplier, minutes) -> (ok, err)   1 = quitarlo
	  GlobalEventsService.Gift(kind, value, id?) -> (ok, err)   kind: "Coins" | "Spin" | "Item"
	  GlobalEventsService.GetCoinMultiplier() -> (multiplier, secondsLeft)
]]

local DataStoreService = game:GetService("DataStoreService")
local HttpService = game:GetService("HttpService")
local MessagingService = game:GetService("MessagingService")
local Players = game:GetService("Players")
local ServerScriptService = game:GetService("ServerScriptService")

local Modules = ServerScriptService:WaitForChild("Server"):WaitForChild("Modules")
local DataService = require(Modules:WaitForChild("DataService"))
local ShopService = require(Modules:WaitForChild("ShopService"))

local TOPIC = "GlobalEvents"
local STORE = "GlobalEvents_v1"
local KEY = "CoinMultiplier"

local GlobalEventsService = {}

local store: DataStore? = nil
local started = false
local multiplier = 1
local endsAt = 0
local seenGifts: { [string]: boolean } = {}

local function toast(player: Player, text: string, icon: string)
	DataService.Notify(player, "Toast", { Text = text, Icon = icon })
end

--------------------------------------------------------------------------------
-- Multiplicador
--------------------------------------------------------------------------------
local function applyMultiplier(value: number, untilTime: number, announce: boolean)
	if untilTime <= os.time() or value <= 1 then
		value, untilTime = 1, 0
	end
	local changed = value ~= multiplier or untilTime ~= endsAt
	multiplier, endsAt = value, untilTime
	DataService.SetGlobalCoinMultiplier(value, untilTime)
	if untilTime > 0 then
		-- Hora del servidor (GetServerTimeNow) para la cuenta atrás de los clientes
		workspace:SetAttribute("GlobalCoinMultiplier", value)
		workspace:SetAttribute("GlobalCoinMultiplierEndsAt", workspace:GetServerTimeNow() + (untilTime - os.time()))
	else
		workspace:SetAttribute("GlobalCoinMultiplier", nil)
		workspace:SetAttribute("GlobalCoinMultiplierEndsAt", nil)
	end
	if announce and changed then
		for _, player in Players:GetPlayers() do
			if untilTime > 0 then
				toast(player, ("GLOBAL COINS x%g for %d min!"):format(value, math.ceil((untilTime - os.time()) / 60)), "IconCoin")
			else
				toast(player, "The global coin multiplier has ended.", "IconClock")
			end
		end
	end
	-- Se quita solo al acabar
	if untilTime > 0 then
		local expected = untilTime
		task.delay(untilTime - os.time() + 1, function()
			if endsAt == expected then
				applyMultiplier(1, 0, true)
			end
		end)
	end
end

--------------------------------------------------------------------------------
-- Regalos
--------------------------------------------------------------------------------
local function deliverGift(gift: any)
	if type(gift) ~= "table" or type(gift.Id) ~= "string" or seenGifts[gift.Id] then
		return
	end
	seenGifts[gift.Id] = true
	for _, player in Players:GetPlayers() do
		if not DataService.IsLoaded(player) then
			continue
		end
		if gift.Kind == "Coins" and type(gift.Value) == "number" then
			DataService.AddCoins(player, gift.Value, false)
			toast(player, ("GLOBAL GIFT: +%d coins for everyone!"):format(gift.Value), "IconChest")
		elseif gift.Kind == "Spin" and type(gift.Value) == "string" then
			ShopService.GrantSpin(player, gift.Value)
			toast(player, "GLOBAL GIFT: a free spin for everyone!", "IconWheel")
		elseif gift.Kind == "Item" and type(gift.Value) == "string" and type(gift.ItemId) == "string" then
			if ShopService.GrantItem(player, gift.Value, gift.ItemId) then
				toast(player, ("GLOBAL GIFT: %s for everyone!"):format(gift.ItemId), "IconGift")
			end
		end
	end
end

--------------------------------------------------------------------------------
-- Mensajes entre servidores
--------------------------------------------------------------------------------
local function publish(data: any): (boolean, string?)
	local ok, err = pcall(function()
		MessagingService:PublishAsync(TOPIC, data)
	end)
	return ok, if ok then nil else tostring(err)
end

local function onMessage(data: any)
	if type(data) ~= "table" then
		return
	end
	if data.Action == "Multiplier" and type(data.Value) == "number" and type(data.EndsAt) == "number" then
		applyMultiplier(data.Value, data.EndsAt, true)
	elseif data.Action == "Gift" then
		deliverGift(data.Gift)
	end
end

--------------------------------------------------------------------------------
-- API
--------------------------------------------------------------------------------
function GlobalEventsService.SetCoinMultiplier(value: number, minutes: number): (boolean, string?)
	local untilTime = if value > 1 and minutes > 0 then os.time() + math.floor(minutes * 60) else 0
	applyMultiplier(value, untilTime, true)
	if store then
		local dataStore = store :: DataStore
		pcall(function()
			if untilTime > 0 then
				dataStore:SetAsync(KEY, { Value = value, EndsAt = untilTime })
			else
				dataStore:RemoveAsync(KEY)
			end
		end)
	end
	return publish({ Action = "Multiplier", Value = value, EndsAt = untilTime })
end

function GlobalEventsService.GetCoinMultiplier(): (number, number)
	local left = endsAt - os.time()
	if left <= 0 then
		return 1, 0
	end
	return multiplier, left
end

function GlobalEventsService.Gift(kind: string, value: any, itemId: string?): (boolean, string?)
	local gift = { Id = HttpService:GenerateGUID(false), Kind = kind, Value = value, ItemId = itemId }
	deliverGift(gift) -- este servidor, ya
	return publish({ Action = "Gift", Gift = gift })
end

function GlobalEventsService.Start()
	if started then
		return
	end
	started = true
	pcall(function()
		store = DataStoreService:GetDataStore(STORE)
	end)
	pcall(function()
		MessagingService:SubscribeAsync(TOPIC, function(packet)
			onMessage(packet.Data)
		end)
	end)
	-- Servidor nuevo mientras dura un multiplicador global: lo aplica
	task.spawn(function()
		if not store then
			return
		end
		local dataStore = store :: DataStore
		local ok, saved = pcall(function()
			return dataStore:GetAsync(KEY)
		end)
		if ok and type(saved) == "table" and type(saved.Value) == "number" and type(saved.EndsAt) == "number" then
			applyMultiplier(saved.Value, saved.EndsAt, false)
		end
	end)
	-- Los Ids de regalos solo evitan repetirlos (este servidor ya lo dio antes del mensaje)
	task.spawn(function()
		while true do
			task.wait(300)
			table.clear(seenGifts)
		end
	end)
end

return GlobalEventsService
