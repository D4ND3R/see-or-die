--!strict
--[[
	ShopConfig
	Tipo: ModuleScript
	Ruta: ReplicatedStorage > Settings > ShopConfig

	Economía y tienda. Lo usan ShopService/DataService (servidor) y ShopClient.

	  Economy      monedas del mapa y premios de la ronda
	  Prices       precio por rareza de cada tipo de objeto (monedas y Robux)
	  Spins        giros de habilidades, skins, armas y emotes (normales con monedas, premium
	               con Robux). Todos salen en la pestaña ROLLS de la tienda
	  Gamepasses   pases (IDs de Roblox)
	  Products     productos de desarrollador (monedas, multiplicadores, giros premium y
	               los precios de la tienda diaria)
	  Daily        tienda diaria: la misma en todos los servidores, cambia a las 00:00 UTC

	Todos los pases y productos tienen ya su Id real (creados en el Creator Dashboard el
	2026-11-04). Si añades uno con Id = 0 (aún sin crear), en Studio la compra se simula
	(para probar) y en el juego publicado sale "Coming soon". No cambies los Id que ya hay.
]]

export type Product = { Id: number, Name: string, Robux: number, Grant: { [string]: any }, Icon: string }
-- Grant.Handler = nombre: lo entrega el servicio que se registró con
-- ShopService.RegisterProductHandler (recompensas diarias, revivir...)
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
	SurvivorNormal = { Name = "Survivor spin", Kind = "Ability", Pool = "Survivor", Odds = "Normal", Coins = 500, Icon = "IconWheel", Card = "CardEmerald" },
	SurvivorPremium = { Name = "PREMIUM survivor spin", Kind = "Ability", Pool = "Survivor", Odds = "Premium", Product = "SpinSurvivorPremium", Icon = "IconLuckyBlock", Card = "CardGold" },
	BlindNormal = { Name = "Blind spin", Kind = "Ability", Pool = "Blind", Odds = "Normal", Coins = 500, Icon = "IconWheel", Card = "CardRed" },
	BlindPremium = { Name = "PREMIUM blind spin", Kind = "Ability", Pool = "Blind", Odds = "Premium", Product = "SpinBlindPremium", Icon = "IconLuckyBlock", Card = "CardGold" },
	SkinNormal = { Name = "Skin spin", Kind = "Skin", Odds = "Normal", Coins = 400, Icon = "IconTrail", Card = "CardSky" },
	SkinPremium = { Name = "PREMIUM skin spin", Kind = "Skin", Odds = "Premium", Product = "SpinSkinPremium", Icon = "IconChest", Card = "CardGold" },
	WeaponNormal = { Name = "Weapon spin", Kind = "Weapon", Odds = "Normal", Coins = 600, Icon = "IconSword", Card = "CardCobalt" },
	WeaponPremium = { Name = "PREMIUM weapon spin", Kind = "Weapon", Odds = "Premium", Product = "SpinWeaponPremium", Icon = "IconChest", Card = "CardGold" },
	-- Los emotes de los packs (pases) no salen en los giros
	EmoteNormal = { Name = "Emote spin", Kind = "Emote", Odds = "Normal", Coins = 350, Icon = "IconEmote", Card = "CardPlum" },
	EmotePremium = { Name = "PREMIUM emote spin", Kind = "Emote", Odds = "Premium", Product = "SpinEmotePremium", Icon = "IconStar", Card = "CardGold" },
} :: { [string]: Spin }
-- Orden de las tarjetas en la pestaña ROLLS (las tarjetas están fijas en ShopGui; si falta
-- alguna, la tienda la crea con este orden)
ShopConfig.SpinOrder = {
	Rolls = {
		"SurvivorNormal", "SurvivorPremium", "BlindNormal", "BlindPremium",
		"WeaponNormal", "WeaponPremium", "SkinNormal", "SkinPremium",
		"EmoteNormal", "EmotePremium",
	},
}

--------------------------------------------------------------------------------
-- Pases (creados en el Creator Dashboard de SEE OR DIE).
--------------------------------------------------------------------------------
ShopConfig.Gamepasses = {
	VIP = {
		Id = 2070858320,
		Name = "VIP",
		Robux = 299,
		Icon = "IconVip",
		Perks = {
			"Your vote counts double (maps and modes)",
			"Golden name in the player list",
			"+20% coins every round",
			"Exclusive Golden VIP skin",
			"[VIP] tag in chat",
		},
	},
	ThreeAbilities = {
		Id = 2067961956,
		Name = "3 Abilities",
		Robux = 149,
		Icon = "IconAbilitiesStar",
		Perks = { "Bring 3 abilities to every match instead of 2 (T key)" },
	},
	DoubleEmotes = {
		Id = 2068441808,
		Name = "Double emote capacity",
		Robux = 99,
		Icon = "IconEmote",
		Perks = { "Two emote wheels: 8 in total (arrows to switch)" },
	},
	-- Packs de emotes: cada uno da los 4 emotes con Pack = su clave (EmotesConfig)
	EmotePack = {
		Id = 2067145940,
		Name = "Party pack",
		Robux = 149,
		Icon = "IconStar",
		Perks = { "4 exclusive dances: Griddy, Orange Justice, Gangnam Style, Dougie" },
	},
	EmotePack2 = {
		Id = 2070181709,
		Name = "Viral pack",
		Robux = 149,
		Icon = "IconEmote",
		Perks = { "4 exclusive dances: Zero Two Dance, Rat Dance, California Girls, Electro Swing" },
	},
	EmotePack3 = {
		Id = 2070175673,
		Name = "Legend pack",
		Robux = 199,
		Icon = "IconStar",
		Perks = { "4 exclusive dances: Russian Dance, Spicy Life Dance, Mesmerizer, The Honored One" },
	},
	DoubleCoins = {
		Id = 2068363801,
		Name = "Coins x2",
		Robux = 249,
		Icon = "IconCoins",
		Perks = { "Earn double coins forever" },
	},
} :: { [string]: Gamepass }
ShopConfig.GamepassOrder = { "VIP", "ThreeAbilities", "DoubleEmotes", "EmotePack", "EmotePack2", "EmotePack3", "DoubleCoins" }

