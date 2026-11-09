local AdminService = require(game:GetService("ServerScriptService").Server.Modules.AdminService)
local S = AdminService.Services

return function(_, players: { Player }, amount: number)
	for _, player in players do
		if amount >= 0 then
			S.DataService.AddCoins(player, amount, false)
		else
			S.DataService.SpendCoins(player, math.min(-amount, (S.DataService.Get(player) or { Coins = 0 }).Coins))
		end
	end
	return ("%+d coins to %d player(s)."):format(amount, #players)
end
