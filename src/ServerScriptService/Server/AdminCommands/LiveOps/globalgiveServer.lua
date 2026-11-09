local GlobalEventsService = require(game:GetService("ServerScriptService").Server.Modules.GlobalEventsService)
local SettingsFolder = game:GetService("ReplicatedStorage"):WaitForChild("Settings")

-- Lista de cada tipo y su nombre en los premios (ShopService.GrantItem)
local CATALOGS = {
	Abilities = { Kind = "Ability", List = require(SettingsFolder.AbilitiesConfig).Abilities },
	Skins = { Kind = "Skin", List = require(SettingsFolder.SkinsConfig) },
	Emotes = { Kind = "Emote", List = require(SettingsFolder.EmotesConfig).Emotes },
	Weapons = { Kind = "Weapon", List = require(SettingsFolder.WeaponsConfig) },
}

return function(_, kind: string, id: string)
	local catalog = CATALOGS[kind]
	if not catalog or type(catalog.List[id]) ~= "table" then
		return ("Unknown %s id '%s'."):format(kind, id)
	end
	local ok, err = GlobalEventsService.Gift("Item", catalog.Kind, id)
	if not ok then
		return ("%s given in this server only: %s"):format(id, tostring(err))
	end
	return ("%s for everyone online in all servers."):format(id)
end
