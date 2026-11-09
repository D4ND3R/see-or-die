local AdminService = require(game:GetService("ServerScriptService").Server.Modules.AdminService)
local S = AdminService.Services

return function(_, message: string)
	for _, player in game:GetService("Players"):GetPlayers() do
		player:Kick(message)
	end
	return "Shutting down."
end
