-- Comando de admin "removecode" (grupo LiveOps); lo que hace está en removecodeServer
return {
	Name = "removecode",
	Aliases = { "delcode" },
	Description = "Deletes a code in ALL servers (also disables codes from RewardsConfig).",
	Group = "LiveOps",
	Args = {
		{ Type = "string", Name = "Code", Description = "The code." },
	},
}
