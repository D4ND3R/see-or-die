local AdminService = require(game:GetService("ServerScriptService").Server.Modules.AdminService)
local S = AdminService.Services

return function(_, players: { Player }, pass: string)
	for _, player in players do
		S.DataService.GrantPass(player, pass)
	end
	return ("Gave %s to %d player(s)."):format(pass, #players)
end
