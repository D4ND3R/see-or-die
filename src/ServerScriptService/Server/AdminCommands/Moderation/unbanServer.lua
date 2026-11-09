local AdminService = require(game:GetService("ServerScriptService").Server.Modules.AdminService)
local S = AdminService.Services

return function(_, userId: number)
	local ok, err = S.AntiCheatService.Unban(userId)
	return if ok then ("Unbanned %d."):format(userId) else ("Couldn't unban: %s"):format(tostring(err))
end
