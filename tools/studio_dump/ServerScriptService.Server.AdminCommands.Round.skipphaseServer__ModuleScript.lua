local AdminService = require(game:GetService("ServerScriptService").Server.Modules.AdminService)
local S = AdminService.Services

return function()
	S.RoundSystem:SkipPhase()
	return ("Skipping %s."):format(tostring(S.RoundSystem:GetStatus()))
end
