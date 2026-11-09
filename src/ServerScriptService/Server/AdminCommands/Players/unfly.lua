-- Comando de admin "unfly" (grupo Players); lo que hace está en unflyServer
return {
	Name = "unfly",
	Aliases = { "land" },
	Description = "Stops flying.",
	Group = "Players",
	Args = {
		{ Type = "players", Name = "Players", Description = "Who." },
	},
}
