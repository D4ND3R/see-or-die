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
			EffectService.Play("ParrySuccess", root.Position)
			EffectService.Play("Earthquake", root.Position)
			local bolt = Instance.new("Part")
			bolt.Anchored = true
			bolt.CanCollide = false
			bolt.Material = Enum.Material.Neon
			bolt.Color = Color3.fromRGB(180, 220, 255)
			bolt.Size = Vector3.new(1.2, 200, 1.2)
			bolt.Position = root.Position + Vector3.new(0, 100, 0)
			bolt.Parent = workspace
			game:GetService("Debris"):AddItem(bolt, 0.25)
			humanoid.Health = 0
		end
	end
	return ("Smote %d player(s)."):format(#players)
end
