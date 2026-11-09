-- Comando de admin "acreset" (grupo AntiCheat); lo que hace está en acresetServer
return {
	Name = "acreset",
	Aliases = {  },
	Description = "Resets the anti-cheat score of players.",
	Group = "AntiCheat",
	Args = {
		{ Type = "players", Name = "Players", Description = "Who to reset." },
	},
}
