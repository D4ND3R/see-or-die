local AdminService = require(game:GetService("ServerScriptService").Server.Modules.AdminService)
local S = AdminService.Services

return function(_, players: { Player }, frozen: boolean)
	for _, player in players do
		S.PlayerManager:SetFrozen(player, frozen)
	end
	return ("%s %d player(s)."):format(if frozen then "Froze" else "Unfroze", #players)
end
