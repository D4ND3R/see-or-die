--!strict
--[[
	CreditsConfig
	Tipo: ModuleScript
	Ruta: ReplicatedStorage > Settings > CreditsConfig

	Lo que sale en el panel CRÉDITOS. Cada sección tiene filas { Papel, Nombre }.
	Edítalo libremente (las canciones de la música de respaldo se añaden solas desde
	AudioConfig mientras no subas las tuyas).
]]

export type Row = { Role: string, Name: string }
export type Section = { Title: string, Rows: { Row } }

local CreditsConfig = {}

CreditsConfig.Sections = {
	{
		Title = "Creator",
		Rows = {
			{ Role = "Idea, design and development", Name = "holandaspeelman2" },
		},
	},
	{
		Title = "Testers",
		Rows = {
			{ Role = "Add your testers here!", Name = "—" },
		},
	},
	{
		Title = "Interface",
		Rows = {
			{ Role = "Panels, buttons and icons", Name = "ECHO interface pack" },
			{ Role = "Icons", Name = "Free Icon Pack 3.0.1 (Basic)" },
			{ Role = "Menu style reference", Name = "Super Bomb Survival" },
		},
	},
	{
		Title = "Maps and models",
		Rows = {
			{ Role = "Low poly scenery", Name = "Low Poly Pixel Pack" },
			{ Role = "Ocean map mountains", Name = "DaveCam456" },
			{ Role = "Fountain and crates", Name = "Better Low Poly Fountain · Low Poly Crates" },
		},
	},
	{
		Title = "Animations",
		Rows = {
			{ Role = "Emotes (wave, dances…)", Name = "Roblox" },
		},
	},
} :: { Section }

CreditsConfig.Thanks = "Thanks for playing!"

return CreditsConfig
