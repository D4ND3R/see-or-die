--!strict
--[[
	RewardsConfig
	Tipo: ModuleScript
	Ruta: ReplicatedStorage > Settings > RewardsConfig

	Premios fuera de la ronda. Lo usan RewardService (servidor) y los clientes de cada
	panel (recompensas diarias, códigos, grupo, invitaciones y tutorial).

	Un premio (Reward) puede llevar cualquier combinación de:
	  Coins = número                        monedas
	  Boost = { Multiplier, Minutes }       multiplicador de monedas temporal
	  Spin = clave de ShopConfig.Spins       un giro gratis (sale la animación del giro)
	  Item = { Kind, Id }                   un objeto concreto: Kind = "Ability" | "Skin" |
	                                        "Emote" | "Weapon" (si ya lo tiene: monedas)

	  Daily     recompensas diarias: 30 días seguidos, cada día mejor. Si un día no entras
	            pierdes la racha y vuelves al día 1, salvo que la salves con Robux
	            (producto DailyRestore). Con Robux también puedes adelantar el día
	            siguiente sin esperar (producto DailySkip). Los días cambian a las 00:00 UTC.
	  Group     premio de una sola vez por estar en el grupo del juego
	  Invites   premio por cada amigo que entra al juego por tu invitación (o siguiéndote)
	  Codes     códigos que se canjean en el menú principal (cada uno, una vez por cuenta)
	  Tutorial  premio por terminar el tutorial

	Los productos de Robux (DailyRestore, DailySkip, Revive) están en ShopConfig.Products,
	con sus Id reales del Creator Dashboard.
]]

export type Reward = {
	Coins: number?,
	Boost: { Multiplier: number, Minutes: number }?,
	Spin: string?,
	Item: { Kind: string, Id: string }?,
}

local RewardsConfig = {}

--------------------------------------------------------------------------------
-- Recompensas diarias (30 días; el 31 vuelve a empezar en el 1)
--------------------------------------------------------------------------------
RewardsConfig.Daily = {
	Days = {
		{ Coins = 60 },
		{ Coins = 80 },
		{ Coins = 100 },
		{ Coins = 120 },
		{ Boost = { Multiplier = 2, Minutes = 15 } },
		{ Coins = 150 },
		{ Spin = "SurvivorNormal" },
		{ Coins = 180 },
		{ Coins = 200 },
		{ Boost = { Multiplier = 2, Minutes = 30 } },
		{ Coins = 230 },
		{ Coins = 260 },
		{ Coins = 300 },
		{ Spin = "BlindNormal" },
		{ Coins = 350 },
		{ Coins = 380 },
		{ Boost = { Multiplier = 2, Minutes = 60 } },
		{ Coins = 420 },
		{ Coins = 460 },
		{ Spin = "SkinNormal" },
		{ Coins = 500 },
		{ Coins = 550 },
		{ Boost = { Multiplier = 3, Minutes = 30 } },
		{ Coins = 600 },
		{ Spin = "SurvivorPremium" },
		{ Coins = 700 },
		{ Coins = 800 },
		{ Spin = "BlindPremium" },
		{ Coins = 1000 },
		{ Coins = 1500, Spin = "SkinPremium" },
	} :: { Reward },
	-- Días que se marcan como especiales en el calendario
	Highlight = { [7] = true, [14] = true, [20] = true, [25] = true, [28] = true, [30] = true },
	RestoreProduct = "DailyRestore", -- salvar la racha perdida (ShopConfig.Products)
	RestoreWindow = 24 * 3600, -- s para salvarla desde que vuelves con la racha rota
	SkipProduct = "DailySkip", -- adelantar el día siguiente
	AutoOpen = true, -- el panel se abre solo al entrar si hay premio por reclamar
}

--------------------------------------------------------------------------------
-- Grupo
--------------------------------------------------------------------------------
RewardsConfig.Group = {
	GroupId = 16477195,
	Reward = { Coins = 750, Boost = { Multiplier = 2, Minutes = 30 } } :: Reward,
}

--------------------------------------------------------------------------------
-- Invitaciones
--------------------------------------------------------------------------------
RewardsConfig.Invites = {
	PerFriend = { Coins = 300 } :: Reward, -- por cada amigo distinto que entra
	-- Extra al llegar a ese número de amigos (en total, desde siempre)
	Milestones = {
		[3] = { Spin = "SurvivorPremium" },
		[5] = { Boost = { Multiplier = 2, Minutes = 60 } },
		[10] = { Coins = 2000, Spin = "SkinPremium" },
	} :: { [number]: Reward },
	PromptText = "Come play SEE OR DIE with me!",
}

--------------------------------------------------------------------------------
-- Códigos (en MAYÚSCULAS; Expires = os.time UTC en que caduca, nil = nunca)
--------------------------------------------------------------------------------
RewardsConfig.Codes = {
	RELEASE = { Reward = { Coins = 300 } },
	SEEORDIE = { Reward = { Coins = 200, Boost = { Multiplier = 2, Minutes = 15 } } },
	WHISTLE = { Reward = { Coins = 150 } },
} :: { [string]: { Reward: Reward, Expires: number? } }

--------------------------------------------------------------------------------
-- Tutorial
--------------------------------------------------------------------------------
RewardsConfig.Tutorial = {
	Reward = { Coins = 500, Spin = "SurvivorNormal" } :: Reward,
}

-- Texto corto de un premio para la interfaz ("+300 coins · Coins x2 15 min")
function RewardsConfig.Describe(reward: Reward, spinNames: { [string]: string }?): string
	local parts: { string } = {}
	if reward.Coins then
		table.insert(parts, ("+%d coins"):format(reward.Coins))
	end
	if reward.Boost then
		table.insert(parts, ("Coins x%d · %d min"):format(reward.Boost.Multiplier, reward.Boost.Minutes))
	end
	if reward.Spin then
		local name = spinNames and spinNames[reward.Spin]
		table.insert(parts, name or "Free spin")
	end
	if reward.Item then
		table.insert(parts, reward.Item.Id)
	end
	if type((reward :: any).Items) == "table" then
		for _, item in (reward :: any).Items do
			table.insert(parts, tostring(item.Id))
		end
	end
	return table.concat(parts, " · ")
end

-- Icono (clave de AssetIds.Images) que representa un premio
function RewardsConfig.IconOf(reward: Reward): string
	if reward.Spin then
		return if string.find(reward.Spin, "Premium") then "IconLuckyBlock" else "IconWheel"
	elseif reward.Boost then
		return "IconClock"
	elseif reward.Item or (reward :: any).Items then
		return "IconGift"
	elseif reward.Coins and reward.Coins >= 500 then
		return "IconChest"
	end
	return "IconCoin"
end

return RewardsConfig
