-- Comando de admin "choosemap" (grupo Round); lo que hace está en choosemapServer
return {
	Name = "choosemap",
	Aliases = { "nextmap" },
	Description = "Chooses the map of the next round (skips the map vote).",
	Group = "Round",
	Args = {
		{ Type = "string", Name = "Map", Description = "Map name (see listmaps)." },
	},
}
