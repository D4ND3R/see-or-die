-- Comando de admin "removeitem" (grupo Economy); lo que hace está en removeitemServer
return {
	Name = "removeitem",
	Aliases = { "takeitem" },
	Description = "Removes an item from their inventory.",
	Group = "Economy",
	Args = {
		{ Type = "players", Name = "Players", Description = "Who." },
		{ Type = "itemKind", Name = "Kind", Description = "Abilities, Skins, Emotes or Weapons." },
		{ Type = "string", Name = "Id", Description = "Item id." },
	},
}
