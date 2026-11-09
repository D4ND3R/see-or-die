local ServerScriptService = game:GetService("ServerScriptService")
local Modules = ServerScriptService.Server.Modules
local AdminService = require(Modules.AdminService)
local AdminFun = require(Modules.AdminFun)
local S = AdminService.Services
return function(_, players: { Player })
	for _, player in players do
		local root = AdminFun.Root(player)
		local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
		if root and humanoid then
			AdminFun.Grace(player, 4)
			humanoid.PlatformStand = true
			root.AssemblyLinearVelocity = root.CFrame.LookVector * 40 + Vector3.new(0, 25, 0)
			root.AssemblyAngularVelocity = root.CFrame.RightVector * -12
			task.delay(2, function()
				if humanoid.Parent then
					humanoid.PlatformStand = false
					humanoid:ChangeState(Enum.HumanoidStateType.GettingUp)
				end
			end)
		end
	end
	return ("%d player(s) slipped on a banana."):format(#players)
end