--------------------------------------------------------------------------------
-- Productos de desarrollador (creados en el Creator Dashboard de SEE OR DIE).
--------------------------------------------------------------------------------
ShopConfig.Products = {
	Coins500 = { Id = 3728104150, Name = "500 coins", Robux = 49, Grant = { Coins = 500 }, Icon = "IconCoin" },
	Coins1500 = { Id = 3728104171, Name = "1,500 coins", Robux = 129, Grant = { Coins = 1500 }, Icon = "IconCoins" },
	Coins4000 = { Id = 3728104173, Name = "4,000 coins", Robux = 299, Grant = { Coins = 4000 }, Icon = "IconChest" },
	Coins10000 = { Id = 3728104174, Name = "10,000 coins", Robux = 649, Grant = { Coins = 10000 }, Icon = "IconCrystals" },
	Boost2x15 = { Id = 3728104175, Name = "Coins x2 · 15 min", Robux = 39, Grant = { Boost = 2, Minutes = 15 }, Icon = "IconClock" },
	Boost2x60 = { Id = 3728104178, Name = "Coins x2 · 1 hour", Robux = 99, Grant = { Boost = 2, Minutes = 60 }, Icon = "IconClock" },
	Boost3x30 = { Id = 3728104179, Name = "Coins x3 · 30 min", Robux = 149, Grant = { Boost = 3, Minutes = 30 }, Icon = "IconLightning" },
	SpinSurvivorPremium = { Id = 3728104180, Name = "Premium survivor spin", Robux = 49, Grant = { Spin = "SurvivorPremium" }, Icon = "IconLuckyBlock" },
	SpinBlindPremium = { Id = 3728104181, Name = "Premium blind spin", Robux = 49, Grant = { Spin = "BlindPremium" }, Icon = "IconLuckyBlock" },
	SpinSkinPremium = { Id = 3728104183, Name = "Premium skin spin", Robux = 49, Grant = { Spin = "SkinPremium" }, Icon = "IconChest" },
	SpinWeaponPremium = { Id = 3728104184, Name = "Premium weapon spin", Robux = 59, Grant = { Spin = "WeaponPremium" }, Icon = "IconChest" },
	SpinEmotePremium = { Id = 3728104185, Name = "Premium emote spin", Robux = 39, Grant = { Spin = "EmotePremium" }, Icon = "IconStar" },
	-- Precios de la tienda diaria: el objeto concreto lo decide el servidor al comprar
	Daily19 = { Id = 3728104186, Name = "Daily shop (19 R$)", Robux = 19, Grant = { Daily = true }, Icon = "IconGift" },
	Daily25 = { Id = 3728104188, Name = "Daily shop (25 R$)", Robux = 25, Grant = { Daily = true }, Icon = "IconGift" },
	Daily39 = { Id = 3728104189, Name = "Daily shop (39 R$)", Robux = 39, Grant = { Daily = true }, Icon = "IconGift" },
	Daily49 = { Id = 3728104190, Name = "Daily shop (49 R$)", Robux = 49, Grant = { Daily = true }, Icon = "IconGift" },
	Daily75 = { Id = 3728104192, Name = "Daily shop (75 R$)", Robux = 75, Grant = { Daily = true }, Icon = "IconGift" },
	Daily99 = { Id = 3728104194, Name = "Daily shop (99 R$)", Robux = 99, Grant = { Daily = true }, Icon = "IconGift" },
	Daily149 = { Id = 3728104195, Name = "Daily shop (149 R$)", Robux = 149, Grant = { Daily = true }, Icon = "IconGift" },
	Daily199 = { Id = 3728104196, Name = "Daily shop (199 R$)", Robux = 199, Grant = { Daily = true }, Icon = "IconGift" },
	-- Recompensas diarias (RewardService) y revivir al morir (RoundModule)
	DailyRestore = { Id = 3728104197, Name = "Save your daily streak", Robux = 49, Grant = { Handler = "DailyRestore" }, Icon = "IconCalendar" },
	DailySkip = { Id = 3728104199, Name = "Skip to the next daily reward", Robux = 29, Grant = { Handler = "DailySkip" }, Icon = "IconSkip" },
	Revive = { Id = 3728104201, Name = "Revive", Robux = 25, Grant = { Handler = "Revive" }, Icon = "IconHeart" },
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
