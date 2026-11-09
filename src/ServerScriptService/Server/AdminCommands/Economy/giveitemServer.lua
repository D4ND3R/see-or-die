local AdminService = require(game:GetService("ServerScriptService").Server.Modules.AdminService)
local S = AdminService.Services
local SettingsFolder = game:GetService("ReplicatedStorage"):WaitForChild("Settings")

-- Dónde está la lista de cada tipo de objeto (para no regalar ids que no existen)
local CATALOGS = {
	Abilities = require(SettingsFolder.AbilitiesConfig).Abilities,
	Skins = require(SettingsFolder.SkinsConfig),
	Emotes = require(SettingsFolder.EmotesConfig).Emotes,
	Weapons = require(SettingsFolder.WeaponsConfig),
}

return function(_, players: { Player }, kind: string, id: string)
	local catalog = CATALOGS[kind]
	if not catalog or type(catalog[id]) ~= "table" then
		local names = {}
		for key, value in catalog or {} do
			if type(value) == "table" then
				table.insert(names, key)
			end
		end
		table.sort(names)
		return ("Unknown %s id '%s'. Valid: %s"):format(kind, id, table.concat(names, ", "))
	end
	local given = 0
	for _, player in players do
		if S.DataService.Grant(player, kind, id) then
			given += 1
		end
	end
	return ("Gave %s/%s to %d player(s)."):format(kind, id, given)
end
