local GlobalEventsService = require(game:GetService("ServerScriptService").Server.Modules.GlobalEventsService)

return function()
	local lines = {}
	local multiplier, left = GlobalEventsService.GetCoinMultiplier()
	if left > 0 then
		table.insert(lines, ("Global coins x%g · %d:%02d left"):format(multiplier, left // 60, left % 60))
	end
	local abuseEnds = workspace:GetAttribute("AdminAbuseEndsAt")
	if type(abuseEnds) == "number" then
		local abuseLeft = math.max(0, math.floor(abuseEnds - workspace:GetServerTimeNow()))
		table.insert(lines, ("%s · %d:%02d left"):format(tostring(workspace:GetAttribute("AdminAbuseTitle") or "ADMIN ABUSE"), abuseLeft // 60, abuseLeft % 60))
	end
	return if #lines > 0 then table.concat(lines, "\n") else "No global events running."
end
