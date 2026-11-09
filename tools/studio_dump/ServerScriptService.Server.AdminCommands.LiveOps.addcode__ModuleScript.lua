-- Comando de admin "addcode" (grupo LiveOps); lo que hace está en addcodeServer
return {
	Name = "addcode",
	Aliases = { "newcode" },
	Description = "Creates (or replaces) a code in ALL servers. 0 = no limit.",
	Group = "LiveOps",
	Args = {
		{ Type = "string", Name = "Code", Description = "Letters, numbers, - and _ (saved in CAPS)." },
		{ Type = "integer", Name = "Coins", Description = "Coins it gives." },
		{ Type = "number", Name = "Hours", Description = "Expires after these hours (0 = never).", Default = 0 },
		{ Type = "integer", Name = "MaxUses", Description = "Total uses across all players (0 = unlimited).", Default = 0 },
		{ Type = "number", Name = "BoostMultiplier", Description = "Coin boost, e.g. 2 (0 = none).", Default = 0 },
		{ Type = "integer", Name = "BoostMinutes", Description = "Boost minutes.", Default = 15 },
	},
}
