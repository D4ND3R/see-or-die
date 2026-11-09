local GlobalEventsService = require(game:GetService("ServerScriptService").Server.Modules.GlobalEventsService)

return function(_, amount: number)
	amount = math.clamp(amount, 1, 100000)
	local ok, err = GlobalEventsService.Gift("Coins", amount)
	if not ok then
		return ("+%d coins given in this server only: %s"):format(amount, tostring(err))
	end
	return ("+%d coins for everyone online in all servers."):format(amount)
end
