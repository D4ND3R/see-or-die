-- Comando de admin "slap" (grupo Fun); lo que hace está en slapServer
return {
	Name = "slap",
	Aliases = {  },
	Description = "A legendary slap that sends them flying sideways.",
	Group = "Fun",
	Args = {
		{ Type = "players", Name = "Players", Description = "Who." },
		{ Type = "number", Name = "Power", Description = "How hard.", Default = 90 },
	},
}
