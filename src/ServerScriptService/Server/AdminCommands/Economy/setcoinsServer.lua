local ServerScriptService = game:GetService("ServerScriptService")
local Modules = ServerScriptService.Server.Modules
local AdminService = require(Modules.AdminService)
local AdminFun = require(Modules.AdminFun)
local S = AdminService.Services
return function(_, players: { Player }, amount: number)
	for _, player in players do
		local profile = S.DataService.Get(player)
		if profile then
			profile.Coins = math.max(0, math.floor(amount))
			S.DataService.MarkDirty(player)
		end
	end
	return ("Set coins to %d for %d player(s)."):format(amount, #players)
end
