local AdminService = require(game:GetService("ServerScriptService").Server.Modules.AdminService)
local S = AdminService.Services

return function(_, mode: string)
	S.RoundSystem:SetNextMode(mode)
	return ("Next mode: %s."):format(mode)
end
