local ServerScriptService = game:GetService("ServerScriptService")
local Modules = ServerScriptService.Server.Modules
local AdminService = require(Modules.AdminService)
local AdminFun = require(Modules.AdminFun)
local S = AdminService.Services
local TextService = game:GetService("TextService")

return function(context, minutes: number, coins: string, speed: number, gravity: number, disco: boolean, message: string)
	-- Filtro obligatorio de Roblox: el mensaje lo ven todos
	if context.Executor then
		local ok, filtered = pcall(function()
			local result = TextService:FilterStringAsync(message, context.Executor.UserId, Enum.TextFilterContext.PublicChat)
			return result:GetNonChatStringForBroadcastAsync()
		end)
		if not ok then
			return "Couldn't filter the message, try again."
		end
		message = filtered
	end
	AdminFun.StartAbuse({
		Minutes = math.clamp(minutes, 0.5, 120),
		CoinMultiplier = tonumber(coins) or 1,
		Speed = math.clamp(speed, 0.2, 5),
		Gravity = math.clamp(gravity, 5, 500),
		Disco = disco,
		Message = message,
	})
	return ("Admin Abuse started for %g min."):format(minutes)
end
