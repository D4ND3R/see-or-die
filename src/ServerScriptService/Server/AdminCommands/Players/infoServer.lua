local AdminService = require(game:GetService("ServerScriptService").Server.Modules.AdminService)
local S = AdminService.Services

return function(context, player: Player)
	local profile = S.DataService.Get(player)
	context:Reply(("%s (%d)  account age %d days"):format(player.Name, player.UserId, player.AccountAge))
	context:Reply(("Status: %s  Role: %s  Alive: %s"):format(tostring(S.PlayerManager:GetStatus(player)), tostring(S.PlayerManager:GetRole(player)), tostring(S.PlayerManager:IsAlive(player))))
	if profile then
		context:Reply(("Coins: %d  Wins: %d  Weapon: %s"):format(profile.Coins, profile.Wins, tostring(profile.Weapon)))
	end
	context:Reply(("Anti-cheat: %d points  Admin level: %d"):format(math.floor(S.AntiCheatService.GetScore(player)), AdminService.GetLevel(player)))
	return ""
end
