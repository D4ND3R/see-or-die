local ServerScriptService = game:GetService("ServerScriptService")
local Modules = ServerScriptService.Server.Modules
local AdminService = require(Modules.AdminService)
local AdminFun = require(Modules.AdminFun)
local S = AdminService.Services
return function(_, players: { Player }, scale: number)
	scale = math.clamp(scale, 0.3, 8)
	for _, player in players do
		local head = player.Character and player.Character:FindFirstChild("Head")
		local mesh = head and head:FindFirstChildWhichIsA("SpecialMesh")
		if mesh then
			if mesh:GetAttribute("AdminScale") == nil then
				mesh:SetAttribute("AdminScale", mesh.Scale)
			end
			mesh.Scale = (mesh:GetAttribute("AdminScale") :: Vector3) * scale
		end
	end
	return ("Big heads for %d player(s)."):format(#players)
end
