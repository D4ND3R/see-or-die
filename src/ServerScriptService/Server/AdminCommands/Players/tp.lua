-- Comando de admin "tp" (grupo Players); lo que hace está en tpServer
return {
	Name = "tp",
	Aliases = { "teleportto" },
	Description = "Teleports players to another player.",
	Group = "Players",
	Args = {
		{ Type = "players", Name = "Players", Description = "Who." },
		{ Type = "player", Name = "Target", Description = "Where to go." },
	},
}
