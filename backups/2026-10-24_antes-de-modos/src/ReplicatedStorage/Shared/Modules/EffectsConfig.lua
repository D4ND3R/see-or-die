--[[
	EffectsConfig
	Tipo: ModuleScript
	Ruta: ReplicatedStorage > Shared > Modules > EffectsConfig

	Efectos que el servidor manda a todos los clientes (EffectService → EffectRemote →
	EffectsClient): una combinación de VFX (ReplicatedStorage > Assets > VFX > Gameplay) y
	un sonido (SoundLibrary.Sfx). Follow = true: el VFX sigue a la parte indicada.
]]

local EffectsConfig = {
	Adrenaline = { Vfx = "EnergyPickup", Sound = "Adrenaline", Follow = true },
	Stealth = { Vfx = "ShadowVanish", Sound = "StealthOn" },
	StealthEnd = { Vfx = "ShadowAppear", Sound = "StealthOff" },
	Shield = { Vfx = "ShieldActivate", Sound = "ShieldOn", Follow = true },
	ShieldBreak = { Vfx = "ShieldBreak", Sound = "ShieldBreak" },
	SwordHit = { Vfx = "KatanaCross", Sound = "SwordHit" },
	StaffHit = { Vfx = "PunchImpact", Sound = "StaffHit" },
}

return EffectsConfig
