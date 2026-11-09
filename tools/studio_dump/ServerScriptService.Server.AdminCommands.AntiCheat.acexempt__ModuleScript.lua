-- Comando de admin "acexempt" (grupo AntiCheat); lo que hace está en acexemptServer
return {
	Name = "acexempt",
	Aliases = {  },
	Description = "Turns the anti-cheat off/on for players (this server only).",
	Group = "AntiCheat",
	Args = {
		{ Type = "players", Name = "Players", Description = "Who." },
		{ Type = "boolean", Name = "Exempt", Description = "true = not checked." },
	},
}
