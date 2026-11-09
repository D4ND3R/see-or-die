local GlobalEventsService = require(game:GetService("ServerScriptService").Server.Modules.GlobalEventsService)

return function(_, spin: string)
	local ok, err = GlobalEventsService.Gift("Spin", spin)
	if not ok then
		return ("%s given in this server only: %s"):format(spin, tostring(err))
	end
	return ("Free %s for everyone online in all servers."):format(spin)
end
