local GlobalEventsService = require(game:GetService("ServerScriptService").Server.Modules.GlobalEventsService)

return function()
	local ok, err = GlobalEventsService.SetCoinMultiplier(1, 0)
	if not ok then
		return "Removed here, but other servers couldn't be told: " .. tostring(err)
	end
	return "Global coin multiplier removed in all servers."
end
