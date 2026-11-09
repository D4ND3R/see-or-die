--[[
	AbilitiesConfig
	Tipo: ModuleScript
	Ruta: ReplicatedStorage > Shared > Modules > AbilitiesConfig

	Habilidades del inventario. Hay tres inventarios (Slots):
	  · General       → cualquier jugador, también en el lobby. Tecla E.
	  · Survivor      → solo los supervivientes durante la partida. Tecla Q.
	  · Blind         → solo el ciego durante la partida. Tecla Q.

	Cada jugador equipa una habilidad de cada inventario. Solo se pueden cambiar en el
	lobby (LoadoutService lo valida en el servidor) y se guardan en un DataStore.

	Campos de cada habilidad:
	  Category  · inventario al que pertenece
	  Name / Description · lo que se ve en el inventario
	  Icon      · clave de AssetIds.Images
	  Cooldown  · segundos (el servidor lo valida con una tolerancia de latencia)
	  Sound     · clave de SoundLibrary.Sfx que oye quien la usa
	  Vfx       · efecto de ReplicatedStorage > Assets > VFX > Gameplay
	  Noise     · ruido que oyen los demás (GameplayConfig.Noises); nil = silenciosa
	  (el resto de campos son propios de cada habilidad)
]]

local AbilitiesConfig = {}

AbilitiesConfig.Slots = {
	General = {
		Title = "Generales",
		Description = "Para todos, también en el lobby.",
		Keys = { Enum.KeyCode.E },
		GamepadKeys = { Enum.KeyCode.ButtonB },
		Default = "Dash",
		Order = { "Dash", "Leap", "Adrenaline" },
	},
	Survivor = {
		Title = "Supervivientes",
		Description = "Solo cuando eres superviviente.",
		Keys = { Enum.KeyCode.Q },
		GamepadKeys = { Enum.KeyCode.ButtonX },
		Default = "Decoy",
		Order = { "Decoy", "Stealth", "Shield" },
	},
	Blind = {
		Title = "Ciego",
		Description = "Solo cuando eres el ciego.",
		Keys = { Enum.KeyCode.Q },
		GamepadKeys = { Enum.KeyCode.ButtonX },
		Default = "Echo",
		Order = { "Echo", "Reveal", "Lunge" },
	},
}

-- Orden de las pestañas del inventario
AbilitiesConfig.SlotOrder = { "General", "Survivor", "Blind" }

AbilitiesConfig.Abilities = {
	----------------------------------------------------------------------------
	-- Generales
	----------------------------------------------------------------------------
	Dash = {
		Category = "General",
		Name = "Dash",
		Description = "Un impulso rápido en la dirección en la que te mueves.",
		Icon = "IconDash",
		Cooldown = 10,
		Sound = "Dash",
		Vfx = "DashBurst",
		VfxDirection = "Back", -- la estela sale hacia atrás
		Noise = "Dash",
		-- La física está en MovementConfig.Dash
	},
	Leap = {
		Category = "General",
		Name = "Supersalto",
		Description = "Un salto enorme hacia delante para subir o escapar.",
		Icon = "IconSpring",
		Cooldown = 14,
		Sound = "Leap",
		Vfx = "SpringJump",
		Noise = "Leap",
		Vertical = 58, -- studs/s hacia arriba
		Forward = 34, -- studs/s hacia delante
		Duration = 0.45,
	},
	Adrenaline = {
		Category = "General",
		Name = "Adrenalina",
		Description = "Corres un 35 % más rápido durante 4 segundos. No hace ruido.",
		Icon = "IconElectricity",
		Cooldown = 20,
		Sound = "Adrenaline",
		Vfx = "EnergyPickup",
		Duration = 4,
		SpeedMultiplier = 1.35,
	},

	----------------------------------------------------------------------------
	-- Supervivientes
	----------------------------------------------------------------------------
	Decoy = {
		Category = "Survivor",
		Name = "Señuelo",
		Description = "Lanza un silbido falso donde apuntas (hasta 45 studs) para despistar al ciego.",
		Icon = "IconBoombox",
		Cooldown = 18,
		Sound = "Decoy",
		Range = 45,
		-- El señuelo suena como un silbido normal y aparece en el indicador de todos
	},
	Stealth = {
		Category = "Survivor",
		Name = "Sigilo",
		Description = "Durante 6 segundos no dejas huellas ni se oyen tus pasos.",
		Icon = "IconShadow",
		Cooldown = 25,
		Sound = "StealthOn",
		Vfx = "ShadowVanish",
		Duration = 6,
	},
	Shield = {
		Category = "Survivor",
		Name = "Escudo",
		Description = "Bloquea el próximo golpe que recibas en los siguientes 4 segundos.",
		Icon = "IconShield",
		Cooldown = 30,
		Sound = "ShieldOn",
		Vfx = "ShieldActivate",
		Duration = 4,
	},

	----------------------------------------------------------------------------
	-- Ciego
	----------------------------------------------------------------------------
	Echo = {
		Category = "Blind",
		Name = "Eco",
		Description = "Un eco fuerte que revela el mapa y a los jugadores hasta 85 studs.",
		Icon = "IconSonar",
		Cooldown = 6,
		Sound = "Echo",
		Noise = "Echo",
		Range = 85,
	},
	Reveal = {
		Category = "Blind",
		Name = "Visión total",
		Description = "Ves el contorno de todos los jugadores a menos de 140 studs durante 3 segundos, incluso tras las paredes.",
		Icon = "IconVision",
		Cooldown = 30,
		Sound = "Reveal",
		Noise = "Reveal",
		Range = 140,
		Duration = 3,
	},
	Lunge = {
		Category = "Blind",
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
	},
}

-- Atributos del jugador con la habilidad equipada de cada inventario (los pone el servidor)
function AbilitiesConfig.AttributeFor(slot: string): string
	return "Ability_" .. slot
end

-- Habilidad equipada en un inventario (o la de por defecto si aún no ha cargado).
function AbilitiesConfig.GetEquipped(player: Player, slot: string): string
	local value = player:GetAttribute(AbilitiesConfig.AttributeFor(slot))
	local slotConfig = AbilitiesConfig.Slots[slot]
	if type(value) == "string" then
		local ability = AbilitiesConfig.Abilities[value]
		if ability and ability.Category == slot then
			return value
		end
	end
	return slotConfig.Default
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

-- Las habilidades solo se cambian fuera de la partida.
function AbilitiesConfig.CanChangeLoadout(player: Player): boolean
	local status = player:GetAttribute("Status")
	return status == nil or status == "lobby" or status == "noplay"
end

return AbilitiesConfig
