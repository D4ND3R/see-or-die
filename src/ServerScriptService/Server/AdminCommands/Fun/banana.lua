-- Comando de admin "banana" (grupo Fun); lo que hace está en bananaServer
return {
	Name = "banana",
	Aliases = { "slip" },
	Description = "They slip on a banana peel.",
	Group = "Fun",
	Args = {
		{ Type = "players", Name = "Players", Description = "Who." },
	},
}
