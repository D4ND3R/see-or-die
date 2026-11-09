--!strict
--[[
	WeaponsConfig
	Tipo: ModuleScript
	Ruta: ReplicatedStorage > Shared > Modules > WeaponsConfig

	Lo leen el servidor (WeaponModule: daño, cooldown, hitbox) y los clientes
	(WeaponClient: animación y sonido inmediatos). La clave debe coincidir con el nombre
	de la Tool en ServerStorage > Weapons. Qué rol recibe cada arma se elige en
	ServerScriptService > Server > Main (WEAPON_BY_ROLE).

	Clips: nombres de KeyframeSequence en ReplicatedStorage > Shared > Animations; se
	encadenan en combo y el combo vuelve al primero tras ComboResetTime sin atacar.
	SwingSounds/SwingVfx: lo que ven y oyen todos al golpear (uno por golpe del combo, en
	ciclo). HitEffect: efecto de EffectsConfig al acertar. Icon: AssetIds.Images (icono
	de la barra de herramientas).
]]

export type WeaponSettings = {
	DisplayName: string,
	Damage: number,
	Cooldown: number, -- s entre ataques
	HitboxSize: Vector3,
	HitboxOffset: CFrame, -- relativo al HumanoidRootPart (-Z = delante)
	HitboxDelay: number, -- s desde el inicio del golpe hasta que la hitbox se activa
	HitboxDuration: number,
	Clips: { string },
	AnimationSpeed: number,
	ComboResetTime: number,
	SwingSounds: { string },
	SwingVfx: string,
	HitEffect: string,
	Icon: string,
}

local WeaponsConfig: { [string]: WeaponSettings } = {
	Espada = table.freeze({
		DisplayName = "Espada",
		Damage = 34,
		Cooldown = 1.1,
		HitboxSize = Vector3.new(5, 5, 6),
		HitboxOffset = CFrame.new(0, 0, -3.5),
		HitboxDelay = 0.15,
		HitboxDuration = 0.2,
		Clips = table.freeze({ "Attack1", "Attack2", "Attack3" }),
		AnimationSpeed = 1.2,
		ComboResetTime = 1.6,
		SwingSounds = table.freeze({ "SwordSwing1", "SwordSwing2" }),
		SwingVfx = "KatanaSlash",
		HitEffect = "SwordHit",
		Icon = "IconKatana",
	}),

	Baston = table.freeze({
		DisplayName = "Bastón",
		Damage = 12,
		Cooldown = 0.8,
		HitboxSize = Vector3.new(4, 4, 5),
		HitboxOffset = CFrame.new(0, 0, -3),
		HitboxDelay = 0.12,
		HitboxDuration = 0.18,
		Clips = table.freeze({ "Attack4", "Attack5" }),
		AnimationSpeed = 1.1,
		ComboResetTime = 1.4,
		SwingSounds = table.freeze({ "StaffSwing" }),
		SwingVfx = "BranchSweep",
		HitEffect = "StaffHit",
		Icon = "IconStaff",
	}),
}

return table.freeze(WeaponsConfig)
