local ServerScriptService = game:GetService("ServerScriptService")
local Modules = ServerScriptService.Server.Modules
local AdminService = require(Modules.AdminService)
local AdminFun = require(Modules.AdminFun)
local S = AdminService.Services
return function(_, players: { Player }, kind: string, id: string)
	local removed = 0
	for _, player in players do
		local profile = S.DataService.Get(player)
		local list = profile and (profile.Owned :: any)[kind]
		if list and list[id] then
			list[id] = nil
			S.DataService.MarkDirty(player)
			removed += 1
		end
	end
	return ("Removed %s/%s from %d player(s)."):format(kind, id, removed)
end
