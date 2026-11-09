local ServerScriptService = game:GetService("ServerScriptService")
local Modules = ServerScriptService.Server.Modules
local AdminService = require(Modules.AdminService)
local AdminFun = require(Modules.AdminFun)
local S = AdminService.Services
return function(_, mapName: string)
	if not S.RoundSystem:SetNextMap(mapName) then
		return ("No map called '%s'. Maps: %s"):format(mapName, table.concat(S.RoundSystem:GetMapNames(), ", "))
	end
	return ("Next map: %s."):format(mapName)
end
