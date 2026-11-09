local LiveOpsService = require(game:GetService("ServerScriptService").Server.Modules.LiveOpsService)

return function(context, code: string)
	local ok, err = LiveOpsService.RemoveCode(code, if context.Executor then context.Executor.Name else "server")
	return if ok then ("Code %s removed from all servers."):format(string.upper(code)) else ("Couldn't remove it: %s"):format(tostring(err))
end
