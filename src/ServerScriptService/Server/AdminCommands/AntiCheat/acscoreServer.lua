local AdminService = require(game:GetService("ServerScriptService").Server.Modules.AdminService)
local S = AdminService.Services

return function(context, players: { Player })
	for _, player in players do
		context:Reply(("%s: %d points%s"):format(player.Name, math.floor(S.AntiCheatService.GetScore(player)), if S.AntiCheatService.IsExempt(player) then " (exempt)" else ""))
	end
	return ""
end
