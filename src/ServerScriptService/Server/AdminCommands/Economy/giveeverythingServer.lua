local ServerScriptService = game:GetService("ServerScriptService")
local Modules = ServerScriptService.Server.Modules
local AdminService = require(Modules.AdminService)
local AdminFun = require(Modules.AdminFun)
local S = AdminService.Services
local SettingsFolder = game:GetService("ReplicatedStorage"):WaitForChild("Settings")
local CATALOGS = {
	Abilities = require(SettingsFolder.AbilitiesConfig).Abilities,
	Skins = require(SettingsFolder.SkinsConfig),
	Emotes = require(SettingsFolder.EmotesConfig).Emotes,
	Weapons = require(SettingsFolder.WeaponsConfig),
}
return function(_, players: { Player })
	local count = 0
	for _, player in players do
		for kind, catalog in CATALOGS do
			for id, value in catalog do
				if type(value) == "table" and S.DataService.Grant(player, kind, id) then
					count += 1
				end
			end
		end
		S.DataService.Notify(player, "Toast", { Text = "An admin gave you EVERYTHING. Show off!", Icon = "IconChest" })
	end
	return ("Gave %d items in total."):format(count)
end
