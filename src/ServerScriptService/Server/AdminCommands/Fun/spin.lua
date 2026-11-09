-- Comando de admin "spin" (grupo Fun); lo que hace está en spinServer
return {
	Name = "spin",
	Aliases = { "beyblade" },
	Description = "Spins players like a beyblade.",
	Group = "Fun",
	Args = {
		{ Type = "players", Name = "Players", Description = "Who." },
		{ Type = "number", Name = "Seconds", Description = "How long.", Default = 5 },
	},
}
