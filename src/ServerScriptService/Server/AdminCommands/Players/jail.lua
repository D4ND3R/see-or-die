-- Comando de admin "jail" (grupo Players); lo que hace está en jailServer
return {
	Name = "jail",
	Aliases = {  },
	Description = "Locks players in a cage.",
	Group = "Players",
	Args = {
		{ Type = "players", Name = "Players", Description = "Who." },
	},
}
