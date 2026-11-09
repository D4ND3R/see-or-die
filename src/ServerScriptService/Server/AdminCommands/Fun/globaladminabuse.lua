-- Comando de admin "globaladminabuse" (grupo Fun); lo que hace está en globaladminabuseServer
return {
	Name = "globaladminabuse",
	Aliases = { "globalabuse", "gabuse" },
	Description = "GLOBAL ADMIN ABUSE in ALL servers: coin boost, free coins, free spin, chaos, fireworks, disco, gravity, speed.",
	Group = "Fun",
	Args = {
		{ Type = "number", Name = "Minutes", Description = "How long (servers opened meanwhile join too).", Default = 15 },
		{ Type = "coinMultiplier", Name = "Coins", Description = "Coin multiplier (1, 2 or 3).", Default = "2" },
		{ Type = "integer", Name = "CoinsPerMinute", Description = "Free coins for everyone every minute (0 = none).", Default = 25 },
		{ Type = "spinOrNone", Name = "FreeSpin", Description = "Free spin for every player (None = no spin).", Default = "None" },
		{ Type = "boolean", Name = "Chaos", Description = "Random funny things happen to random players.", Default = true },
		{ Type = "number", Name = "ChaosEvery", Description = "Seconds between chaos events.", Default = 30 },
		{ Type = "boolean", Name = "Fireworks", Description = "Fireworks over the players.", Default = true },
		{ Type = "number", Name = "Speed", Description = "Speed multiplier.", Default = 1.3 },
		{ Type = "number", Name = "Gravity", Description = "Normal is 196.2. Lower = moon jumps.", Default = 110 },
		{ Type = "boolean", Name = "Disco", Description = "Disco lights.", Default = true },
		{ Type = "string", Name = "Message", Description = "Shown to everyone in every server.", Default = "The admins have lost control. Enjoy!" },
	},
}
