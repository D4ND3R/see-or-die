-- Comando de admin "smite" (grupo Fun); lo que hace está en smiteServer
return {
	Name = "smite",
	Aliases = { "lightning" },
	Description = "Zeus is angry.",
	Group = "Fun",
	Args = {
		{ Type = "players", Name = "Players", Description = "Who." },
	},
}
