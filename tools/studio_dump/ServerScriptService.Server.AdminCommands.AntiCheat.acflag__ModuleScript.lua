-- Comando de admin "acflag" (grupo AntiCheat); lo que hace está en acflagServer
return {
	Name = "acflag",
	Aliases = {  },
	Description = "Adds anti-cheat points to a player (to test the system).",
	Group = "AntiCheat",
	Args = {
		{ Type = "player", Name = "Player", Description = "Who." },
		{ Type = "number", Name = "Points", Description = "Points to add." },
		{ Type = "string", Name = "Reason", Description = "Reason.", Default = "Admin" },
	},
}
