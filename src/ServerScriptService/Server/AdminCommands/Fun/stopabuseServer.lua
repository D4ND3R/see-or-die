local ServerScriptService = game:GetService("ServerScriptService")
local Modules = ServerScriptService.Server.Modules
local AdminService = require(Modules.AdminService)
local AdminFun = require(Modules.AdminFun)
local S = AdminService.Services
return function()
	if not AdminFun.IsAbuseActive() then
		return "There's no Admin Abuse running."
	end
	AdminFun.StopAbuse()
	return "Admin Abuse ended."
end
