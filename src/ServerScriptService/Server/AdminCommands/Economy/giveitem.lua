-- Comando de admin "giveitem" (grupo Economy); lo que hace está en giveitemServer
return {
	Name = "giveitem",
	Aliases = { "item" },
	Description = "Gives an item (ability, skin, emote or weapon).",
	Group = "Economy",
	Args = {
		{ Type = "players", Name = "Players", Description = "Who." },
		{ Type = "itemKind", Name = "Kind", Description = "Abilities, Skins, Emotes or Weapons." },
		{ Type = "string", Name = "Id", Description = "Item id from its Config." },
	},
}
