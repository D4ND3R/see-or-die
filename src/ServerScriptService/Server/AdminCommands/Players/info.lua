-- Comando de admin "info" (grupo Players); lo que hace está en infoServer
return {
	Name = "info",
	Aliases = { "whois" },
	Description = "Shows a player's status, role, coins and wins.",
	Group = "Players",
	Args = {
		{ Type = "player", Name = "Player", Description = "Who." },
	},
}
