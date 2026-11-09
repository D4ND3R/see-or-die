-- Comando de admin "bighead" (grupo Fun); lo que hace está en bigheadServer
return {
	Name = "bighead",
	Aliases = { "headsize" },
	Description = "Huge heads. Very respectful.",
	Group = "Fun",
	Args = {
		{ Type = "players", Name = "Players", Description = "Who." },
		{ Type = "number", Name = "Scale", Description = "1 = normal.", Default = 3 },
	},
}
