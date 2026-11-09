-- Comando de admin "revokepass" (grupo Economy); lo que hace está en revokepassServer
return {
	Name = "revokepass",
	Aliases = {  },
	Description = "Removes a pass that was given by command (bought passes stay).",
	Group = "Economy",
	Args = {
		{ Type = "players", Name = "Players", Description = "Who." },
		{ Type = "pass", Name = "Pass", Description = "Pass key." },
	},
}
