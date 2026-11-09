--[[
	GameTypes
	Tipo: ModuleScript (tipos de Cmdr; Cmdr lo copia también al cliente)
	Ruta: ServerScriptService > Server > AdminTypes > GameTypes

	Tipos de argumento propios del juego para los comandos de admin:
	  mode (ModesConfig.Modes) · weapon (WeaponsConfig) · pass (ShopConfig.Gamepasses) ·
	  itemKind (Abilities, Skins, Emotes, Weapons) · skin · ability · emote · spin
	  skinOrNone · weaponOrNone · abilityOrNone · emoteOrNone (para addcode: "None" = nada)
	  coinMultiplier (1, 2, 3) · spinOrNone (globaladminabuse)
]]

local SettingsFolder = game:GetService("ReplicatedStorage"):WaitForChild("Settings")

local function keysOf(dictionary, withNone: boolean?)
	local list = {}
	if withNone then
		table.insert(list, "None")
	end
	for key, value in dictionary do
		if type(key) == "string" and type(value) == "table" then
			table.insert(list, key)
		end
	end
	table.sort(list, function(a, b)
		if a == "None" or b == "None" then
			return a == "None" and b ~= "None"
		end
		return a < b
	end)
	if #list == 0 then
		table.insert(list, "None")
	end
	return list
end

return function(registry)
	local Util = registry.Cmdr.Util
	local ModesConfig = require(SettingsFolder:WaitForChild("ModesConfig"))
	local WeaponsConfig = require(SettingsFolder:WaitForChild("WeaponsConfig"))
	local ShopConfig = require(SettingsFolder:WaitForChild("ShopConfig"))
	registry:RegisterType("mode", Util.MakeEnumType("Mode", keysOf(ModesConfig.Modes)))
	registry:RegisterType("weapon", Util.MakeEnumType("Weapon", keysOf(WeaponsConfig)))
	registry:RegisterType("pass", Util.MakeEnumType("Pass", keysOf(ShopConfig.Gamepasses or {})))
	registry:RegisterType("itemKind", Util.MakeEnumType("ItemKind", { "Abilities", "Skins", "Emotes", "Weapons" }))
	local SkinsConfig = require(SettingsFolder:WaitForChild("SkinsConfig"))
	local AbilitiesConfig = require(SettingsFolder:WaitForChild("AbilitiesConfig"))
	local EmotesConfig = require(SettingsFolder:WaitForChild("EmotesConfig"))
	registry:RegisterType("skin", Util.MakeEnumType("Skin", keysOf(SkinsConfig)))
	registry:RegisterType("ability", Util.MakeEnumType("Ability", keysOf(AbilitiesConfig.Abilities)))
	registry:RegisterType("emote", Util.MakeEnumType("Emote", keysOf(EmotesConfig.Emotes)))
	registry:RegisterType("spin", Util.MakeEnumType("Spin", keysOf(ShopConfig.Spins or {})))
	registry:RegisterType("skinOrNone", Util.MakeEnumType("SkinOrNone", keysOf(SkinsConfig, true)))
	registry:RegisterType("weaponOrNone", Util.MakeEnumType("WeaponOrNone", keysOf(WeaponsConfig, true)))
	registry:RegisterType("abilityOrNone", Util.MakeEnumType("AbilityOrNone", keysOf(AbilitiesConfig.Abilities, true)))
	registry:RegisterType("emoteOrNone", Util.MakeEnumType("EmoteOrNone", keysOf(EmotesConfig.Emotes, true)))
	registry:RegisterType("spinOrNone", Util.MakeEnumType("SpinOrNone", keysOf(ShopConfig.Spins or {}, true)))
	registry:RegisterType("coinMultiplier", Util.MakeEnumType("CoinMultiplier", { "1", "2", "3" }))
end
