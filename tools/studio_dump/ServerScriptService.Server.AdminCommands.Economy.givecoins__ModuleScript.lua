-- Comando de admin "givecoins" (grupo Economy); lo que hace está en givecoinsServer
return {
	Name = "givecoins",
	Aliases = { "coins" },
	Description = "Gives coins (negative = takes them).",
	Group = "Economy",
	Args = {
		{ Type = "players", Name = "Players", Description = "Who." },
		{ Type = "integer", Name = "Amount", Description = "How many." },
	},
}
