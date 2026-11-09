local AdminService = require(game:GetService("ServerScriptService").Server.Modules.AdminService)
local S = AdminService.Services

return function(context, players: { Player }, hours: number, reason: string)
	local done = {}
	for _, player in players do
		local ok, err = S.AntiCheatService.Ban(player.UserId, hours, reason, context.Executor and context.Executor.Name)
		if ok then
			player:Kick(reason)
			table.insert(done, player.Name)
		else
			context:Reply(("%s: %s"):format(player.Name, tostring(err)), Color3.fromRGB(255, 90, 90))
		end
	end
	return ("Banned %d player(s): %s"):format(#done, table.concat(done, ", "))
end
