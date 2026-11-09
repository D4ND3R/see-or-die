-- Comando de admin "unban" (grupo Moderation); lo que hace está en unbanServer
return {
	Name = "unban",
	Aliases = {  },
	Description = "Removes a ban.",
	Group = "Moderation",
	Args = {
		{ Type = "playerId", Name = "Player", Description = "Name or UserId." },
	},
}
