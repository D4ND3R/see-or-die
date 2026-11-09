--!strict
--[[
	ShopService
	Tipo: ModuleScript (servidor)
	Ruta: ServerScriptService > Server > Modules > ShopService

	Tienda (ShopConfig). Todo se decide aquí: el cliente solo pide.

	ShopRemote (RemoteFunction):
	  ("GetShop")                      -> { Day, ResetIn, Daily = { objetos... } }
	  ("BuyDaily", slot, "Coins"|"Robux") -> (ok, motivo?)  Robux: abre la compra de Roblox
	  ("Spin", spinKey)                -> (ok, resultado | motivo)  normales al instante;
	                                      premium: abre la compra y el resultado llega
	                                      después por DataRemote ("SpinResult")
	  ("BuyPass", passKey)             -> (ok, motivo?)
	  ("BuyProduct", productKey)       -> (ok, motivo?)  monedas y multiplicadores

	Tienda diaria: igual en todos los servidores (semilla = día UTC). Los objetos que
	también se venden con Robux en otro sitio (emotes del Pack) salen con descuento.

	Compras con Robux: un producto por precio ("Daily49"...) para la tienda diaria; el
	objeto concreto se recuerda al abrir la compra (pending). Con Id = 0 en Studio la
	compra se simula; en el juego publicado responde "Próximamente".

	Para otros servicios: RegisterProductHandler(nombre, fn) entrega los productos con
	Grant.Handler = nombre · PromptProduct(player, clave) · GrantSpin(player, giro) ·
	GrantItem(player, tipo, id).
]]

