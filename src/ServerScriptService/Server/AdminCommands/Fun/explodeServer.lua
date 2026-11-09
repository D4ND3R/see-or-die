local ServerScriptService = game:GetService("ServerScriptService")
local Modules = ServerScriptService.Server.Modules
local AdminService = require(Modules.AdminService)
local AdminFun = require(Modules.AdminFun)
local S = AdminService.Services
local EffectService = require(Modules.EffectService)
return function(_, players: { Player })
	for _, player in players do
		local root = AdminFun.Root(player)
		local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
		if root and humanoid then
			EffectService.Play("BigExplosion", root.Position)
			AdminFun.Grace(player, 4)
			root.AssemblyLinearVelocity = Vector3.new(math.random(-60, 60), 120, math.random(-60, 60))
			humanoid.Health = 0
		end
	end
	return ("Exploded %d player(s)."):format(#players)
end
