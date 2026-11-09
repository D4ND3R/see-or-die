local LiveOpsService = require(game:GetService("ServerScriptService").Server.Modules.LiveOpsService)

return function(context, code: string, coins: number, hours: number, maxUses: number, boost: number, minutes: number)
	local reward: { [string]: any } = {}
	if coins > 0 then
		reward.Coins = coins
	end
	if boost > 1 and minutes > 0 then
		reward.Boost = { Multiplier = boost, Minutes = minutes }
	end
	if next(reward) == nil then
		return "The code needs a reward (coins and/or a boost)."
	end
	local ok, err = LiveOpsService.AddCode(code, reward, { Hours = hours, MaxUses = maxUses }, if context.Executor then context.Executor.Name else "server")
	if not ok then
		return ("Couldn't create the code: %s"):format(tostring(err))
	end
	return ("Code %s is live in all servers%s%s."):format(
		string.upper(code),
		if hours > 0 then (" for %gh"):format(hours) else "",
		if maxUses > 0 then (", %d uses"):format(maxUses) else ""
	)
end
