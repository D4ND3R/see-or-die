local AdminService = require(game:GetService("ServerScriptService").Server.Modules.AdminService)
local S = AdminService.Services

return function(_, players: { Player }, multiplier: number, minutes: number)
	for _, player in players do
		S.DataService.AddBoost(player, multiplier, minutes)
	end
	return ("x%g coins for %g min to %d player(s)."):format(multiplier, minutes, #players)
end
