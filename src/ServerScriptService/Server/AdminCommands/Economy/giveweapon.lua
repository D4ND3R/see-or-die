-- Comando de admin "giveweapon" (grupo Economy); lo que hace está en giveweaponServer
return {
	Name = "giveweapon",
	Aliases = { "giveweap" },
	Description = "Gives a weapon (saved in their inventory).",
	Group = "Economy",
	Args = {
		{ Type = "players", Name = "Players", Description = "Who." },
		{ Type = "weapon", Name = "Weapon", Description = "Weapon id." },
	},
}
