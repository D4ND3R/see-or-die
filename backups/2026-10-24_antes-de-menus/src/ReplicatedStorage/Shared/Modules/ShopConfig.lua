--!strict
--[[
	ShopConfig
	Tipo: ModuleScript
	Ruta: ReplicatedStorage > Shared > Modules > ShopConfig

	Economía y tienda. Lo usan ShopService/DataService (servidor) y ShopClient.

	  Economy      monedas del mapa y premios de la ronda
	  Prices       precio por rareza de cada tipo de objeto (monedas y Robux)
	  Spins        giros de habilidades y de skins (normales con monedas, premium con Robux)
	  Gamepasses   pases (IDs de Roblox)
	  Products     productos de desarrollador (monedas, multiplicadores, giros premium y
	               los precios de la tienda diaria)
	  Daily        tienda diaria: la misma en todos los servidores, cambia a las 00:00 UTC

	IDs = 0: el pase o producto aún no está creado en el Creator Dashboard. En Studio la
	compra se simula (para probar); en el juego publicado sale "Próximamente".
]]

export type Product = { Id: number, Name: string, Robux: number, Grant: { [string]: any }, Icon: string }
export type Gamepass = { Id: number, Name: string, Robux: number, Icon: string, Perks: { string } }
export type Spin = {
	Name: string,
	Kind: string,
	Pool: string?,
	Odds: string,
	Coins: number?,
	Product: string?,
	Icon: string,
	Card: string,
}

local ShopConfig = {}

--------------------------------------------------------------------------------
-- Economía
--------------------------------------------------------------------------------
ShopConfig.Economy = {
	StartingCoins = 250,
	MapCoins = {
		Value = 5, -- monedas por cada moneda del mapa
		Base = 18, -- monedas en el mapa al empezar
		PerPlayer = 3, -- más por cada jugador en la ronda
		Max = 45,
		RespawnDelay = 12, -- s hasta que reaparece una moneda recogida (en otro sitio)
		PickupRadius = 6, -- comprobación del servidor
	},
	Rewards = {
		Participation = 15, -- por jugar la ronda
		Win = 60,
		Kill = 15,
		SurvivePerMinute = 10, -- por cada minuto vivo
		KingPerTenSeconds = 4, -- modo Rey: por cada 10 s con la corona
	},
	VipMultiplier = 1.2,
	DoubleCoinsMultiplier = 2, -- pase "Monedas x2"
}

--------------------------------------------------------------------------------
-- Precios por rareza. Robux = nil: no se vende con Robux suelto.
--------------------------------------------------------------------------------
ShopConfig.Prices = {
	Ability = {
		Common = { Coins = 300 },
		Uncommon = { Coins = 700, Robux = 25 },
		Rare = { Coins = 1500, Robux = 49 },
		Epic = { Coins = 3000, Robux = 99 },
		Legendary = { Coins = 6000, Robux = 199 },
	},
	Skin = {
		Common = { Coins = 250 },
		Uncommon = { Coins = 600, Robux = 25 },
		Rare = { Coins = 1200, Robux = 39 },
		Epic = { Coins = 2500, Robux = 75 },
		Legendary = { Coins = 5000, Robux = 149 },
	},
	Emote = {
		Common = { Coins = 200 },
		Uncommon = { Coins = 500, Robux = 25 },
		Rare = { Coins = 1000, Robux = 39 },
		Epic = { Coins = 2000, Robux = 49 },
		Legendary = { Coins = 4000, Robux = 75 },
	},
	Weapon = {
		Common = { Coins = 400 },
		Uncommon = { Coins = 900, Robux = 25 },
		Rare = { Coins = 1800, Robux = 49 },
		Epic = { Coins = 3500, Robux = 99 },
		Legendary = { Coins = 7000, Robux = 199 },
	},
}

--------------------------------------------------------------------------------
-- Giros
--------------------------------------------------------------------------------
ShopConfig.Odds = {
	-- porcentajes por rareza
	Normal = { Common = 50, Uncommon = 30, Rare = 14, Epic = 5, Legendary = 1 },
	Premium = { Common = 0, Uncommon = 30, Rare = 38, Epic = 22, Legendary = 10 },
}

