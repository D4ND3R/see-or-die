-- Comando de admin "giveability" (grupo Economy); lo que hace está en giveabilityServer
return {
	Name = "giveability",
	Aliases = { "givehability", "giveabil" },
	Description = "Gives a ability (saved in their inventory).",
	Group = "Economy",
	Args = {
		{ Type = "players", Name = "Players", Description = "Who." },
		{ Type = "ability", Name = "Ability", Description = "Ability id." },
	},
}
