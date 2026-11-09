local AdminService = require(game:GetService("ServerScriptService").Server.Modules.AdminService)
local S = AdminService.Services

return function(context, userId: number, hours: number, reason: string)
	local ok, err = S.AntiCheatService.Ban(userId, hours, reason, context.Executor and context.Executor.Name)
	return if ok then ("Banned %d."):format(userId) else ("Couldn't ban: %s"):format(tostring(err))
end
