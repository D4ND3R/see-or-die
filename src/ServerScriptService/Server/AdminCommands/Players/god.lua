-- Comando de admin "god" (grupo Players); lo que hace está en godServer
return {
	Name = "god",
	Aliases = { "godmode" },
	Description = "No damage at all (shield).",
	Group = "Players",
	Args = {
		{ Type = "players", Name = "Players", Description = "Who." },
		{ Type = "boolean", Name = "On", Description = "true = god.", Default = true },
	},
}
