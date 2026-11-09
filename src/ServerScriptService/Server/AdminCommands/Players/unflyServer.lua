local ServerScriptService = game:GetService("ServerScriptService")
local Modules = ServerScriptService.Server.Modules
local AdminService = require(Modules.AdminService)
local AdminFun = require(Modules.AdminFun)
local S = AdminService.Services
return function(_, players: { Player })
	for _, player in players do
		AdminFun.SetFly(player, false)
	end
	return ("Landed %d player(s)."):format(#players)
end
