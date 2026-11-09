--[[
	EffectsConfig
	Tipo: ModuleScript
	Ruta: ReplicatedStorage > Settings > EffectsConfig

	Efectos que el servidor manda a todos los clientes (EffectService → EffectRemote →
	EffectsClient): una combinación de VFX (ReplicatedStorage > Assets > VFX > Gameplay) y
	un sonido (SoundLibrary.Sfx o AudioConfig.Fallbacks). Follow = true: el VFX sigue a la
	parte indicada. Scale: tamaño del VFX (1 = normal).
	Ground: rocas que salen del suelo (GroundFx: { Type = "Crater" | "Trail" | "Debris", ... }).
	Shake: sacudida de cámara para quien esté cerca ({ Radius, Power, Time? }).
]]

local EffectsConfig = {
	-- Habilidades
	Adrenaline = { Vfx = "EnergyPickup", Sound = "Adrenaline", Follow = true },
	Stealth = { Vfx = "ShadowVanish", Sound = "StealthOn" },
	StealthEnd = { Vfx = "ShadowAppear", Sound = "StealthOff" },
	Shield = { Vfx = "ShieldActivate", Sound = "ShieldOn", Follow = true },
	ShieldBreak = { Vfx = "ShieldBreak", Sound = "ShieldBreak" },
	ShieldBlock = { Vfx = "ShieldActivate", Sound = "ShieldBreak" },
	Heal = { Vfx = "HealBloom", Sound = "Heal", Follow = true },
	Blink = { Vfx = "PortalTravel", Sound = "Blink" },
	ParrySuccess = { Vfx = "ElectricZap", Sound = "ParrySuccess", Scale = 1.8, Shake = { Radius = 35, Power = 0.45, Time = 0.3 } },
	ParryFail = { Vfx = "ElectricZap", Sound = "Stunned", Follow = true, Scale = 0.9 },
	Stunned = { Vfx = "ElectricZap", Sound = "Stunned", Follow = true },
	Ghost = { Vfx = "ShadowVanish", Sound = "StealthOn" },
	GhostEnd = { Vfx = "ShadowAppear", Sound = "StealthOff" },
	MinePlace = { Vfx = "LandingDust", Sound = "MinePlace" },
	Explosion = {
		Vfx = "FireBurst",
		Sound = "Explosion",
		Scale = 2.2,
		Ground = { Type = "Crater", Radius = 6, Size = 1.3, Duration = 2.4, Debris = 10 },
		Shake = { Radius = 55, Power = 0.5 },
	},
	BigExplosion = {
		Vfx = "FireBurst",
		Sound = "Explosion",
		Scale = 3.5,
		Ground = { Type = "Crater", Radius = 12, Rings = 2, Size = 2, Duration = 3, Debris = 18 },
		Shake = { Radius = 90, Power = 0.8 },
	},
	SelfDestructBeep = { Vfx = "ElectricZap", Sound = "MineBeep", Follow = true, Scale = 0.6 },
	Stomp = {
		Vfx = "MaceSlam",
		Sound = "Stomp",
		Scale = 1.6,
		Ground = { Type = "Crater", Radius = 9, Size = 1.5, Duration = 2.2, Debris = 8 },
		Shake = { Radius = 45, Power = 0.45 },
	},
	Earthquake = {
		Vfx = "MaceSlam",
		Sound = "Stomp",
		Scale = 2.6,
		Ground = { Type = "Crater", Radius = 17, Rings = 3, Size = 2.3, Duration = 3.2, Debris = 22 },
		Shake = { Radius = 110, Power = 1, Time = 0.7 },
	},
	Leap = { Vfx = "SpringJump", Sound = "Leap", Follow = true },
	LeapGround = { Ground = { Type = "Crater", Radius = 3.5, Rocks = 8, Size = 0.9, Duration = 1.2 } },
	Lunge = { Vfx = "DashBurst", Sound = "Lunge", Follow = true },
	LungeTrail = { Ground = { Type = "Trail", Time = 0.4, Spacing = 2.8, Width = 2.2, Size = 0.9, Life = 1.2 } },
	ChargeTrail = { Ground = { Type = "Trail", Time = 0.45, Spacing = 2.4, Width = 3, Size = 1.4, Life = 2 }, Shake = { Radius = 40, Power = 0.35 } },
	Grapple = { Vfx = "StaffCast", Sound = "Grapple" },
	Scream = { Vfx = "SonarPulse", Sound = "Scream", Scale = 2.4 },
	Slowed = { Vfx = "ElectricZap", Sound = "Stunned", Follow = true, Scale = 0.7 },
	ParryReady = { Vfx = "ShieldActivate", Sound = "ParryReady", Follow = true, Scale = 0.8 },
	Terminator = { Vfx = "BlindRage", Sound = "Terminator", Follow = true, Scale = 1.8 },
	-- Armas
	SwordHit = { Vfx = "KatanaCross", Sound = "SwordHit" },
	StaffHit = { Vfx = "PunchImpact", Sound = "StaffHit" },
	PunchHit = { Vfx = "PunchImpact", Sound = "PunchHit" },
	HammerHit = { Vfx = "HeavyPunch", Sound = "HammerHit", Scale = 1.3 },
	GunHit = { Vfx = "BulletImpact", Sound = "GunHit" },
	-- Modos
	Infected = { Vfx = "BlindRage", Sound = "Infected", Follow = true },
	CrownSteal = { Vfx = "VictoryConfetti", Sound = "CrownSteal" },
	Tagged = { Vfx = "ElectricZap", Sound = "PunchHit", Follow = true },
	-- Monedas
	CoinPickup = { Vfx = "CoinPickup", Sound = "CoinPickup" },
}

return EffectsConfig