-- Si te sale algo que ya tienes, recibes estas monedas
ShopConfig.DuplicateRefund = { Common = 60, Uncommon = 120, Rare = 250, Epic = 500, Legendary = 1000 }

ShopConfig.Spins = {
	SurvivorNormal = { Name = "Giro superviviente", Kind = "Ability", Pool = "Survivor", Odds = "Normal", Coins = 500, Icon = "IconWheel", Card = "CardEmerald" },
	SurvivorPremium = { Name = "Giro superviviente PREMIUM", Kind = "Ability", Pool = "Survivor", Odds = "Premium", Product = "SpinSurvivorPremium", Icon = "IconLuckyBlock", Card = "CardGold" },
	BlindNormal = { Name = "Giro ciego", Kind = "Ability", Pool = "Blind", Odds = "Normal", Coins = 500, Icon = "IconWheel", Card = "CardRed" },
	BlindPremium = { Name = "Giro ciego PREMIUM", Kind = "Ability", Pool = "Blind", Odds = "Premium", Product = "SpinBlindPremium", Icon = "IconLuckyBlock", Card = "CardGold" },
	SkinNormal = { Name = "Giro de skins", Kind = "Skin", Odds = "Normal", Coins = 400, Icon = "IconTrail", Card = "CardSky" },
	SkinPremium = { Name = "Giro de skins PREMIUM", Kind = "Skin", Odds = "Premium", Product = "SpinSkinPremium", Icon = "IconChest", Card = "CardGold" },
} :: { [string]: Spin }
ShopConfig.SpinOrder = {
	Abilities = { "SurvivorNormal", "SurvivorPremium", "BlindNormal", "BlindPremium" },
	Skins = { "SkinNormal", "SkinPremium" },
}

--------------------------------------------------------------------------------
-- Pases. Id = 0 → pendiente de crear (pásame los IDs).
--------------------------------------------------------------------------------
ShopConfig.Gamepasses = {
	VIP = {
		Id = 0,
		Name = "VIP",
		Robux = 299,
		Icon = "IconVip",
		Perks = {
			"Tu voto vale doble (mapas y modos)",
			"Nombre dorado sobre tu personaje y en la lista",
			"+20 % de monedas en cada ronda",
			"Skin exclusiva VIP Dorado",
			"Etiqueta [VIP] en el chat",
		},
	},
	ThreeAbilities = {
		Id = 0,
		Name = "3 Habilidades",
		Robux = 149,
		Icon = "IconAbilitiesStar",
		Perks = { "Llevas 3 habilidades a cada partida en lugar de 2 (tecla T)" },
	},
	DoubleEmotes = {
		Id = 0,
		Name = "Doble capacidad de emotes",
		Robux = 99,
		Icon = "IconEmote",
		Perks = { "Dos ruedas de emotes: 8 en total (flechas para cambiar)" },
	},
	EmotePack = {
		Id = 0,
		Name = "Pack de emotes",
		Robux = 199,
		Icon = "IconStar",
		Perks = { "4 bailes exclusivos" },
	},
	DoubleCoins = {
		Id = 0,
		Name = "Monedas x2",
		Robux = 249,
		Icon = "IconCoins",
		Perks = { "Ganas el doble de monedas para siempre" },
	},
} :: { [string]: Gamepass }
ShopConfig.GamepassOrder = { "VIP", "ThreeAbilities", "DoubleEmotes", "EmotePack", "DoubleCoins" }

