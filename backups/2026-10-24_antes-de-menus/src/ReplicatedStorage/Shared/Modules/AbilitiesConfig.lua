--[[
	AbilitiesConfig
	Tipo: ModuleScript
	Ruta: ReplicatedStorage > Shared > Modules > AbilitiesConfig

	Habilidades. Hay dos inventarios (Slots): Supervivientes y Ciego. Cada jugador lleva
	a la partida MaxEquipped habilidades de cada inventario (una más con el pase
	"3 Habilidades") y solo puede cambiarlas en el lobby. Las teclas son las de SlotKeys
	(Q, R, T) en el orden en que las equipó.

	El dash ya no es una habilidad: es parte del movimiento (MovementConfig.Dash, tecla E).
	El eco tampoco: el ciego ya lo hace solo (GameplayConfig.BlindVision.AutoPulse).

	Solo se ven en el inventario las habilidades que el jugador tiene. Se consiguen en la
	tienda (giros y tienda diaria). StarterOwned: las que tiene todo el mundo.

	Campos de cada habilidad:
	  Category    · "Survivor", "Blind" o "Juggernaut" (esta no se puede tener: la da el modo)
	  Name / Description · lo que se ve en el inventario
	  Icon        · clave de AssetIds.Images
	  Rarity      · Common, Uncommon, Rare, Epic, Legendary (Rarity.lua). Mejor = más rara
	  Cooldown    · segundos (el servidor lo valida con una tolerancia de latencia)
	  Handler     · qué código la ejecuta (por defecto su propio id); las del juggernaut
	                reutilizan los de otras con valores más fuertes
	  Sound / Vfx / VfxDirection · lo que ve y oye quien la usa (SoundLibrary / VFX)
	  Noise       · ruido que oyen los demás (GameplayConfig.Noises); nil = silenciosa
	  Hold        · true: hay que mantener la tecla HoldTime segundos (autodestrucción)
	  (el resto de campos son propios de cada habilidad)
]]

local AbilitiesConfig = {}

AbilitiesConfig.MaxEquipped = 2
AbilitiesConfig.MaxEquippedWithPass = 3 -- pase "3 Habilidades" (ShopConfig.Gamepasses.ThreeAbilities)

-- Teclas de cada posición del loadout
AbilitiesConfig.SlotKeys = {
	{ Key = Enum.KeyCode.Q, Gamepad = Enum.KeyCode.ButtonX },
	{ Key = Enum.KeyCode.R, Gamepad = Enum.KeyCode.ButtonR1 },
	{ Key = Enum.KeyCode.T, Gamepad = Enum.KeyCode.ButtonL1 },
}

AbilitiesConfig.Slots = {
	Survivor = {
		Title = "Superviviente",
		Description = "Cuando no eres el ciego.",
		StarterOwned = { "Decoy", "Leap" },
		Default = { "Decoy", "Leap" },
	},
	Blind = {
		Title = "Ciego",
		Description = "Cuando eres el ciego (o todos lo sois).",
		StarterOwned = { "Lunge", "Mine" },
		Default = { "Lunge", "Mine" },
	},
}

-- Orden de las secciones del inventario
AbilitiesConfig.SlotOrder = { "Survivor", "Blind" }

