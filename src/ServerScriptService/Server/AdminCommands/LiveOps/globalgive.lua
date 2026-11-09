-- Comando de admin "globalgive" (grupo LiveOps); lo que hace está en globalgiveServer
return {
	Name = "globalgive",
	Aliases = { "giveallitem" },
	Description = "Gives an item to EVERYONE online in ALL servers (duplicates turn into coins).",
	Group = "LiveOps",
	Args = {
		{ Type = "itemKind", Name = "Kind", Description = "Abilities, Skins, Emotes or Weapons." },
		{ Type = "string", Name = "Id", Description = "Item id from its Config." },
	},
}