--------------------------------------------------------------------------------
-- Productos de desarrollador. Id = 0 → pendiente de crear.
--------------------------------------------------------------------------------
ShopConfig.Products = {
	Coins500 = { Id = 0, Name = "500 monedas", Robux = 49, Grant = { Coins = 500 }, Icon = "IconCoin" },
	Coins1500 = { Id = 0, Name = "1.500 monedas", Robux = 129, Grant = { Coins = 1500 }, Icon = "IconCoins" },
	Coins4000 = { Id = 0, Name = "4.000 monedas", Robux = 299, Grant = { Coins = 4000 }, Icon = "IconChest" },
	Coins10000 = { Id = 0, Name = "10.000 monedas", Robux = 649, Grant = { Coins = 10000 }, Icon = "IconCrystals" },
	Boost2x15 = { Id = 0, Name = "Monedas x2 · 15 min", Robux = 39, Grant = { Boost = 2, Minutes = 15 }, Icon = "IconClock" },
	Boost2x60 = { Id = 0, Name = "Monedas x2 · 1 hora", Robux = 99, Grant = { Boost = 2, Minutes = 60 }, Icon = "IconClock" },
	Boost3x30 = { Id = 0, Name = "Monedas x3 · 30 min", Robux = 149, Grant = { Boost = 3, Minutes = 30 }, Icon = "IconLightning" },
	SpinSurvivorPremium = { Id = 0, Name = "Giro superviviente premium", Robux = 49, Grant = { Spin = "SurvivorPremium" }, Icon = "IconLuckyBlock" },
	SpinBlindPremium = { Id = 0, Name = "Giro ciego premium", Robux = 49, Grant = { Spin = "BlindPremium" }, Icon = "IconLuckyBlock" },
	SpinSkinPremium = { Id = 0, Name = "Giro de skins premium", Robux = 49, Grant = { Spin = "SkinPremium" }, Icon = "IconChest" },
	-- Precios de la tienda diaria: el objeto concreto lo decide el servidor al comprar
	Daily19 = { Id = 0, Name = "Tienda diaria (19 R$)", Robux = 19, Grant = { Daily = true }, Icon = "IconGift" },
	Daily25 = { Id = 0, Name = "Tienda diaria (25 R$)", Robux = 25, Grant = { Daily = true }, Icon = "IconGift" },
	Daily39 = { Id = 0, Name = "Tienda diaria (39 R$)", Robux = 39, Grant = { Daily = true }, Icon = "IconGift" },
	Daily49 = { Id = 0, Name = "Tienda diaria (49 R$)", Robux = 49, Grant = { Daily = true }, Icon = "IconGift" },
	Daily75 = { Id = 0, Name = "Tienda diaria (75 R$)", Robux = 75, Grant = { Daily = true }, Icon = "IconGift" },
	Daily99 = { Id = 0, Name = "Tienda diaria (99 R$)", Robux = 99, Grant = { Daily = true }, Icon = "IconGift" },
	Daily149 = { Id = 0, Name = "Tienda diaria (149 R$)", Robux = 149, Grant = { Daily = true }, Icon = "IconGift" },
	Daily199 = { Id = 0, Name = "Tienda diaria (199 R$)", Robux = 199, Grant = { Daily = true }, Icon = "IconGift" },
} :: { [string]: Product }
ShopConfig.CurrencyOrder = { "Coins500", "Coins1500", "Coins4000", "Coins10000", "Boost2x15", "Boost2x60", "Boost3x30" }

--------------------------------------------------------------------------------
-- Tienda diaria
--------------------------------------------------------------------------------
ShopConfig.Daily = {
	-- qué sale cada día (en este orden)
	Slots = {
		{ Kind = "Ability", Pool = "Survivor" },
		{ Kind = "Ability", Pool = "Blind" },
		{ Kind = "Skin" },
		{ Kind = "Skin" },
		{ Kind = "Emote" },
		{ Kind = "Weapon" },
	} :: { { Kind: string, Pool: string? } },
	CoinDiscount = 0.85, -- precio en monedas = base * esto
	RobuxDiscount = 0.8, -- si el objeto también se vende en otro sitio con Robux
	-- Cómo se paga según la rareza
	Payment = {
		Common = "Coins",
		Uncommon = "Coins",
		Rare = "Both",
		Epic = "Both",
		Legendary = "Robux",
	},
	Seed = 7919,
}

-- Producto "DailyXX" con el precio más cercano por arriba (o el más caro)
function ShopConfig.DailyProductFor(robux: number): string
	local best, bestPrice = "Daily199", math.huge
	for key, product in ShopConfig.Products do
		if product.Grant.Daily and product.Robux >= robux and product.Robux < bestPrice then
			best, bestPrice = key, product.Robux
		end
	end
	return best
end

-- Día actual (UTC) como número: cambia a medianoche UTC en todos los servidores
function ShopConfig.DayNumber(unixTime: number?): number
	return math.floor((unixTime or os.time()) / 86400)
end

return ShopConfig
