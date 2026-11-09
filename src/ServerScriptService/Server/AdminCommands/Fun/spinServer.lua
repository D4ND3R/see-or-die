local ServerScriptService = game:GetService("ServerScriptService")
local Modules = ServerScriptService.Server.Modules
local AdminService = require(Modules.AdminService)
local AdminFun = require(Modules.AdminFun)
local S = AdminService.Services
return function(_, players: { Player }, seconds: number)
	for _, player in players do
		local root = AdminFun.Root(player)
		if not root then
			continue
		end
		local attachment = Instance.new("Attachment")
		attachment.Parent = root
		local spinner = Instance.new("AngularVelocity")
		spinner.Attachment0 = attachment
		spinner.MaxTorque = math.huge
		spinner.AngularVelocity = Vector3.new(0, 40, 0)
		spinner.RelativeTo = Enum.ActuatorRelativeTo.World
		spinner.Parent = root
		task.delay(math.clamp(seconds, 1, 60), function()
			spinner:Destroy()
			attachment:Destroy()
		end)
	end
	return ("Spinning %d player(s)."):format(#players)
end
