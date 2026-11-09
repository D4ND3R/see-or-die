local ServerScriptService = game:GetService("ServerScriptService")
local Modules = ServerScriptService.Server.Modules
local AdminService = require(Modules.AdminService)
local AdminFun = require(Modules.AdminFun)
local S = AdminService.Services
return function(_, players: { Player }, pass: string)
	local count = 0
	for _, player in players do
		if S.DataService.RevokePass(player, pass) then
			count += 1
		end
	end
	return ("Revoked %s from %d player(s) (players who bought it keep it)."):format(pass, count)
end