local Players = game:GetService("Players")
local MarketplaceService = game:GetService("MarketplaceService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SettingsFolder = game:GetService("ReplicatedStorage"):WaitForChild("Settings")

assert(RunService:IsServer(), "ShopService solo funciona en el servidor")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local ShopConfig = require(SettingsFolder:WaitForChild("ShopConfig"))
local AbilitiesConfig = require(SettingsFolder:WaitForChild("AbilitiesConfig"))
local WeaponsConfig = require(SettingsFolder:WaitForChild("WeaponsConfig"))
local SkinsConfig = require(SettingsFolder:WaitForChild("SkinsConfig"))
local EmotesConfig = require(SettingsFolder:WaitForChild("EmotesConfig"))
local Rarity = require(SettingsFolder:WaitForChild("RarityConfig"))
local DataService = require(script.Parent:WaitForChild("DataService"))
local AntiCheatService = require(script.Parent:WaitForChild("AntiCheatService"))
local ShopRemote = Shared:WaitForChild("Remotes"):WaitForChild("ShopRemote") :: RemoteFunction

type DailyItem = {
	Slot: number,
	Kind: string,
	Id: string,
	Name: string,
	Rarity: string,
	Icon: string,
	Swatch: Color3?,
	Coins: number?,
	Robux: number?,
	RobuxOriginal: number?,
	Product: string?,
}

type Pending = { Day: number, Slot: number, Product: string, Time: number }

local OWNED_KIND = { Ability = "Abilities", Skin = "Skins", Emote = "Emotes", Weapon = "Weapons" }
local REQUEST_COOLDOWN = 0.25
local PENDING_TIMEOUT = 600

local ShopService = {}

type ProductHandler = (player: Player, productKey: string) -> boolean
local productHandlers: { [string]: ProductHandler } = {}

local dailyCache: { Day: number, Items: { DailyItem } }? = nil
local pending: { [Player]: Pending } = {}
local lastRequest: { [Player]: number } = {}
local started = false

--------------------------------------------------------------------------------
-- Catálogo
--------------------------------------------------------------------------------
local function describe(kind: string, id: string): (string?, string?, string?, Color3?)
	if kind == "Ability" then
		local ability = AbilitiesConfig.Abilities[id]
		if ability then
			return ability.Name, ability.Rarity, ability.Icon, nil
		end
	elseif kind == "Skin" then
		local skin = SkinsConfig[id]
		if skin then
			return skin.Name, skin.Rarity, "IconTrail", skin.Swatch
		end
	elseif kind == "Emote" then
		local emote = EmotesConfig.Emotes[id]
		if emote then
			return emote.Name, emote.Rarity, emote.Icon, nil
		end
	elseif kind == "Weapon" then
		local weapon = WeaponsConfig[id]
		if weapon then
			return weapon.DisplayName, weapon.Rarity, weapon.Icon, nil
		end
	end
	return nil, nil, nil, nil
end

-- Objetos que se pueden vender o sacar en un giro
local function pool(kind: string, poolName: string?): { string }
	local list: { string } = {}
	if kind == "Ability" then
		for id, ability in AbilitiesConfig.Abilities do
			if ability.Category == poolName then
				table.insert(list, id)
			end
		end
	elseif kind == "Skin" then
		for id, skin in SkinsConfig do
			if id ~= "Default" and not skin.Exclusive then
				table.insert(list, id)
			end
		end
	elseif kind == "Emote" then
		for id, emote in EmotesConfig.Emotes do
			if not emote.Placeholder and not emote.StarterOwned then
				table.insert(list, id)
			end
		end
	elseif kind == "Weapon" then
		for id, weapon in WeaponsConfig do
			if not weapon.StarterOwned then
				table.insert(list, id)
			end
		end
	end
	table.sort(list)
	return list
end

local DAILY_TIERS: { number } = {}
for _, product in ShopConfig.Products do
	if product.Grant.Daily then
		table.insert(DAILY_TIERS, product.Robux)
	end
end
table.sort(DAILY_TIERS)

-- Precio de la tienda diaria más cercano por debajo (o el más barato)
local function snapDown(robux: number): number
	local best = DAILY_TIERS[1] or robux
	for _, tier in DAILY_TIERS do
		if tier <= robux then
			best = tier
		end
	end
	return best
end

local function generateDaily(day: number): { DailyItem }
	local items: { DailyItem } = {}
	local used: { [string]: boolean } = {}
	local daily = ShopConfig.Daily
	for slotIndex, slot in daily.Slots do
		local random = Random.new(day * daily.Seed + slotIndex * 101)
		local candidates = pool(slot.Kind, slot.Pool)
		local filtered: { string } = {}
		for _, id in candidates do
			if not used[slot.Kind .. id] then
				table.insert(filtered, id)
			end
		end
		if #filtered == 0 then
			continue
		end
		local id = filtered[random:NextInteger(1, #filtered)]
		used[slot.Kind .. id] = true
		local name, rarity, icon, swatch = describe(slot.Kind, id)
		local rarityId = rarity or "Common"
		local base = (ShopConfig.Prices :: any)[slot.Kind][rarityId]
		local payment = daily.Payment[rarityId] or "Coins"
		local item: DailyItem = {
			Slot = slotIndex,
			Kind = slot.Kind,
			Id = id,
			Name = name or id,
			Rarity = rarityId,
			Icon = icon or "IconGift",
			Swatch = swatch,
		}
		if payment ~= "Robux" or not base.Robux then
			item.Coins = math.floor(base.Coins * daily.CoinDiscount / 10 + 0.5) * 10
		end
		if payment ~= "Coins" and base.Robux then
			local emote = if slot.Kind == "Emote" then EmotesConfig.Emotes[id] else nil
			local pack = if emote and emote.Pack then ShopConfig.Gamepasses[emote.Pack] else nil
			if pack then
				-- También sale en el Pack de emotes: precio por emote del pack, con descuento
				local original = math.floor(pack.Robux / 4 + 0.5)
				item.RobuxOriginal = original
				item.Robux = snapDown(original * daily.RobuxDiscount)
			else
				item.Robux = snapDown(base.Robux)
			end
			item.Product = ShopConfig.DailyProductFor(item.Robux :: number)
		end
		table.insert(items, item)
	end
	return items
end

function ShopService.GetDaily(): (number, { DailyItem })
	local day = ShopConfig.DayNumber()
	if not dailyCache or dailyCache.Day ~= day then
		dailyCache = { Day = day, Items = generateDaily(day) }
	end
	local cache = dailyCache :: { Day: number, Items: { DailyItem } }
	return cache.Day, cache.Items
end

local function grantItem(player: Player, kind: string, id: string): boolean
	return DataService.Grant(player, OWNED_KIND[kind], id)
end

local function markDailyBought(player: Player, day: number, slot: number)
	local profile = DataService.Get(player)
	if not profile then
		return
	end
	if profile.DailyBought.Day ~= day then
		profile.DailyBought = { Day = day, Items = {} }
	end
	profile.DailyBought.Items[tostring(slot)] = true
	DataService.MarkDirty(player)
end

--------------------------------------------------------------------------------
-- Giros
--------------------------------------------------------------------------------
local function rollRarity(oddsName: string, random: Random): string
	local odds = (ShopConfig.Odds :: any)[oddsName]
	local total = 0
	for _, rarityId in Rarity.Order do
		total += odds[rarityId] or 0
	end
	local roll = random:NextNumber(0, total)
	for _, rarityId in Rarity.Order do
		roll -= odds[rarityId] or 0
		if roll <= 0 and (odds[rarityId] or 0) > 0 then
			return rarityId
		end
	end
	return "Common"
end

local spinRandom = Random.new()

local function performSpin(player: Player, spinKey: string): { [string]: any }?
	local spin = ShopConfig.Spins[spinKey]
	if not spin then
		return nil
	end
	local candidates = pool(spin.Kind, spin.Pool)
	if spin.Kind == "Emote" then
		-- Los emotes de los packs (pases) solo se consiguen con su pase o en la diaria
		for index = #candidates, 1, -1 do
			if EmotesConfig.Emotes[candidates[index]].Pack then
				table.remove(candidates, index)
			end
		end
	elseif spin.Kind == "Ability" then
		-- Las habilidades de serie también pueden salir (cuentan como repetidas)
		for _, id in AbilitiesConfig.Slots[spin.Pool].StarterOwned do
			if not table.find(candidates, id) then
				table.insert(candidates, id)
			end
		end
	end
	local rarityId = rollRarity(spin.Odds, spinRandom)
	local byRarity: { string } = {}
	-- Si no hay nada de esa rareza, se baja de rareza hasta encontrar algo
	local order = Rarity.Get(rarityId).Order
	while #byRarity == 0 and order >= 1 do
		local target = Rarity.Order[order]
		for _, id in candidates do
			local _, itemRarity = describe(spin.Kind, id)
			if itemRarity == target then
				table.insert(byRarity, id)
			end
		end
		order -= 1
	end
	if #byRarity == 0 then
		return nil
	end
	local id = byRarity[spinRandom:NextInteger(1, #byRarity)]
	local name, itemRarity, icon, swatch = describe(spin.Kind, id)
	local duplicate = not grantItem(player, spin.Kind, id)
	local refund = 0
	if duplicate then
		refund = ShopConfig.DuplicateRefund[itemRarity or "Common"] or 0
		DataService.AddCoins(player, refund)
	end
	return {
		Spin = spinKey,
		Kind = spin.Kind,
		Id = id,
		Name = name,
		Rarity = itemRarity,
		Icon = icon,
		Swatch = swatch,
		Duplicate = duplicate,
		Refund = refund,
		Pool = candidates,
	}
end

--------------------------------------------------------------------------------
-- Compras con Robux
--------------------------------------------------------------------------------
local function simulated(id: number): boolean
	return id == 0 and RunService:IsStudio()
end

-- Entrega un producto ya pagado (o simulado). true si se entregó.
local function deliverProduct(player: Player, productKey: string): boolean
	local product = ShopConfig.Products[productKey]
	if not product then
		return false
	end
	local grant = product.Grant
	if grant.Coins then
		DataService.AddCoins(player, grant.Coins)
		DataService.Notify(player, "Toast", { Text = ("+%d coins"):format(grant.Coins), Icon = "IconCoin" })
		return true
	elseif grant.Boost then
		DataService.AddBoost(player, grant.Boost, grant.Minutes)
		DataService.Notify(player, "Toast", { Text = ("Coins x%d for %d min!"):format(grant.Boost, grant.Minutes), Icon = "IconClock" })
		return true
	elseif grant.Spin then
		local result = performSpin(player, grant.Spin)
		if result then
			DataService.Notify(player, "SpinResult", result)
		end
		return result ~= nil
	elseif grant.Daily then
		local entry = pending[player]
		local day, items = ShopService.GetDaily()
		if entry and entry.Product == productKey and entry.Day == day then
			pending[player] = nil
			local item = items[entry.Slot]
			if item then
				if not grantItem(player, item.Kind, item.Id) then
					-- Ya lo tenía (lo consiguió mientras pagaba): se compensa con monedas
					DataService.AddCoins(player, (item.Robux or product.Robux) * 10)
				end
				markDailyBought(player, day, entry.Slot)
				DataService.Notify(player, "Toast", { Text = ("%s is yours!"):format(item.Name), Icon = item.Icon })
				return true
			end
		end
		-- Sin compra pendiente (cambió el día o se reinició el servidor): monedas a cambio
		DataService.AddCoins(player, product.Robux * 10)
		DataService.Notify(player, "Toast", { Text = ("The deal changed: +%d coins"):format(product.Robux * 10), Icon = "IconCoin" })
		return true
	elseif grant.Handler then
		local handler = productHandlers[grant.Handler]
		return handler ~= nil and handler(player, productKey) == true
	end
	return false
end

local function promptProduct(player: Player, productKey: string): (boolean, string?)
	local product = ShopConfig.Products[productKey]
	if not product then
		return false, "Unknown product"
	end
	if simulated(product.Id) then
		-- Studio sin producto creado: se entrega directamente para poder probar
		return deliverProduct(player, productKey), "Simulated purchase (Studio)"
	end
	if product.Id == 0 then
		return false, "Coming soon"
	end
	MarketplaceService:PromptProductPurchase(player, product.Id)
	return true, nil
end

--------------------------------------------------------------------------------
-- API para otros servicios
--------------------------------------------------------------------------------
-- Quien vende con Grant.Handler = name entrega aquí la compra (true = entregada)
function ShopService.RegisterProductHandler(name: string, handler: ProductHandler)
	productHandlers[name] = handler
end

-- Abre la ventana de compra de Roblox (en Studio con Id = 0, la entrega directamente)
function ShopService.PromptProduct(player: Player, productKey: string): (boolean, string?)
	return promptProduct(player, productKey)
end

-- Un giro gratis (premios): se entrega y el cliente ve la animación del giro
function ShopService.GrantSpin(player: Player, spinKey: string): boolean
	local result = performSpin(player, spinKey)
	if result then
		DataService.Notify(player, "SpinResult", result)
	end
	return result ~= nil
end

-- Un objeto concreto (premios); false si ya lo tenía
function ShopService.GrantItem(player: Player, kind: string, id: string): boolean
	return grantItem(player, kind, id)
end

--------------------------------------------------------------------------------
-- Peticiones
--------------------------------------------------------------------------------
local function getShop(_player: Player)
	local day, items = ShopService.GetDaily()
	local resetIn = (day + 1) * 86400 - os.time()
	return { Day = day, ResetIn = resetIn, Daily = items }
end

local function buyDaily(player: Player, slot: unknown, currency: unknown): (boolean, string?)
	if type(slot) ~= "number" or (currency ~= "Coins" and currency ~= "Robux") then
		return false, "Invalid data"
	end
	local day, items = ShopService.GetDaily()
	local item = items[slot]
	if not item then
		return false, "That deal no longer exists"
	end
	if DataService.Owns(player, OWNED_KIND[item.Kind], item.Id) then
		return false, "You already own it"
	end
	if currency == "Coins" then
		if not item.Coins then
			return false, "It can only be bought with Robux"
		end
		if not DataService.SpendCoins(player, item.Coins) then
			return false, "Not enough coins"
		end
		grantItem(player, item.Kind, item.Id)
		markDailyBought(player, day, slot)
		return true, nil
	end
	if not item.Robux or not item.Product then
		return false, "It can only be bought with coins"
	end
	pending[player] = { Day = day, Slot = slot, Product = item.Product, Time = os.clock() }
	return promptProduct(player, item.Product)
end

local function spin(player: Player, spinKey: unknown): (boolean, any)
	local spinConfig = if type(spinKey) == "string" then ShopConfig.Spins[spinKey] else nil
	if not spinConfig then
		return false, "Unknown spin"
	end
	if spinConfig.Product then
		return promptProduct(player, spinConfig.Product)
	end
	local cost = spinConfig.Coins or 0
	if not DataService.SpendCoins(player, cost) then
		return false, "Not enough coins"
	end
	local result = performSpin(player, spinKey :: string)
	if not result then
		DataService.AddCoins(player, cost) -- devolución si algo falló
		return false, "Couldn't spin"
	end
	return true, result
end

local function buyPass(player: Player, passKey: unknown): (boolean, string?)
	local pass = if type(passKey) == "string" then ShopConfig.Gamepasses[passKey] else nil
	if not pass then
		return false, "Unknown pass"
	end
	if DataService.HasPass(player, passKey :: string) then
		return false, "You already own this pass"
	end
	if simulated(pass.Id) then
		DataService.GrantPass(player, passKey :: string)
		return true, "Simulated purchase (Studio)"
	end
	if pass.Id == 0 then
		return false, "Coming soon"
	end
	MarketplaceService:PromptGamePassPurchase(player, pass.Id)
	return true, nil
end

local function buyProduct(player: Player, productKey: unknown): (boolean, string?)
	if type(productKey) ~= "string" or not table.find(ShopConfig.CurrencyOrder, productKey) then
		return false, "Unknown product"
	end
	return promptProduct(player, productKey)
end

function ShopService.Start()
	if started then
		return
	end
	started = true

	DataService.SetReceiptHandler(function(player: Player, productKey: string, _receipt: any): boolean
		return deliverProduct(player, productKey)
	end)

	ShopRemote.OnServerInvoke = function(player: Player, action: unknown, a: unknown, b: unknown): (boolean, any)
		if not AntiCheatService.Throttle(player, "ShopRemote") then
			return false, "Slow down"
		end
		local now = os.clock()
		if now - (lastRequest[player] or 0) < REQUEST_COOLDOWN and action ~= "GetShop" then
			return false, "Slow down"
		end
		lastRequest[player] = now
		if not DataService.IsLoaded(player) then
			return false, "Your data is still loading"
		end
		if action == "GetShop" then
			return true, getShop(player)
		elseif action == "BuyDaily" then
			return buyDaily(player, a, b)
		elseif action == "Spin" then
			return spin(player, a)
		elseif action == "BuyPass" then
			return buyPass(player, a)
		elseif action == "BuyProduct" then
			return buyProduct(player, a)
		end
		return false, "Unknown action"
	end

	Players.PlayerRemoving:Connect(function(player)
		pending[player] = nil
		lastRequest[player] = nil
	end)
	-- Las compras pendientes que nadie pagó caducan
	task.spawn(function()
		while true do
			task.wait(60)
			local now = os.clock()
			for player, entry in pending do
				if now - entry.Time > PENDING_TIMEOUT then
					pending[player] = nil
				end
			end
		end
	end)
end

return ShopService
