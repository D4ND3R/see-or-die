local AdminService = require(game:GetService("ServerScriptService").Server.Modules.AdminService)
local S = AdminService.Services

return function(context, player: Player, points: number, reason: string)
	S.AntiCheatService.Flag(player, points, reason, "by " .. (if context.Executor then context.Executor.Name else "server"))
	return ("%s now has %d points."):format(player.Name, math.floor(S.AntiCheatService.GetScore(player)))
end
