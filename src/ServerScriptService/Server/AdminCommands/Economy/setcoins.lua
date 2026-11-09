-- Comando de admin "setcoins" (grupo Economy); lo que hace está en setcoinsServer
return {
	Name = "setcoins",
	Aliases = {  },
	Description = "Sets the exact coin amount.",
	Group = "Economy",
	Args = {
		{ Type = "players", Name = "Players", Description = "Who." },
		{ Type = "integer", Name = "Amount", Description = "New total." },
	},
}
