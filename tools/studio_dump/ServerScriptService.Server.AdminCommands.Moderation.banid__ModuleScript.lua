-- Comando de admin "banid" (grupo Moderation); lo que hace está en banidServer
return {
	Name = "banid",
	Aliases = {  },
	Description = "Bans a UserId (works for players that are not in the server).",
	Group = "Moderation",
	Args = {
		{ Type = "playerId", Name = "Player", Description = "Name or UserId." },
		{ Type = "number", Name = "Hours", Description = "Hours (0 = permanent).", Default = 0 },
		{ Type = "string", Name = "Reason", Description = "Reason.", Default = "Breaking the rules" },
	},
}
