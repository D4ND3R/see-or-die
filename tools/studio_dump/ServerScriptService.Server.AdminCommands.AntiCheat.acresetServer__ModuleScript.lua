local AdminService = require(game:GetService("ServerScriptService").Server.Modules.AdminService)
local S = AdminService.Services

return function(_, players: { Player })
	for _, player in players do
		S.AntiCheatService.ResetScore(player)
	end
	return ("Reset %d player(s)."):format(#players)
end
