-- Comando de admin "giveskin" (grupo Economy); lo que hace está en giveskinServer
return {
	Name = "giveskin",
	Aliases = {  },
	Description = "Gives a skin (saved in their inventory).",
	Group = "Economy",
	Args = {
		{ Type = "players", Name = "Players", Description = "Who." },
		{ Type = "skin", Name = "Skin", Description = "Skin id." },
	},
}
