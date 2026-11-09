local ServerScriptService = game:GetService("ServerScriptService")
local Modules = ServerScriptService.Server.Modules
local AdminService = require(Modules.AdminService)
local AdminFun = require(Modules.AdminFun)
local S = AdminService.Services
local Players = game:GetService("Players")
local EffectService = require(Modules.EffectService)
return function(_, coins: number)
	coins = math.clamp(coins, 0, 100000)
	for _, player in Players:GetPlayers() do
		S.DataService.AddCoins(player, coins, false)
		S.DataService.Notify(player, "Toast", { Text = ("IT'S RAINING COINS! +%d"):format(coins), Icon = "IconChest" })
		local root = AdminFun.Root(player)
		if root then
			EffectService.Play("Heal", root)
		end
	end
	return ("Gave %d coins to everyone."):format(coins)
end
