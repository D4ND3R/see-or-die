local AdminService = require(game:GetService("ServerScriptService").Server.Modules.AdminService)
local S = AdminService.Services

return function()
	return ("Phase: %s  Time left: %ds  Mode: %s  Players: %s/%s"):format(
		tostring(S.RoundSystem:GetStatus()),
		S.RoundSystem:GetTime(),
		tostring(workspace:GetAttribute("RoundMode")),
		tostring(workspace:GetAttribute("EligiblePlayers")),
		tostring(workspace:GetAttribute("MinPlayers"))
	)
end
