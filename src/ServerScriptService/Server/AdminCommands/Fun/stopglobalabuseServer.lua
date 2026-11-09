local GlobalAbuseService = require(game:GetService("ServerScriptService").Server.Modules.GlobalAbuseService)

return function()
	local ok, err = GlobalAbuseService.StopAll()
	if not ok then
		return "Stopped here, but other servers couldn't be told: " .. tostring(err)
	end
	return "Global Admin Abuse ended in all servers."
end
