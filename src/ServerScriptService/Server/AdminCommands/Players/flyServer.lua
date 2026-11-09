local ServerScriptService = game:GetService("ServerScriptService")
local Modules = ServerScriptService.Server.Modules
local AdminService = require(Modules.AdminService)
local AdminFun = require(Modules.AdminFun)
local S = AdminService.Services
return function(_, players: { Player }, on: boolean, speed: number)
	for _, player in players do
		AdminFun.SetFly(player, on, math.clamp(speed, 5, 400))
	end
	return ("%s %d player(s)."):format(if on then "Flying:" else "Landed:", #players)
end
