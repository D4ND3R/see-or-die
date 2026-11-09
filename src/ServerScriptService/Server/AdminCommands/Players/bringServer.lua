local ServerScriptService = game:GetService("ServerScriptService")
local Modules = ServerScriptService.Server.Modules
local AdminService = require(Modules.AdminService)
local AdminFun = require(Modules.AdminFun)
local S = AdminService.Services
return function(context, players: { Player })
	local me = context.Executor
	local root = me and AdminFun.Root(me)
	if not root then
		return "You need a character."
	end
	for index, player in players do
		if player ~= me then
			AdminFun.Move(player, root.CFrame * CFrame.new((index % 4) * 3 - 4.5, 0, -5))
		end
	end
	return ("Brought %d player(s)."):format(#players)
end
