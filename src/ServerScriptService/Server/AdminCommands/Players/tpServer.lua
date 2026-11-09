local ServerScriptService = game:GetService("ServerScriptService")
local Modules = ServerScriptService.Server.Modules
local AdminService = require(Modules.AdminService)
local AdminFun = require(Modules.AdminFun)
local S = AdminService.Services
return function(_, players: { Player }, target: Player)
	local root = AdminFun.Root(target)
	if not root then
		return "The target has no character."
	end
	for index, player in players do
		if player ~= target then
			AdminFun.Move(player, root.CFrame * CFrame.new((index % 4) * 3 - 4.5, 0, 4))
		end
	end
	return ("Teleported %d player(s) to %s."):format(#players, target.Name)
end
