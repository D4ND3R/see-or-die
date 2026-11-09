-- Comando de admin "nextmode" (grupo Round); lo que hace está en nextmodeServer
return {
	Name = "nextmode",
	Aliases = { "choosegamemode", "choosemode" },
	Description = "Chooses the next game mode (no vote).",
	Group = "Round",
	Args = {
		{ Type = "mode", Name = "Mode", Description = "Mode id." },
	},
}
