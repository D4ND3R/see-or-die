local AdminService = require(game:GetService("ServerScriptService").Server.Modules.AdminService)
local S = AdminService.Services

return function(_, players: { Player })
	for _, player in players do
		player:LoadCharacter()
	end
	return ("Respawned %d player(s)."):format(#players)
end
