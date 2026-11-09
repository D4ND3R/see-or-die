local ServerScriptService = game:GetService("ServerScriptService")
local Modules = ServerScriptService.Server.Modules
local AdminService = require(Modules.AdminService)
local AdminFun = require(Modules.AdminFun)
local S = AdminService.Services
return function(_, players: { Player }, on: boolean)
	for _, player in players do
		local character = player.Character
		if not character then
			continue
		end
		for _, item in character:GetDescendants() do
			if item:IsA("BasePart") or item:IsA("Decal") then
				if on then
					if item:GetAttribute("AdminTransparency") == nil then
						item:SetAttribute("AdminTransparency", item.Transparency)
					end
					item.Transparency = 1
				else
					local saved = item:GetAttribute("AdminTransparency")
					if type(saved) == "number" then
						item.Transparency = saved
						item:SetAttribute("AdminTransparency", nil)
					end
				end
			end
		end
	end
	return ("%s %d player(s)."):format(if on then "Hid" else "Revealed", #players)
end
