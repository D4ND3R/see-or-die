-- Comando de admin "acscore" (grupo AntiCheat); lo que hace está en acscoreServer
return {
	Name = "acscore",
	Aliases = { "acs" },
	Description = "Shows the anti-cheat score of players.",
	Group = "AntiCheat",
	Args = {
		{ Type = "players", Name = "Players", Description = "Who to check." },
	},
}
