-- Comando de admin "aclog" (grupo AntiCheat); lo que hace está en aclogServer
return {
	Name = "aclog",
	Aliases = {  },
	Description = "Shows the latest anti-cheat flags.",
	Group = "AntiCheat",
	Args = {
		{ Type = "integer", Name = "Count", Description = "How many.", Default = 15 },
	},
}
