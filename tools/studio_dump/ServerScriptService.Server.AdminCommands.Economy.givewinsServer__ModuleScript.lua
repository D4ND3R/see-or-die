local AdminService = require(game:GetService("ServerScriptService").Server.Modules.AdminService)
local S = AdminService.Services

return function(_, players: { Player }, amount: number)
	for _, player in players do
		for _ = 1, math.clamp(amount, 0, 1000) do
			S.DataService.AddWin(player)
		end
	end
	return ("+%d wins to %d player(s)."):format(amount, #players)
end
