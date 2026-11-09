local LiveOpsService = require(game:GetService("ServerScriptService").Server.Modules.LiveOpsService)

-- Tipo del objeto en los premios (RewardService → ShopService.GrantItem)
local ITEM_KINDS = { { "Skin", 5 }, { "Weapon", 6 }, { "Ability", 7 }, { "Emote", 8 } }

return function(context, code: string, coins: number, boost: string, minutes: number, skin: string, weapon: string, ability: string, emote: string, maxUses: number, hours: number)
	local reward: { [string]: any } = {}
	local parts = {}
	if coins > 0 then
		reward.Coins = coins
		table.insert(parts, ("%d coins"):format(coins))
	end
	local multiplier = tonumber(boost) or 1
	if multiplier > 1 and minutes > 0 then
		reward.Boost = { Multiplier = multiplier, Minutes = minutes }
		table.insert(parts, ("x%d coins for %g min"):format(multiplier, minutes))
	end
	local values = { skin, weapon, ability, emote }
	local items = {}
	for index, entry in ITEM_KINDS do
		local id = values[index]
		if id and id ~= "None" then
			table.insert(items, { Kind = entry[1], Id = id })
			table.insert(parts, ("%s %s"):format(entry[1]:lower(), id))
		end
	end
	if #items > 0 then
		reward.Items = items
	end
	if next(reward) == nil then
		return "The code needs at least one reward (coins, boost, skin, weapon, ability or emote)."
	end
	local ok, err = LiveOpsService.AddCode(code, reward, { Hours = hours, MaxUses = maxUses }, if context.Executor then context.Executor.Name else "server")
	if not ok then
		return ("Couldn't create the code: %s"):format(tostring(err))
	end
	return ("Code %s is live in all servers: %s%s%s."):format(
		string.upper(code),
		table.concat(parts, ", "),
		if hours > 0 then (" · expires in %gh"):format(hours) else "",
		if maxUses > 0 then (" · %d uses"):format(maxUses) else ""
	)
end
