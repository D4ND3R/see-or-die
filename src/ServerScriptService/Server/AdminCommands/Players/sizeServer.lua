local ServerScriptService = game:GetService("ServerScriptService")
local Modules = ServerScriptService.Server.Modules
local AdminService = require(Modules.AdminService)
local AdminFun = require(Modules.AdminFun)
local S = AdminService.Services
return function(_, players: { Player }, scale: number)
	scale = math.clamp(scale, 0.2, 6)
	for _, player in players do
		local character = player.Character
		if character then
			AdminFun.Grace(player, 3)
			pcall(function()
				character:ScaleTo(scale)
			end)
		end
	end
	return ("Scaled %d player(s) to x%g."):format(#players, scale)
end
