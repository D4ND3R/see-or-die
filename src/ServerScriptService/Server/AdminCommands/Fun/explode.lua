-- Comando de admin "explode" (grupo Fun); lo que hace está en explodeServer
return {
	Name = "explode",
	Aliases = { "boom" },
	Description = "Blows players up. Kaboom.",
	Group = "Fun",
	Args = {
		{ Type = "players", Name = "Players", Description = "Who." },
	},
}
