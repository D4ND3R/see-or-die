-- Comando de admin "setadmin" (grupo Owner); lo que hace está en setadminServer
return {
	Name = "setadmin",
	Aliases = {  },
	Description = "Sets a player's admin level for this session (0-3).",
	Group = "Owner",
	Args = {
		{ Type = "player", Name = "Player", Description = "Who." },
		{ Type = "integer", Name = "Level", Description = "0 none, 1 mod, 2 admin, 3 owner." },
	},
}
