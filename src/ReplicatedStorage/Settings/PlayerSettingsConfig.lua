--!strict
--[[
	PlayerSettingsConfig
	Tipo: ModuleScript
	Ruta: ReplicatedStorage > Settings > PlayerSettingsConfig

	Ajustes del jugador (panel AJUSTES). Se guardan con sus datos (DataService) y llegan al
	cliente como atributos del jugador "Setting_<Key>". SettingsClient los aplica.

	Kind:
	  "Slider"  número entre Min y Max (de Step en Step); Suffix se añade al valor
	  "Toggle"  sí / no

	Para añadir uno: una entrada aquí y lo que hace en SettingsClient (función APPLY).
]]

export type Setting = {
	Key: string,
	Name: string,
	Description: string,
	Section: string,
	Icon: string,
	Kind: string,
	Default: any,
	Min: number?,
	Max: number?,
	Step: number?,
	Suffix: string?,
	Order: number,
}

local SettingsConfig = {}

SettingsConfig.Sections = { "Sound", "Camera & controls", "Graphics" }

SettingsConfig.List = {
	{
		Key = "MusicVolume",
		Name = "Music",
		Description = "Volume of the game's music.",
		Section = "Sound",
		Icon = "IconMusicOn",
		Kind = "Slider",
		Default = 70,
		Min = 0,
		Max = 100,
		Step = 5,
		Suffix = "%",
		Order = 1,
	},
	{
		Key = "SfxVolume",
		Name = "Sound effects",
		Description = "Footsteps, whistles, hits, interface and ambience.",
		Section = "Sound",
		Icon = "IconSoundOn",
		Kind = "Slider",
		Default = 100,
		Min = 0,
		Max = 100,
		Step = 5,
		Suffix = "%",
		Order = 2,
	},
	{
		Key = "CameraSensitivity",
		Name = "Camera sensitivity",
		Description = "How fast the camera turns with the mouse, controller or finger.",
		Section = "Camera & controls",
		Icon = "IconCamera",
		Kind = "Slider",
		Default = 100,
		Min = 20,
		Max = 250,
		Step = 10,
		Suffix = "%",
		Order = 3,
	},
	{
		Key = "FieldOfView",
		Name = "Field of view",
		Description = "How much you see to the sides (degrees).",
		Section = "Camera & controls",
		Icon = "IconVision",
		Kind = "Slider",
		Default = 70,
		Min = 60,
		Max = 95,
		Step = 1,
		Suffix = "°",
		Order = 4,
	},
	{
		Key = "SprintToggle",
		Name = "Toggle sprint",
		Description = "Shift turns sprint on or off instead of holding it down.",
		Section = "Camera & controls",
		Icon = "IconDash",
		Kind = "Toggle",
		Default = false,
		Order = 5,
	},
	{
		Key = "CameraEffects",
		Name = "Camera effects",
		Description = "Zoom when sprinting and dashing, and a camera bump when landing.",
		Section = "Camera & controls",
		Icon = "IconElectricity",
		Kind = "Toggle",
		Default = true,
		Order = 6,
	},
	{
		Key = "Vfx",
		Name = "Visual effects",
		Description = "Particles from abilities, hits and explosions. Turn it off if the game runs slow.",
		Section = "Graphics",
		Icon = "IconFire",
		Kind = "Toggle",
		Default = true,
		Order = 7,
	},
	{
		Key = "UiEffects",
		Name = "Interface effects",
		Description = "Sparkles and particles when you press buttons and earn coins.",
		Section = "Graphics",
		Icon = "IconStar",
		Kind = "Toggle",
		Default = true,
		Order = 8,
	},
} :: { Setting }

local byKey: { [string]: Setting } = {}
for _, setting in SettingsConfig.List do
	byKey[setting.Key] = setting
end

function SettingsConfig.Get(key: string): Setting?
	return byKey[key]
end

-- Valor válido para el ajuste (redondeado y dentro de sus límites) o nil si no vale
function SettingsConfig.Sanitize(key: string, value: any): any
	local setting = byKey[key]
	if not setting then
		return nil
	end
	if setting.Kind == "Toggle" then
		return if type(value) == "boolean" then value else nil
	end
	if type(value) ~= "number" or value ~= value then
		return nil
	end
	local step = setting.Step or 1
	local minimum = setting.Min or 0
	local maximum = setting.Max or 100
	local snapped = minimum + math.floor((value - minimum) / step + 0.5) * step
	return math.clamp(snapped, minimum, maximum)
end

function SettingsConfig.Defaults(): { [string]: any }
	local values: { [string]: any } = {}
	for _, setting in SettingsConfig.List do
		values[setting.Key] = setting.Default
	end
	return values
end

return SettingsConfig
