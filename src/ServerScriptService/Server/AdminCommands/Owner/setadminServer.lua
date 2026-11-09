local AdminService = require(game:GetService("ServerScriptService").Server.Modules.AdminService)
local S = AdminService.Services

return function(_, player: Player, level: number)
	player:SetAttribute("AdminLevel", math.clamp(level, 0, 3))
	return ("%s is now level %d (until they leave)."):format(player.Name, math.clamp(level, 0, 3))
end
