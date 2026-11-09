-- Comando de admin "unjail" (grupo Players); lo que hace está en unjailServer
return {
	Name = "unjail",
	Aliases = { "free" },
	Description = "Removes their cage.",
	Group = "Players",
	Args = {
		{ Type = "players", Name = "Players", Description = "Who." },
	},
}
