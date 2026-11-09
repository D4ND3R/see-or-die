-- Comando de admin "respawn" (grupo Players); lo que hace está en respawnServer
return {
	Name = "respawn",
	Aliases = { "re" },
	Description = "Respawns players.",
	Group = "Players",
	Args = {
		{ Type = "players", Name = "Players", Description = "Who." },
	},
}
