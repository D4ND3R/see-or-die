-- Comando de admin "globalcoins" (grupo LiveOps); lo que hace está en globalcoinsServer
return {
	Name = "globalcoins",
	Aliases = { "giveallcoins" },
	Description = "Gives coins to EVERYONE online in ALL servers.",
	Group = "LiveOps",
	Args = {
		{ Type = "integer", Name = "Amount", Description = "Coins per player.", Default = 100 },
	},
}
