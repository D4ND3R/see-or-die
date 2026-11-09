--[[
	EffectsConfig
	Tipo: ModuleScript
	Ruta: ReplicatedStorage > Settings > EffectsConfig

	Efectos que el servidor manda a todos los clientes (EffectService → EffectRemote →
	EffectsClient): una combinación de VFX (ReplicatedStorage > Assets > VFX > Gameplay) y
	un sonido (SoundLibrary.Sfx o AudioConfig.Fallbacks). Follow = true: el VFX sigue a la
	parte indicada. Scale: tamaño del VFX (1 = normal).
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
	ParrySuccess = { Vfx = "ElectricZap", Sound = "ParrySuccess", Scale = 1.4 },
	Stunned = { Vfx = "ElectricZap", Sound = "Stunned", Follow = true },
	Ghost = { Vfx = "ShadowVanish", Sound = "StealthOn" },
	GhostEnd = { Vfx = "ShadowAppear", Sound = "StealthOff" },
	MinePlace = { Vfx = "LandingDust", Sound = "MinePlace" },
	Explosion = { Vfx = "FireBurst", Sound = "Explosion", Scale = 2.2 },
	BigExplosion = { Vfx = "FireBurst", Sound = "Explosion", Scale = 3.5 },
	SelfDestructBeep = { Vfx = "ElectricZap", Sound = "MineBeep", Follow = true, Scale = 0.6 },
	Stomp = { Vfx = "MaceSlam", Sound = "Stomp", Scale = 1.6 },
	Leap = { Vfx = "SpringJump", Sound = "Leap", Follow = true },
	Lunge = { Vfx = "DashBurst", Sound = "Lunge", Follow = true },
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
