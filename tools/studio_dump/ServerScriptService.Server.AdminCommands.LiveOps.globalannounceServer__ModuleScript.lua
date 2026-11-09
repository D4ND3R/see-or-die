local LiveOpsService = require(game:GetService("ServerScriptService").Server.Modules.LiveOpsService)

return function(context, message: string, seconds: number)
	local ok, err = LiveOpsService.Announce(message, context.Executor, seconds)
	return if ok then "Announcement sent to all servers." else ("Couldn't announce: %s"):format(tostring(err))
end
