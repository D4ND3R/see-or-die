-- Comando de admin "giveemote" (grupo Economy); lo que hace está en giveemoteServer
return {
	Name = "giveemote",
	Aliases = {  },
	Description = "Gives a emote (saved in their inventory).",
	Group = "Economy",
	Args = {
		{ Type = "players", Name = "Players", Description = "Who." },
		{ Type = "emote", Name = "Emote", Description = "Emote id." },
	},
}
