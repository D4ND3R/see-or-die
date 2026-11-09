local AdminService = require(game:GetService("ServerScriptService").Server.Modules.AdminService)
local S = AdminService.Services

return function(_, players: { Player }, weapon: string)
	for _, player in players do
		S.WeaponService.Give(player, weapon)
	end
	return ("Gave %s to %d player(s)."):format(weapon, #players)
end
