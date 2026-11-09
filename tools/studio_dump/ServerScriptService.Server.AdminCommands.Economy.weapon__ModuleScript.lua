-- Comando de admin "weapon" (grupo Economy); lo que hace está en weaponServer
return {
	Name = "weapon",
	Aliases = {  },
	Description = "Gives a weapon tool right now.",
	Group = "Economy",
	Args = {
		{ Type = "players", Name = "Players", Description = "Who." },
		{ Type = "weapon", Name = "Weapon", Description = "Weapon name." },
	},
}
