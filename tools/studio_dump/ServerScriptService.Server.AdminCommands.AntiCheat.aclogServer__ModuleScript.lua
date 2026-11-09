local AdminService = require(game:GetService("ServerScriptService").Server.Modules.AdminService)
local S = AdminService.Services

return function(context, count: number)
	local entries = S.AntiCheatService.GetLog(count)
	if #entries == 0 then
		return "No flags yet."
	end
	for _, entry in entries do
		context:Reply(("%s  %s +%d %s %s → %d"):format(os.date("!%H:%M:%S", entry.Time), entry.Name, entry.Points, entry.Reason, entry.Detail or "", entry.Score))
	end
	return ""
end
