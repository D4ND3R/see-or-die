-- Comando de admin "globalspin" (grupo LiveOps); lo que hace está en globalspinServer
return {
	Name = "globalspin",
	Aliases = { "giveallspin" },
	Description = "Gives a free spin to EVERYONE online in ALL servers.",
	Group = "LiveOps",
	Args = {
		{ Type = "spin", Name = "Spin", Description = "Spin id." },
	},
}
