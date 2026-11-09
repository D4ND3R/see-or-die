-- Comando de admin "invisible" (grupo Players); lo que hace está en invisibleServer
return {
	Name = "invisible",
	Aliases = { "invis" },
	Description = "Makes players invisible (or visible again).",
	Group = "Players",
	Args = {
		{ Type = "players", Name = "Players", Description = "Who." },
		{ Type = "boolean", Name = "On", Description = "true = invisible.", Default = true },
	},
}
