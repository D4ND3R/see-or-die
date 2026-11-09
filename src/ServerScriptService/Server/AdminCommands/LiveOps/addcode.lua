-- Comando de admin "addcode" (grupo LiveOps); lo que hace está en addcodeServer
return {
	Name = "addcode",
	Aliases = { "newcode" },
	Description = "Creates (or replaces) a code in ALL servers. Every reward is optional.",
	Group = "LiveOps",
	Args = {
		{ Type = "string", Name = "Code", Description = "Letters, numbers, - and _ (saved in CAPS)." },
		{ Type = "integer", Name = "Coins", Description = "Coins it gives (0 = none).", Default = 0 },
		{ Type = "coinMultiplier", Name = "CoinBoost", Description = "Coin boost: 1 = none, 2 = x2, 3 = x3.", Default = "1" },
		{ Type = "number", Name = "BoostMinutes", Description = "Minutes of the coin boost.", Default = 15 },
		{ Type = "skinOrNone", Name = "Skin", Description = "Skin it gives (None = no skin).", Default = "None" },
		{ Type = "weaponOrNone", Name = "Weapon", Description = "Weapon it gives (None = no weapon).", Default = "None" },
		{ Type = "abilityOrNone", Name = "Ability", Description = "Ability it gives (None = no ability).", Default = "None" },
		{ Type = "emoteOrNone", Name = "Emote", Description = "Emote it gives (None = no emote).", Default = "None" },
		{ Type = "integer", Name = "MaxUses", Description = "Total uses across all players (0 = unlimited).", Default = 0 },
		{ Type = "number", Name = "Hours", Description = "Time limit in hours (0 = never expires).", Default = 0 },
	},
}
