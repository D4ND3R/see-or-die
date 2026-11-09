local ServerScriptService = game:GetService("ServerScriptService")
local Modules = ServerScriptService.Server.Modules
local AdminService = require(Modules.AdminService)
local AdminFun = require(Modules.AdminFun)
local S = AdminService.Services
local EffectService = require(Modules.EffectService)
return function(_, players: { Player }, power: number)
	for _, player in players do
		local root = AdminFun.Root(player)
		if root then
			AdminFun.Grace(player, 5)
			EffectService.Play("Stunned", root)
			root.AssemblyLinearVelocity = root.CFrame.RightVector * math.clamp(power, 10, 500) + Vector3.new(0, 30, 0)
		end
	end
	return ("Slapped %d player(s)."):format(#players)
end
