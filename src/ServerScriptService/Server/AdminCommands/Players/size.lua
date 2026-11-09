-- Comando de admin "size" (grupo Players); lo que hace está en sizeServer
return {
	Name = "size",
	Aliases = { "scale" },
	Description = "Changes the size of players (1 = normal, 0.3 = tiny, 4 = giant).",
	Group = "Players",
	Args = {
		{ Type = "players", Name = "Players", Description = "Who." },
		{ Type = "number", Name = "Scale", Description = "0.2 to 6.", Default = 1 },
	},
}
