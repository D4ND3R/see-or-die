-- Comando de admin "rocket" (grupo Fun); lo que hace está en rocketServer
return {
	Name = "rocket",
	Aliases = {  },
	Description = "Strapped to a rocket. Goes up... then boom.",
	Group = "Fun",
	Args = {
		{ Type = "players", Name = "Players", Description = "Who." },
	},
}
