--!strict
--[[
	WeaponsConfig
	Tipo: ModuleScript
	Ruta: ReplicatedStorage > Shared > Modules > WeaponsConfig

	Lo leen el servidor (WeaponModule: daño, cooldown, hitbox, disparos) y los clientes
	(WeaponClient: animación, sonido y efectos inmediatos; inventario de armas). La clave
	debe coincidir con el nombre de la Tool en ServerStorage > Weapons.

	Qué arma usa cada jugador lo elige él en su inventario de armas (solo ve las que tiene);
	qué roles reciben arma lo decide cada modo de juego (GameModes).

	Kind:
	  "Melee"       golpe con hitbox delante del personaje (Clips en combo)
	  "Hitscan"     disparo instantáneo de Pellets perdigones con dispersión (escopeta)
	  "Projectile"  proyectil que explota al chocar (bazuca)

	Clips: KeyframeSequences de ReplicatedStorage > Shared > Animations, encadenados en
	combo. SwingSounds/FireSound: claves de SoundLibrary.Sfx (o AudioConfig.Fallbacks).
	SwingVfx/MuzzleVfx/ImpactVfx: efectos de ReplicatedStorage > Assets > VFX > Gameplay.
	HitEffect: efecto de EffectsConfig al acertar. Icon: AssetIds.Images.
	Knockback: empujón al acertar (studs/s). En el modo Rey nadie hace daño: solo empuja.
]]

export type WeaponSettings = {
	DisplayName: string,
	Description: string,
	Kind: string,
	Rarity: string,
	Order: number,
	Icon: string,
	StarterOwned: boolean?,
	Damage: number,
	Cooldown: number, -- s entre ataques
	Knockback: number,
	-- Melee
	HitboxSize: Vector3,
	HitboxOffset: CFrame, -- relativo al HumanoidRootPart (-Z = delante)
	HitboxDelay: number, -- s desde el inicio del golpe hasta que la hitbox se activa
	HitboxDuration: number,
	Clips: { string },
	AnimationSpeed: number,
	ComboResetTime: number,
	SwingSounds: { string },
	SwingVfx: string?,
	HitEffect: string,
	-- Hitscan / Projectile
	Pellets: number?,
	Spread: number?, -- grados
	Range: number?,
	ProjectileSpeed: number?,
	BlastRadius: number?,
	FireSound: string?,
	MuzzleVfx: string?,
	ImpactVfx: string?,
}

local NO_HITBOX = Vector3.new(1, 1, 1)

local WeaponsConfig: { [string]: WeaponSettings } = {
	Puno = table.freeze({
		DisplayName = "Puño limpio",
		Description = "Tus puños. Rápidos y débiles, pero empujan.",
		Kind = "Melee",
		Rarity = "Common",
		Order = 1,
		Icon = "IconFists",
		StarterOwned = true,
		Damage = 14,
		Cooldown = 0.55,
		Knockback = 28,
		HitboxSize = Vector3.new(4, 4.5, 4.5),
		HitboxOffset = CFrame.new(0, 0, -2.6),
		HitboxDelay = 0.1,
		HitboxDuration = 0.15,
		-- PLACEHOLDER: no hay clips de puñetazo; se usan los del bastón
		Clips = table.freeze({ "Attack4", "Attack5" }),
		AnimationSpeed = 1.5,
		ComboResetTime = 1.2,
		SwingSounds = table.freeze({ "PunchSwing" }),
		SwingVfx = nil,
		HitEffect = "PunchHit",
	}),

	Espada = table.freeze({
		DisplayName = "Espada",
		Description = "La espada de siempre: buen daño y combo de tres golpes.",
		Kind = "Melee",
		Rarity = "Uncommon",
		Order = 2,
		Icon = "IconKatana",
		StarterOwned = true,
		Damage = 34,
		Cooldown = 1.1,
		Knockback = 12,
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
	}),

	Baston = table.freeze({
		DisplayName = "Bastón",
		Description = "Golpes rápidos y largos con poco daño.",
		Kind = "Melee",
		Rarity = "Common",
		Order = 3,
		Icon = "IconStaff",
		Damage = 16,
		Cooldown = 0.75,
		Knockback = 20,
		HitboxSize = Vector3.new(4, 4, 6),
		HitboxOffset = CFrame.new(0, 0, -3.4),
		HitboxDelay = 0.12,
		HitboxDuration = 0.18,
		Clips = table.freeze({ "Attack4", "Attack5" }),
		AnimationSpeed = 1.1,
		ComboResetTime = 1.4,
		SwingSounds = table.freeze({ "StaffSwing" }),
		SwingVfx = "BranchSweep",
		HitEffect = "StaffHit",
	}),

	Martillo = table.freeze({
		DisplayName = "Martillo",
		Description = "Lento pero demoledor: 45 de daño y un gran empujón.",
		Kind = "Melee",
		Rarity = "Rare",
		Order = 4,
		Icon = "IconMace",
		Damage = 45,
		Cooldown = 1.6,
		Knockback = 70,
		HitboxSize = Vector3.new(6, 6, 6.5),
		HitboxOffset = CFrame.new(0, 0, -3.6),
		HitboxDelay = 0.28,
		HitboxDuration = 0.2,
		Clips = table.freeze({ "Attack2", "Attack3" }),
		AnimationSpeed = 0.9,
		ComboResetTime = 2,
		SwingSounds = table.freeze({ "StaffSwing" }),
		SwingVfx = "MaceSlam",
		HitEffect = "HammerHit",
	}),

	Escopeta = table.freeze({
		DisplayName = "Escopeta",
		Description = "6 perdigones de 9 de daño. Devastadora de cerca.",
		Kind = "Hitscan",
		Rarity = "Epic",
		Order = 5,
		Icon = "IconPistol",
		Damage = 9, -- por perdigón
		Cooldown = 1.3,
		Knockback = 8, -- por perdigón
		HitboxSize = NO_HITBOX,
		HitboxOffset = CFrame.new(),
		HitboxDelay = 0,
		HitboxDuration = 0,
		Clips = table.freeze({}),
		AnimationSpeed = 1,
		ComboResetTime = 1,
		SwingSounds = table.freeze({}),
		HitEffect = "GunHit",
		Pellets = 6,
		Spread = 7,
		Range = 60,
		FireSound = "Shotgun",
		MuzzleVfx = "PistolMuzzle",
		ImpactVfx = "BulletImpact",
	}),

	Bazuca = table.freeze({
		DisplayName = "Bazuca",
		Description = "Un cohete que explota al chocar: hasta 70 de daño en 12 studs.",
		Kind = "Projectile",
		Rarity = "Legendary",
		Order = 6,
		Icon = "IconRocket",
		Damage = 70,
		Cooldown = 3.5,
		Knockback = 80,
		HitboxSize = NO_HITBOX,
		HitboxOffset = CFrame.new(),
		HitboxDelay = 0,
		HitboxDuration = 0,
		Clips = table.freeze({}),
		AnimationSpeed = 1,
		ComboResetTime = 1,
		SwingSounds = table.freeze({}),
		HitEffect = "Explosion",
		Range = 300,
		ProjectileSpeed = 95,
		BlastRadius = 12,
		FireSound = "RocketLaunch",
		MuzzleVfx = "FireBurst",
		ImpactVfx = "FireBurst",
	}),
}

return table.freeze(WeaponsConfig)
