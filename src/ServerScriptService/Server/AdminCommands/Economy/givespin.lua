-- Comando de admin "givespin" (grupo Economy); lo que hace está en givespinServer
return {
	Name = "givespin",
	Aliases = {  },
	Description = "Gives a free spin of that type (it plays right away).",
	Group = "Economy",
	Args = {
		{ Type = "players", Name = "Players", Description = "Who." },
		{ Type = "spin", Name = "Spin", Description = "Spin id." },
	},
}
