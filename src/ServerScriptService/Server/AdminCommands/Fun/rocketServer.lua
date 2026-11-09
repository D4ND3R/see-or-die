local ServerScriptService = game:GetService("ServerScriptService")
local Modules = ServerScriptService.Server.Modules
local AdminService = require(Modules.AdminService)
local AdminFun = require(Modules.AdminFun)
local S = AdminService.Services
local EffectService = require(Modules.EffectService)
return function(_, players: { Player })
	for _, player in players do
		local root = AdminFun.Root(player)
		if not root then
			continue
		end
		task.spawn(function()
			AdminFun.Grace(player, 8)
			local fire = Instance.new("Fire")
			fire.Size = 8
			fire.Heat = 20
			fire.Parent = root
			local started = os.clock()
			while os.clock() - started < 2.5 and root.Parent do
				root.AssemblyLinearVelocity = Vector3.new(0, 90, 0)
				task.wait()
			end
			fire:Destroy()
			if root.Parent then
				EffectService.Play("BigExplosion", root.Position)
				local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
				if humanoid then
					humanoid.Health = 0
				end
			end
		end)
	end
	return ("Launched %d rocket(s). Godspeed."):format(#players)
end
