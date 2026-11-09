-- Comando de admin "globalcoinmultiplier" (grupo LiveOps); lo que hace está en globalcoinmultiplierServer
return {
	Name = "globalcoinmultiplier",
	Aliases = { "globalcoinsmultiplier", "globalmultiplier", "gcm" },
	Description = "Coin multiplier for EVERYONE in ALL servers (stacks with VIP, x2 and boosts).",
	Group = "LiveOps",
	Args = {
		{ Type = "number", Name = "Multiplier", Description = "e.g. 2 = double coins (1 = remove it).", Default = 2 },
		{ Type = "number", Name = "Minutes", Description = "How long (servers opened meanwhile get it too).", Default = 30 },
	},
}
