-- Comando de admin "warn" (grupo Moderation); lo que hace está en warnServer
return {
	Name = "warn",
	Aliases = {  },
	Description = "Shows a warning on the players' screen.",
	Group = "Moderation",
	Args = {
		{ Type = "players", Name = "Players", Description = "Who to warn." },
		{ Type = "string", Name = "Message", Description = "The warning." },
	},
}
