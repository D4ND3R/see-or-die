-- Comando de admin "giveeverything" (grupo Economy); lo que hace está en giveeverythingServer
return {
	Name = "giveeverything",
	Aliases = { "giveallitems" },
	Description = "Gives EVERY ability, skin, emote and weapon. Rich mode.",
	Group = "Economy",
	Args = {
		{ Type = "players", Name = "Players", Description = "Who." },
	},
}
