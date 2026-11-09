-- Comando de admin "fly" (grupo Players); lo que hace está en flyServer
return {
	Name = "fly",
	Aliases = {  },
	Description = "Toggles flying (anti-cheat ignores them meanwhile). Space up, Ctrl/Q down.",
	Group = "Players",
	Args = {
		{ Type = "players", Name = "Players", Description = "Who." },
		{ Type = "boolean", Name = "On", Description = "true = fly.", Default = true },
		{ Type = "number", Name = "Speed", Description = "Studs per second.", Default = 60 },
	},
}
