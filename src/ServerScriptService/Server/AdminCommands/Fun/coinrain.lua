-- Comando de admin "coinrain" (grupo Fun); lo que hace está en coinrainServer
return {
	Name = "coinrain",
	Aliases = { "makeitrain" },
	Description = "Rains coins on everyone (they get the coins).",
	Group = "Fun",
	Args = {
		{ Type = "integer", Name = "Coins", Description = "Coins per player.", Default = 100 },
	},
}
