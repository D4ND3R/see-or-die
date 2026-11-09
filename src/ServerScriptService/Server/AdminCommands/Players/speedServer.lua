local ServerScriptService = game:GetService("ServerScriptService")
local Modules = ServerScriptService.Server.Modules
local AdminService = require(Modules.AdminService)
local AdminFun = require(Modules.AdminFun)
local S = AdminService.Services
return function(_, players: { Player }, multiplier: number)
	multiplier = math.clamp(multiplier, 0, 10)
	for _, player in players do
		local character = player.Character
		if character then
			character:SetAttribute("MovementSpeedMultiplier", if multiplier == 1 then nil else multiplier)
			AdminFun.Grace(player, 2)
		end
	end
	return ("Speed x%g for %d player(s)."):format(multiplier, #players)
end
