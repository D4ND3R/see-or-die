--!strict
--[[
	WeaponsConfig
	Tipo: ModuleScript
	Ruta: ReplicatedStorage > Settings > WeaponsConfig

	Lo leen el servidor (WeaponModule: daño, cooldown, hitbox, disparos) y los clientes
	(WeaponClient: animación, sonido y efectos inmediatos; inventario de armas). La clave
	debe coincidir con el nombre de la Tool en ServerStorage > Weapons.

	Qué arma usa cada jugador lo elige él en su inventario de armas (solo ve las que tiene);
	qué roles reciben arma lo decide cada modo de juego (GameModes).

	Kind:
	  "Melee"       combate cuerpo a cuerpo común (MeleeService). Daño, alcance, golpes y
	                velocidades están en Settings > MeleeConfig; aquí solo cuenta lo de la
	                tienda e inventario (nombre, rareza, icono...). Los campos de hitbox,
	                Clips, Cooldown, Damage y sonidos de estas armas ya no se usan.
	  "Hitscan"     disparo instantáneo de Pellets perdigones con dispersión (escopeta)
	  "Projectile"  proyectil que explota al chocar (WeaponModule)
	  "Tool"        la Tool lleva sus propios scripts (el RPG): WeaponService solo la entrega

	Clips: los golpes encadenados en combo; se cambian en AnimationsConfig.Weapons.
	SwingSounds/FireSound: claves de SoundLibrary.Sfx (o AudioConfig.Fallbacks).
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

local AnimationsConfig = require(script.Parent:WaitForChild("AnimationsConfig"))

local NO_HITBOX = Vector3.new(1, 1, 1)

local WeaponsConfig: { [string]: WeaponSettings } = {
	Puno = table.freeze({
		DisplayName = "Bare Fists",
		Description = "Your fists. Fast and weak, but they knock people back.",
		Kind = "Melee",
		Rarity = "Common",
		Order = 1,
		Icon = "IconQuestion",
		StarterOwned = true,
		Damage = 14,
		Cooldown = 0.55,
		Knockback = 28,
		HitboxSize = Vector3.new(4, 4.5, 4.5),
		HitboxOffset = CFrame.new(0, 0, -2.6),
		HitboxDelay = 0.1,
		HitboxDuration = 0.15,
		-- PLACEHOLDER: no hay clips de puñetazo; se usan los del bastón
		Clips = AnimationsConfig.List(AnimationsConfig.Weapons.Puno), -- AnimationsConfig
		AnimationSpeed = 1.5,
		ComboResetTime = 1.2,
		SwingSounds = table.freeze({ "PunchSwing" }),
		SwingVfx = nil,
		HitEffect = "PunchHit",
	}),

	Espada = table.freeze({
		DisplayName = "Sword",
		Description = "The classic sword: good damage and a three-hit combo.",
		Kind = "Melee",
		Rarity = "Uncommon",
		Order = 2,
		Icon = "IconQuestion",
		StarterOwned = true,
		Damage = 34,
		Cooldown = 1.1,
		Knockback = 12,
		HitboxSize = Vector3.new(5, 5, 6),
		HitboxOffset = CFrame.new(0, 0, -3.5),
		HitboxDelay = 0.15,
		HitboxDuration = 0.2,
		Clips = AnimationsConfig.List(AnimationsConfig.Weapons.Espada), -- AnimationsConfig
		AnimationSpeed = 1.2,
		ComboResetTime = 1.6,
		SwingSounds = table.freeze({ "SwordSwing1", "SwordSwing2" }),
		SwingVfx = "KatanaSlash",
		HitEffect = "SwordHit",
	}),

	Baston = table.freeze({
		DisplayName = "Staff",
		Description = "Fast, long-reaching hits with low damage.",
		Kind = "Melee",
		Rarity = "Common",
		Order = 3,
		Icon = "IconQuestion",
		Damage = 16,
		Cooldown = 0.75,
		Knockback = 20,
		HitboxSize = Vector3.new(4, 4, 6),
		HitboxOffset = CFrame.new(0, 0, -3.4),
		HitboxDelay = 0.12,
		HitboxDuration = 0.18,
		Clips = AnimationsConfig.List(AnimationsConfig.Weapons.Baston), -- AnimationsConfig
		AnimationSpeed = 1.1,
		ComboResetTime = 1.4,
		SwingSounds = table.freeze({ "StaffSwing" }),
		SwingVfx = "BranchSweep",
		HitEffect = "StaffHit",
	}),

	Martillo = table.freeze({
		DisplayName = "Hammer",
		Description = "Slow but devastating: 45 damage and a big knockback.",
		Kind = "Melee",
		Rarity = "Rare",
		Order = 4,
		Icon = "IconQuestion",
		Damage = 45,
		Cooldown = 1.6,
		Knockback = 70,
		HitboxSize = Vector3.new(6, 6, 6.5),
		HitboxOffset = CFrame.new(0, 0, -3.6),
		HitboxDelay = 0.28,
		HitboxDuration = 0.2,
		Clips = AnimationsConfig.List(AnimationsConfig.Weapons.Martillo), -- AnimationsConfig
		AnimationSpeed = 0.9,
		ComboResetTime = 2,
		SwingSounds = table.freeze({ "StaffSwing" }),
		SwingVfx = "MaceSlam",
		HitEffect = "HammerHit",
	}),

	Escopeta = table.freeze({
		DisplayName = "Shotgun",
		Description = "6 pellets of 9 damage each. Devastating up close.",
		Kind = "Hitscan",
		Rarity = "Epic",
		Order = 5,
		Icon = "IconQuestion",
		Damage = 9, -- por perdigón
		Cooldown = 1.3,
		Knockback = 8, -- por perdigón
		HitboxSize = NO_HITBOX,
		HitboxOffset = CFrame.new(),
		HitboxDelay = 0,
		HitboxDuration = 0,
		Clips = AnimationsConfig.List(AnimationsConfig.Weapons.Escopeta), -- AnimationsConfig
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
		DisplayName = "RPG",
		Description = "A rocket that explodes on impact: up to 40 damage within 12 studs.",
		Kind = "Tool", -- el RPG (ServerStorage > Weapons > Bazuca) con sus propios scripts
		Rarity = "Legendary",
		Order = 6,
		Icon = "IconQuestion",
		Damage = 40, -- lo que vale de verdad está en el Script del RPG (CONFIG)
		Cooldown = 5.5,
		Knockback = 30,
		HitboxSize = NO_HITBOX,
		HitboxOffset = CFrame.new(),
		HitboxDelay = 0,
		HitboxDuration = 0,
		Clips = AnimationsConfig.List(AnimationsConfig.Weapons.Bazuca), -- AnimationsConfig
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
