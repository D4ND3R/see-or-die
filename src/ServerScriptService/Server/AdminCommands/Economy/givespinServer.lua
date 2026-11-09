local ServerScriptService = game:GetService("ServerScriptService")
local Modules = ServerScriptService.Server.Modules
local AdminService = require(Modules.AdminService)
local AdminFun = require(Modules.AdminFun)
local S = AdminService.Services
local ShopService = require(Modules.ShopService)
return function(_, players: { Player }, spin: string)
	local given = 0
	for _, player in players do
		if ShopService.GrantSpin(player, spin) then
			given += 1
		end
	end
	return ("Gave a %s to %d player(s)."):format(spin, given)
end
