local ServerScriptService = game:GetService("ServerScriptService")
local Modules = ServerScriptService.Server.Modules
local GlobalAbuseService = require(Modules.GlobalAbuseService)

return function(context, minutes: number, coins: string, coinsPerMinute: number, freeSpin: string, chaos: boolean, chaosEvery: number, fireworks: boolean, speed: number, gravity: number, disco: boolean, message: string)
	minutes = math.clamp(minutes, 1, 180)
	local ok, err = GlobalAbuseService.Launch({
		Minutes = minutes,
		CoinMultiplier = tonumber(coins) or 1,
		CoinsPerMinute = math.clamp(coinsPerMinute, 0, 5000),
		FreeSpin = if freeSpin ~= "None" then freeSpin else nil,
		Chaos = chaos,
		ChaosEvery = math.clamp(chaosEvery, 10, 600),
		Fireworks = fireworks,
		Speed = math.clamp(speed, 0.2, 5),
		Gravity = math.clamp(gravity, 5, 500),
		Disco = disco,
		Message = message,
	}, context.Executor)
	if not ok then
		return "Global Admin Abuse failed: " .. tostring(err)
	end
	return ("GLOBAL ADMIN ABUSE started in all servers for %g min.%s"):format(minutes, if err then " " .. err else "")
end
