--[[
	GameTypes
	Tipo: ModuleScript (tipos de Cmdr; Cmdr lo copia también al cliente)
	Ruta: ServerScriptService > Server > AdminTypes > GameTypes

	Tipos de argumento propios del juego para los comandos de admin:
	  mode (ModesConfig.Modes) · weapon (WeaponsConfig) · pass (ShopConfig.Gamepasses) ·
	  itemKind (Abilities, Skins, Emotes, Weapons)
]]

local SettingsFolder = game:GetService("ReplicatedStorage"):WaitForChild("Settings")

local function keysOf(dictionary)
	local list = {}
	for key, value in dictionary do
		if type(key) == "string" and type(value) == "table" then
			table.insert(list, key)
		end
	end
	table.sort(list)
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
end
