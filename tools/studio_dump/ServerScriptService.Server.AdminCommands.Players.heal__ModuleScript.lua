-- Comando de admin "heal" (grupo Players); lo que hace está en healServer
return {
	Name = "heal",
	Aliases = {  },
	Description = "Heals players to full health.",
	Group = "Players",
	Args = {
		{ Type = "players", Name = "Players", Description = "Who." },
	},
}
