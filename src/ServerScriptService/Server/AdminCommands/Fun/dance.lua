-- Comando de admin "dance" (grupo Fun); lo que hace está en danceServer
return {
	Name = "dance",
	Aliases = { "party" },
	Description = "Forces players to dance (everyone else sees it).",
	Group = "Fun",
	Args = {
		{ Type = "players", Name = "Players", Description = "Who." },
		{ Type = "emote", Name = "Emote", Description = "Emote id.", Default = "Griddy" },
	},
}
