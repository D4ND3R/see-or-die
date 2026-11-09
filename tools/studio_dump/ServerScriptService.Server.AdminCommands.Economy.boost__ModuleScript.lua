-- Comando de admin "boost" (grupo Economy); lo que hace está en boostServer
return {
	Name = "boost",
	Aliases = {  },
	Description = "Gives a temporary coin multiplier.",
	Group = "Economy",
	Args = {
		{ Type = "players", Name = "Players", Description = "Who." },
		{ Type = "number", Name = "Multiplier", Description = "e.g. 2." },
		{ Type = "number", Name = "Minutes", Description = "How long.", Default = 30 },
	},
}
