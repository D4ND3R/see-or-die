-- Comando de admin "givewins" (grupo Economy); lo que hace está en givewinsServer
return {
	Name = "givewins",
	Aliases = { "wins" },
	Description = "Adds wins to players.",
	Group = "Economy",
	Args = {
		{ Type = "players", Name = "Players", Description = "Who." },
		{ Type = "integer", Name = "Amount", Description = "How many.", Default = 1 },
	},
}
