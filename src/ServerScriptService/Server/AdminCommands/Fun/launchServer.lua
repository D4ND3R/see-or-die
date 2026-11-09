local ServerScriptService = game:GetService("ServerScriptService")
local Modules = ServerScriptService.Server.Modules
local AdminService = require(Modules.AdminService)
local AdminFun = require(Modules.AdminFun)
local S = AdminService.Services
return function(_, players: { Player }, power: number)
	for _, player in players do
		local root = AdminFun.Root(player)
		if root then
			AdminFun.Grace(player, 8)
			root.AssemblyLinearVelocity = Vector3.new(math.random(-20, 20), math.clamp(power, 10, 1000), math.random(-20, 20))
		end
	end
	return ("Yeeted %d player(s)."):format(#players)
end
