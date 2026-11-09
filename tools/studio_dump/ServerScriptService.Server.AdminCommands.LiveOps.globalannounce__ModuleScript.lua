-- Comando de admin "globalannounce" (grupo LiveOps); lo que hace está en globalannounceServer
return {
	Name = "globalannounce",
	Aliases = { "gannounce", "ga" },
	Description = "Shows an announcement banner to everyone in ALL servers.",
	Group = "LiveOps",
	Args = {
		{ Type = "string", Name = "Message", Description = "What to announce (max 200 characters)." },
		{ Type = "integer", Name = "Seconds", Description = "How long it stays on screen (3-30).", Default = 8 },
	},
}
