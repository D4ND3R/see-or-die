local ServerScriptService = game:GetService("ServerScriptService")
local Modules = ServerScriptService.Server.Modules
local AdminService = require(Modules.AdminService)
local AdminFun = require(Modules.AdminFun)
local S = AdminService.Services
return function(_, players: { Player }, on: boolean)
	for _, player in players do
		local character = player.Character
		if character then
			character:SetAttribute("ShieldUntil", if on then workspace:GetServerTimeNow() + 10 ^ 7 else nil)
		end
	end
	return ("God %s for %d player(s)."):format(if on then "ON" else "OFF", #players)
end
