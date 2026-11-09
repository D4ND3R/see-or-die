-- Comando de admin "givepass" (grupo Economy); lo que hace está en givepassServer
return {
	Name = "givepass",
	Aliases = {  },
	Description = "Gives a gamepass perk (ShopConfig.Gamepasses key).",
	Group = "Economy",
	Args = {
		{ Type = "players", Name = "Players", Description = "Who." },
		{ Type = "pass", Name = "Pass", Description = "Pass key." },
	},
}
