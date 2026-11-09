-- Comando de admin "bring" (grupo Players); lo que hace está en bringServer
return {
	Name = "bring",
	Aliases = {  },
	Description = "Brings players to you.",
	Group = "Players",
	Args = {
		{ Type = "players", Name = "Players", Description = "Who." },
	},
}
