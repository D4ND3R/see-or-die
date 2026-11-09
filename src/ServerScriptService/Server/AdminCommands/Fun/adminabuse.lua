-- Comando de admin "adminabuse" (grupo Fun); lo que hace está en adminabuseServer
return {
	Name = "adminabuse",
	Aliases = { "abuse" },
	Description = "ADMIN ABUSE event in this server: coin boost, speed, gravity, disco and a message.",
	Group = "Fun",
	Args = {
		{ Type = "number", Name = "Minutes", Description = "How long.", Default = 10 },
		{ Type = "coinMultiplier", Name = "Coins", Description = "Coin multiplier (1, 2 or 3).", Default = "2" },
		{ Type = "number", Name = "Speed", Description = "Speed multiplier.", Default = 1.5 },
		{ Type = "number", Name = "Gravity", Description = "Normal is 196.2. Lower = moon jumps.", Default = 70 },
		{ Type = "boolean", Name = "Disco", Description = "Disco lights.", Default = true },
		{ Type = "string", Name = "Message", Description = "Shown to everyone.", Default = "ADMIN ABUSE! Everything is broken (on purpose)" },
	},
}
