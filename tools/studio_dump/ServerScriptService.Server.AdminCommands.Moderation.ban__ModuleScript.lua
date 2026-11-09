-- Comando de admin "ban" (grupo Moderation); lo que hace está en banServer
return {
	Name = "ban",
	Aliases = {  },
	Description = "Bans players from the game (Roblox ban API). 0 hours = forever.",
	Group = "Moderation",
	Args = {
		{ Type = "players", Name = "Players", Description = "Who to ban." },
		{ Type = "number", Name = "Hours", Description = "Hours (0 = permanent).", Default = 0 },
		{ Type = "string", Name = "Reason", Description = "Reason shown to them.", Default = "Breaking the rules" },
	},
}
