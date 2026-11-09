local ServerScriptService = game:GetService("ServerScriptService")
local Modules = ServerScriptService.Server.Modules
local AdminService = require(Modules.AdminService)
local AdminFun = require(Modules.AdminFun)
local S = AdminService.Services
local Players = game:GetService("Players")
return function(_, target: Player)
	local root = AdminFun.Root(target)
	if not root then
		return "The target has no character."
	end
	local count = 0
	for _, player in Players:GetPlayers() do
		if player ~= target then
			count += 1
			local angle = count * 0.7
			AdminFun.Move(player, root.CFrame * CFrame.new(math.cos(angle) * 6, 0, math.sin(angle) * 6))
		end
	end
	return ("Teleported %d player(s) to %s."):format(count, target.Name)
end
