-- Comando de admin "launch" (grupo Fun); lo que hace está en launchServer
return {
	Name = "launch",
	Aliases = { "yeet" },
	Description = "YEETS players into the sky.",
	Group = "Fun",
	Args = {
		{ Type = "players", Name = "Players", Description = "Who." },
		{ Type = "number", Name = "Power", Description = "Upward speed.", Default = 150 },
	},
}
