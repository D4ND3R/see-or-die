--[[
	AbilitiesConfig
	Tipo: ModuleScript
	Ruta: ReplicatedStorage > Settings > AbilitiesConfig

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
	  GroundFx    · efecto de rocas en el suelo de EffectsConfig (lo ve también quien la usa)
	  Cooldown    · segundos (el servidor lo valida con una tolerancia de latencia)
	  Handler     · qué código la ejecuta (por defecto su propio id); las del juggernaut
	                reutilizan los de otras con valores más fuertes
	  Sound / Vfx / VfxDirection · lo que ve y oye quien la usa (SoundLibrary / VFX)
	  Noise       · ruido que oyen los demás (GameplayConfig.Noises); nil = silenciosa
	  Hold        · true: hay que mantener la tecla HoldTime segundos (soltarla cancela)
	  Channel     · true: se pulsa una vez y carga HoldTime segundos sin poder cancelarla:
	                quieto e invulnerable, y todos lo ven (autodestrucción)
	  (el resto de campos son propios de cada habilidad)
]]

local TutorialConfig = require(script.Parent:WaitForChild("TutorialConfig"))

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
		Title = "Survivor",
		Description = "When you're not the Blind.",
		StarterOwned = { "Decoy", "Leap" },
		Default = { "Decoy", "Leap" },
	},
	Blind = {
		Title = "Blind",
		Description = "When you're the Blind (or everyone is).",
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
		Name = "Decoy",
		Description = "Throws a fake whistle where you aim (up to 45 studs) to fool the Blind.",
		Icon = "IconQuestion",
		Cooldown = 18,
		Sound = "Decoy",
		Range = 45,
	},
	Leap = {
		Category = "Survivor",
		Rarity = "Common",
		Name = "Super Jump",
		Description = "A huge forward leap to climb or escape.",
		Icon = "IconSpring",
		Cooldown = 14,
		Sound = "Leap",
		Vfx = "SpringJump",
		Noise = "Leap",
		GroundFx = "LeapGround", -- rocas al despegar (EffectsConfig)
		Vertical = 58,
		Forward = 34,
		Duration = 0.45,
	},
	Stealth = {
		Category = "Survivor",
		Rarity = "Uncommon",
		Name = "Stealth",
		Description = "For 6 seconds you leave no footprints and your steps make no sound.",
		Icon = "IconQuestion",
		Cooldown = 25,
		Sound = "StealthOn",
		Vfx = "ShadowVanish",
		Duration = 6,
	},
	Adrenaline = {
		Category = "Survivor",
		Rarity = "Uncommon",
		Name = "Adrenaline",
		Description = "Run 35% faster for 4 seconds. Makes no noise.",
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
		Name = "Bandage",
		Description = "Heal 35 health over 3 seconds.",
		Icon = "IconQuestion",
		Cooldown = 30,
		Sound = "Heal",
		Vfx = "HealBloom",
		Amount = 35,
		Duration = 3,
	},
	Grapple = {
		Category = "Survivor",
		Rarity = "Rare",
		Name = "Grapple",
		Description = "Fires a hook where you aim (up to 90 studs) and pulls you there.",
		Icon = "IconQuestion",
		Vfx = "StaffCast",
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
		Name = "Blink",
		Description = "Teleport 24 studs in the direction you're moving (not through walls).",
		Icon = "IconQuestion",
		Cooldown = 16,
		Sound = "Blink",
		Vfx = "PortalTravel",
		Noise = "Blink",
		Distance = 24,
	},
	Shield = {
		Category = "Survivor",
		Rarity = "Epic",
		Name = "Shield",
		Description = "For 5 seconds no damage can hurt you. Everyone sees the blue barrier, the Blind too.",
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
		Description = "Blocks the next melee hit, charge or tag that lands within half a second: the attacker is knocked back and stunned, you get a speed boost and Parry recharges almost instantly. Miss it and the next hit stuns you.",
		Icon = "IconQuestion",
		Vfx = "ShieldActivate",
		Cooldown = 18,
		Sound = "ParryReady",
		Window = 0.5, -- segundos en los que el parry funciona (desde que pulsas la tecla)
		LatencyGrace = 0.12, -- margen extra por la latencia del atacante
		MaxRewind = 0.35, -- hasta cuánto antes de llegar al servidor se acepta la pulsación
		FailWindow = 1, -- después: si te golpean, además del daño te inmovilizan
		AttackerStun = 2.5,
		AttackerKnockback = 55,
		FailStun = 1.5,
		SpeedBoost = 1.35,
		SpeedBoostTime = 3,
		SuccessCooldown = 3, -- si aciertas, el cooldown que queda pasa a ser este
	},
	Ghost = {
		Category = "Survivor",
		Rarity = "Legendary",
		Name = "Ghost",
		Description = "For 6 seconds the Blind can't detect you: no footprints, steps, echo or whistles. You also run 20% faster.",
		Icon = "IconQuestion",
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
		Name = "Lunge",
		Description = "A huge lunge in the direction you're facing.",
		Icon = "IconQuestion",
		Cooldown = 12,
		Sound = "Lunge",
		Vfx = "BlindRage",
		VfxDirection = "Back",
		Noise = "Lunge",
		GroundFx = "LungeTrail",
		Speed = 135,
		Duration = 0.38,
		ContactDamage = 0,
	},
	Mine = {
		Category = "Blind",
		Rarity = "Common",
		Name = "Mine",
		Description = "Drops a mine at your feet. It explodes when an enemy gets close (40 damage). Max 3.",
		Icon = "IconQuestion",
		Vfx = "LandingDust",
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
		Name = "Scream",
		Description = "A scream that slows enemies within 30 studs by 40% for 3 seconds.",
		Icon = "IconQuestion",
		Vfx = "SonarPulse",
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
		Name = "Stomp",
		Description = "Slam the ground: knocks back enemies within 18 studs and deals 10 damage.",
		Icon = "IconQuestion",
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
		Name = "True Sight",
		Description = "See the outline of every enemy within 140 studs for 3 seconds, even through walls.",
		Icon = "IconQuestion",
		Vfx = "SonarPulse",
		Cooldown = 30,
		Sound = "Reveal",
		Noise = "Reveal",
		Range = 140,
		Duration = 3,
	},
	SelfDestruct = {
		Category = "Blind",
		Rarity = "Epic",
		Name = "Self-Destruct",
		Description = "Press to start a 5-second countdown: you can't move, but nothing can hurt you and everyone sees it coming. Then a huge explosion deals 75 damage to nearby enemies. You survive.",
		Icon = "IconFire",
		Cooldown = 60,
		Sound = "SelfDestructCharge",
		Noise = "SelfDestruct",
		Channel = true, -- se pulsa una vez y carga HoldTime segundos; no se puede cancelar
		HoldTime = 5,
		ExplosionScale = 2, -- tamaño de la explosión respecto a la del RPG
		Radius = 22,
		Damage = 75,
		Knockback = 80,
	},
	Terminator = {
		Category = "Blind",
		Rarity = "Legendary",
		Name = "Terminator",
		Description = "Marks every enemy in red for 15 seconds. Everyone sees the marks, including them.",
		Icon = "IconQuestion",
		Vfx = "BlindRage",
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
		Name = "Brutal Charge",
		Description = "An unstoppable charge that deals 30 damage to anyone you run over.",
		Icon = "IconQuestion",
		Cooldown = 7,
		Sound = "Lunge",
		Vfx = "BlindRage",
		VfxDirection = "Back",
		Noise = "Lunge",
		GroundFx = "ChargeTrail",
		Speed = 165,
		Duration = 0.42,
		ContactDamage = 30,
	},
	JuggernautSmash = {
		Category = "Juggernaut",
		Rarity = "Legendary",
		Handler = "Stomp",
		Name = "Earthquake",
		Description = "A massive stomp: 30 damage and a big knockback within 26 studs.",
		Icon = "IconQuestion",
		Cooldown = 12,
		Sound = "Stomp",
		Vfx = "MaceSlam",
		Noise = "Stomp",
		Effect = "Earthquake", -- EffectsConfig (el pisotón normal usa "Stomp")
		Radius = 26,
		Damage = 30,
		Knockback = 90,
	},
	JuggernautRoar = {
		Category = "Juggernaut",
		Rarity = "Legendary",
		Handler = "Terminator",
		Name = "Roar",
		Description = "Marks every enemy for 8 seconds.",
		Icon = "IconSkull",
		Vfx = "BlindRage",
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
	-- En el tutorial se practica con las de TutorialConfig (aunque no las tengas equipadas)
	if player:GetAttribute("InTutorial") == true then
		return table.clone(TutorialConfig.Abilities)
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