AbilitiesConfig.Abilities = {
	----------------------------------------------------------------------------
	-- Supervivientes
	----------------------------------------------------------------------------
	Decoy = {
		Category = "Survivor",
		Rarity = "Common",
		Name = "Señuelo",
		Description = "Lanza un silbido falso donde apuntas (hasta 45 studs) para despistar al ciego.",
		Icon = "IconBoombox",
		Cooldown = 18,
		Sound = "Decoy",
		Range = 45,
	},
	Leap = {
		Category = "Survivor",
		Rarity = "Common",
		Name = "Supersalto",
		Description = "Un salto enorme hacia delante para subir o escapar.",
		Icon = "IconSpring",
		Cooldown = 14,
		Sound = "Leap",
		Vfx = "SpringJump",
		Noise = "Leap",
		Vertical = 58,
		Forward = 34,
		Duration = 0.45,
	},
	Stealth = {
		Category = "Survivor",
		Rarity = "Uncommon",
		Name = "Sigilo",
		Description = "Durante 6 segundos no dejas huellas ni se oyen tus pasos.",
		Icon = "IconShadow",
		Cooldown = 25,
		Sound = "StealthOn",
		Vfx = "ShadowVanish",
		Duration = 6,
	},
	Adrenaline = {
		Category = "Survivor",
		Rarity = "Uncommon",
		Name = "Adrenalina",
		Description = "Corres un 35 % más rápido durante 4 segundos y no gastas energía. No hace ruido.",
		Icon = "IconElectricity",
		Cooldown = 20,
		Sound = "Adrenaline",
		Vfx = "EnergyPickup",
		Duration = 4,
		SpeedMultiplier = 1.35,
	},
	Heal = {
		Category = "Survivor",
		Rarity = "Uncommon",
		Name = "Vendaje",
		Description = "Recuperas 35 de vida en 3 segundos.",
		Icon = "IconPotion",
		Cooldown = 30,
		Sound = "Heal",
		Vfx = "HealBloom",
		Amount = 35,
		Duration = 3,
	},
	Grapple = {
		Category = "Survivor",
		Rarity = "Rare",
		Name = "Gancho",
		Description = "Lanza un gancho hacia donde apuntas (hasta 90 studs) y te impulsa hasta allí.",
		Icon = "IconMagnet",
		Cooldown = 12,
		Sound = "Grapple",
		Noise = "Grapple",
		Range = 90,
		PullSpeed = 85,
		MaxTime = 1.4,
	},
	Blink = {
		Category = "Survivor",
		Rarity = "Rare",
		Name = "Parpadeo",
		Description = "Te teletransportas 24 studs hacia donde te mueves (sin atravesar paredes).",
		Icon = "IconTeleporter",
		Cooldown = 16,
		Sound = "Blink",
		Vfx = "PortalTravel",
		Noise = "Blink",
		Distance = 24,
	},
	Shield = {
		Category = "Survivor",
		Rarity = "Epic",
		Name = "Escudo",
		Description = "Durante 5 segundos ningún daño te afecta. Todos ven la barrera azul, también el ciego.",
		Icon = "IconShield",
		Cooldown = 35,
		Sound = "ShieldOn",
		Vfx = "ShieldActivate",
		Duration = 5,
	},
	Parry = {
		Category = "Survivor",
		Rarity = "Epic",
		Name = "Parry",
		Description = "Bloquea el siguiente golpe del ciego si llega en medio segundo: lo aturdes y ganas velocidad. Si fallas y te golpea, te quedas inmovilizado.",
		Icon = "IconSword",
		Cooldown = 18,
		Sound = "ParryReady",
		Window = 0.5, -- segundos en los que el parry funciona
		FailWindow = 1, -- después: si te golpean, además del daño te inmovilizan
		AttackerStun = 2.5,
		FailStun = 1.5,
		SpeedBoost = 1.35,
		SpeedBoostTime = 3,
	},
	Ghost = {
		Category = "Survivor",
		Rarity = "Legendary",
		Name = "Fantasma",
		Description = "Durante 6 segundos el ciego no puede detectarte: ni huellas, ni pasos, ni eco, ni silbidos. Además corres un 20 % más.",
		Icon = "IconAura",
		Cooldown = 45,
		Sound = "StealthOn",
		Vfx = "ShadowVanish",
		Duration = 6,
		SpeedMultiplier = 1.2,
	},

	----------------------------------------------------------------------------
	-- Ciego
	----------------------------------------------------------------------------
	Lunge = {
		Category = "Blind",
		Rarity = "Common",
		Name = "Embestida",
		Description = "Una embestida enorme hacia donde miras.",
		Icon = "IconBlindfold",
		Cooldown = 12,
		Sound = "Lunge",
		Vfx = "BlindRage",
		VfxDirection = "Back",
		Noise = "Lunge",
		Speed = 135,
		Duration = 0.38,
		ContactDamage = 0,
	},
	Mine = {
		Category = "Blind",
		Rarity = "Common",
		Name = "Mina",
		Description = "Pone una mina a tus pies. Explota cuando un enemigo se acerca (40 de daño). Máximo 3.",
		Icon = "IconBomb",
		Cooldown = 15,
		Sound = "MinePlace",
		MaxActive = 3,
		ArmTime = 1.5,
		TriggerRadius = 5,
		BlastRadius = 11,
		Damage = 40,
		Knockback = 55,
		Lifetime = 60,
	},
	Scream = {
		Category = "Blind",
		Rarity = "Uncommon",
		Name = "Grito",
		Description = "Un grito que ralentiza un 40 % a los enemigos a menos de 30 studs durante 3 segundos.",
		Icon = "IconSonar",
		Cooldown = 22,
		Sound = "Scream",
		Noise = "Scream",
		Radius = 30,
		SlowMultiplier = 0.6,
		Duration = 3,
	},
	Stomp = {
		Category = "Blind",
		Rarity = "Uncommon",
		Name = "Pisotón",
		Description = "Golpeas el suelo: empuja a los enemigos a menos de 18 studs y les hace 10 de daño.",
		Icon = "IconMountains",
		Cooldown = 16,
		Sound = "Stomp",
		Vfx = "MaceSlam",
		Noise = "Stomp",
		Radius = 18,
		Damage = 10,
		Knockback = 60,
	},
	Reveal = {
		Category = "Blind",
		Rarity = "Rare",
		Name = "Visión total",
		Description = "Ves el contorno de todos los enemigos a menos de 140 studs durante 3 segundos, incluso tras las paredes.",
		Icon = "IconVision",
		Cooldown = 30,
		Sound = "Reveal",
		Noise = "Reveal",
		Range = 140,
		Duration = 3,
	},
	SelfDestruct = {
		Category = "Blind",
		Rarity = "Epic",
		Name = "Autodestrucción",
		Description = "Mantén la tecla 5 segundos sin moverte: una gran explosión hace 75 de daño a los enemigos cercanos. Tú sobrevives.",
		Icon = "IconFire",
		Cooldown = 60,
		Sound = "SelfDestructCharge",
		Noise = "SelfDestruct",
		Hold = true,
		HoldTime = 5,
		Radius = 22,
		Damage = 75,
		Knockback = 80,
	},
	Terminator = {
		Category = "Blind",
		Rarity = "Legendary",
		Name = "Terminator",
		Description = "Marca en rojo a todos los enemigos durante 15 segundos. Todos ven las marcas, también ellos.",
		Icon = "IconTarget",
		Cooldown = 75,
		Sound = "Terminator",
		Noise = "Terminator",
		Duration = 15,
	},

	----------------------------------------------------------------------------
	-- Juggernaut (las da el modo de juego, no se pueden comprar)
	----------------------------------------------------------------------------
	JuggernautCharge = {
		Category = "Juggernaut",
		Rarity = "Legendary",
		Handler = "Lunge",
		Name = "Carga brutal",
		Description = "Una embestida imparable que hace 30 de daño a quien atropellas.",
		Icon = "IconLightning",
		Cooldown = 7,
		Sound = "Lunge",
		Vfx = "BlindRage",
		VfxDirection = "Back",
		Noise = "Lunge",
		Speed = 165,
		Duration = 0.42,
		ContactDamage = 30,
	},
	JuggernautSmash = {
		Category = "Juggernaut",
		Rarity = "Legendary",
		Handler = "Stomp",
		Name = "Terremoto",
		Description = "Un pisotón enorme: 30 de daño y un gran empujón a 26 studs.",
		Icon = "IconHammer",
		Cooldown = 12,
		Sound = "Stomp",
		Vfx = "MaceSlam",
		Noise = "Stomp",
		Radius = 26,
		Damage = 30,
		Knockback = 90,
	},
	JuggernautRoar = {
		Category = "Juggernaut",
		Rarity = "Legendary",
		Handler = "Terminator",
		Name = "Rugido",
		Description = "Marca a todos los enemigos durante 8 segundos.",
		Icon = "IconSkull",
		Cooldown = 35,
		Sound = "Terminator",
		Noise = "Terminator",
		Duration = 8,
	},
}

