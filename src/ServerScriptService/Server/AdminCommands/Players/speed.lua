-- Comando de admin "speed" (grupo Players); lo que hace está en speedServer
return {
	Name = "speed",
	Aliases = { "walkspeed" },
	Description = "Speed multiplier (1 = normal). The anti-cheat takes it into account.",
	Group = "Players",
	Args = {
		{ Type = "players", Name = "Players", Description = "Who." },
		{ Type = "number", Name = "Multiplier", Description = "e.g. 2 = double.", Default = 2 },
	},
}
