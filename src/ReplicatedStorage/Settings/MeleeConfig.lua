--[[
	MeleeConfig
	Tipo: ModuleScript
	Ruta: ReplicatedStorage > Settings > MeleeConfig

	Combate cuerpo a cuerpo (MeleeService en el servidor, MeleeClient en el cliente). Es el
	sistema de puños de Rufus14 adaptado al juego: TODAS las armas cuerpo a cuerpo lo usan
	(puños, espada, bastón y martillo); cada una cambia aquí su daño, alcance, qué golpes
	encadena y a qué velocidad. Las poses están en Shared > Modules > MeleePoses.

	Controles (los mismos para todas las armas):
	  Clic / toque / R2   golpe (mantén pulsado para encadenar el combo)
	  X / L2              bloquear: 1 s sin recibir daño; si te golpean, esquivas
	  V                   contraataque: si un enemigo te golpea cuerpo a cuerpo de cerca en
	                      esa ventana, le devuelves el golpe y lo tumbas
	  Z                   patada rápida (empuja lejos)
	  Y                   patada fuerte (más daño, más lenta)
	En móvil salen botones para bloquear, contraatacar y patear.
	Las teclas Q/R/T (habilidades), E (dash), C (slide), F (arma) y G (emotes) ya están
	ocupadas, por eso las del combate son X, V, Z e Y. Con mando: LT bloquea y,
	manteniendo LT, RT = contraataque, RB = patada, LB = patada fuerte (MeleeClient).

	Golpes (Swings): se encadenan en orden.
	  Limb     extremidad que golpea: con los puños es la que lleva la hitbox; con un arma
	           la hitbox va en el arma (HitParts) y Limb solo decide la estela
	  Pose     pose de MeleePoses (swing1..swing4)
	  Speed    multiplicador de duración de la animación (más bajo = más rápido); la hitbox
	           dura 1.35 × Speed s y el golpe siguiente se puede dar a los 1.45 × Speed s
	Hitbox: "Limbs" (puntos en brazos y piernas) o "Weapon" (puntos a lo largo de HitParts).
	Reach: distancia máxima (studs) entre lo que golpea y lo golpeado que acepta el servidor.
]]

local MeleeConfig = {}

MeleeConfig.Keys = {
	Block = { Enum.KeyCode.X, Enum.KeyCode.ButtonL2 },
	Counter = { Enum.KeyCode.V },
	Kick = { Enum.KeyCode.Z },
	HeavyKick = { Enum.KeyCode.Y },
}

-- Movimientos comunes (cada arma puede cambiar cualquiera de estos valores)
local DEFAULTS = {
	HeadMultiplier = 1.15, -- daño extra a la cabeza (y la aturde un momento)
	HeadStun = 0.6,
	Knockback = 10,
	Block = {
		Duration = 1, -- s que dura el bloqueo
		SpeedMultiplier = 0.3, -- velocidad mientras bloqueas
		Immunity = 0.4, -- s sin daño después de esquivar un golpe
		Cooldown = 0.5,
	},
	Counter = {
		Window = 0.7, -- s en los que un golpe cercano activa el contraataque
		Range = 8, -- studs hasta el atacante
		Damage = 10,
		Knockback = 30,
		Stun = 1.2,
		FailCooldown = 5, -- s de espera si no te golpearon (falló)
		SpeedMultiplier = 0.1,
	},
	Kick = { -- patada rápida (pierna derecha)
		DamageMultiplier = 1.15,
		Knockback = 20,
		Stun = 0.5,
		Cooldown = 1,
		HitboxTime = 0.45,
		SpeedMultiplier = 0.15,
	},
	HeavyKick = { -- patada fuerte (pierna izquierda)
		DamageMultiplier = 1.25,
		Knockback = 13,
		Stun = 1,
		Cooldown = 1.5,
		HitboxTime = 0.5,
		SpeedMultiplier = 0.15,
	},
}

MeleeConfig.Weapons = {
	Puno = {
		Damage = 20,
		Reach = 8,
		Hitbox = "Limbs",
		HitEffect = "PunchHit",
		Swings = {
			{ Limb = "Right Arm", Pose = "swing1", Speed = 0.28 },
			{ Limb = "Left Arm", Pose = "swing2", Speed = 0.28 },
			{ Limb = "Right Arm", Pose = "swing3", Speed = 0.3 },
			{ Limb = "Left Arm", Pose = "swing4", Speed = 0.3 },
		},
	},
	Espada = {
		Damage = 34,
		Reach = 10,
		Knockback = 12,
		Hitbox = "Weapon",
		HitParts = { "Blade" },
		HitEffect = "SwordHit",
		Swings = {
			{ Limb = "Right Arm", Pose = "swing1", Speed = 0.36 },
			{ Limb = "Right Arm", Pose = "swing3", Speed = 0.4 },
		},
	},
	Baston = {
		Damage = 16,
		Reach = 11,
		Knockback = 20,
		Hitbox = "Weapon",
		HitParts = { "Handle", "Cap" },
		HitEffect = "StaffHit",
		Swings = {
			{ Limb = "Right Arm", Pose = "swing3", Speed = 0.3 },
			{ Limb = "Right Arm", Pose = "swing1", Speed = 0.3 },
		},
	},
	Martillo = {
		Damage = 45,
		Reach = 10,
		Knockback = 45,
		HeadStun = 1,
		Hitbox = "Weapon",
		HitParts = { "Head", "Shaft" },
		HitEffect = "HammerHit",
		Swings = {
			{ Limb = "Right Arm", Pose = "swing1", Speed = 0.55 },
			{ Limb = "Right Arm", Pose = "swing3", Speed = 0.6 },
		},
	},
}

-- Rellena lo que no ponga cada arma con los valores comunes
local function fill(target: { [string]: any }, defaults: { [string]: any })
	for key, value in defaults do
		if target[key] == nil then
			target[key] = if type(value) == "table" then table.clone(value) else value
		elseif type(value) == "table" and type(target[key]) == "table" then
			fill(target[key], value)
		end
	end
end

for _, weapon in MeleeConfig.Weapons do
	fill(weapon, DEFAULTS)
end

function MeleeConfig.Get(weaponName: string): { [string]: any }?
	return MeleeConfig.Weapons[weaponName]
end

return MeleeConfig