-- Habilidades que impone un modo a un rol (en lugar de las equipadas)
AbilitiesConfig.ModeOverrides = {
	Juggernaut = {
		blind = { "JuggernautCharge", "JuggernautSmash", "JuggernautRoar" },
	},
}

-- Código que ejecuta una habilidad
function AbilitiesConfig.HandlerOf(abilityId: string): string
	local ability = AbilitiesConfig.Abilities[abilityId]
	return ability and ability.Handler or abilityId
end

-- Inventario del rol actual: "Blind", "Survivor" o nil si no está en partida.
function AbilitiesConfig.GetRoleSlot(player: Player): string?
	if player:GetAttribute("Status") ~= "game" or player:GetAttribute("Alive") ~= true then
		return nil
	end
	local role = player:GetAttribute("Role")
	if role == "blind" then
		return "Blind"
	elseif role == "survivor" then
		return "Survivor"
	end
	return nil
end

-- Máximo de habilidades por inventario para quien tiene (o no) el pase.
function AbilitiesConfig.MaxFor(hasPass: boolean): number
	return if hasPass then AbilitiesConfig.MaxEquippedWithPass else AbilitiesConfig.MaxEquipped
end

-- Habilidades activas ahora mismo (en orden de tecla). loadout: { Survivor = {...}, Blind = {...} }
-- del jugador (el servidor lo tiene en DataService; el cliente en su DataController).
function AbilitiesConfig.GetActive(player: Player, loadout: { [string]: { string } }?, hasPass: boolean): { string }
	local slot = AbilitiesConfig.GetRoleSlot(player)
	if not slot then
		return {}
	end
	local mode = workspace:GetAttribute("RoundMode")
	local overrides = type(mode) == "string" and AbilitiesConfig.ModeOverrides[mode]
	local role = player:GetAttribute("Role")
	if overrides and type(role) == "string" and overrides[role] then
		return table.clone(overrides[role])
	end
	local list = loadout and loadout[slot] or AbilitiesConfig.Slots[slot].Default
	local result = {}
	for index = 1, math.min(#list, AbilitiesConfig.MaxFor(hasPass)) do
		local ability = AbilitiesConfig.Abilities[list[index]]
		if ability and ability.Category == slot then
			table.insert(result, list[index])
		end
	end
	return result
end

-- Las habilidades solo se cambian fuera de la partida.
function AbilitiesConfig.CanChangeLoadout(player: Player): boolean
	local status = player:GetAttribute("Status")
	return status == nil or status == "lobby" or status == "noplay"
end

return AbilitiesConfig
