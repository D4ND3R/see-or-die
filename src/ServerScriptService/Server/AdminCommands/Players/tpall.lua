-- Comando de admin "tpall" (grupo Players); lo que hace está en tpallServer
return {
	Name = "tpall",
	Aliases = {  },
	Description = "Teleports EVERYONE to a player.",
	Group = "Players",
	Args = {
		{ Type = "player", Name = "Target", Description = "Where everyone goes." },
	},
}
