-- Comando de admin "freeze" (grupo Players); lo que hace está en freezeServer
return {
	Name = "freeze",
	Aliases = {  },
	Description = "Freezes or unfreezes players.",
	Group = "Players",
	Args = {
		{ Type = "players", Name = "Players", Description = "Who." },
		{ Type = "boolean", Name = "Frozen", Description = "true = frozen.", Default = true },
	},
}
