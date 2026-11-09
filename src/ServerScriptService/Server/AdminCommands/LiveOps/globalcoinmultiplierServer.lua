local GlobalEventsService = require(game:GetService("ServerScriptService").Server.Modules.GlobalEventsService)

return function(_, multiplier: number, minutes: number)
	multiplier = math.clamp(multiplier, 1, 10)
	minutes = math.clamp(minutes, 0, 1440)
	local ok, err = GlobalEventsService.SetCoinMultiplier(multiplier, minutes)
	local text = if multiplier > 1 then ("Global coins x%g for %g min."):format(multiplier, minutes) else "Global coin multiplier removed."
	if not ok then
		return text .. " (Only in this server: " .. tostring(err) .. ")"
	end
	return text .. " Sent to all servers."
end
