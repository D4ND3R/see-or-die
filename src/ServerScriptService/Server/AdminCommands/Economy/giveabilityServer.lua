local ServerScriptService = game:GetService("ServerScriptService")
local Modules = ServerScriptService.Server.Modules
local AdminService = require(Modules.AdminService)
local AdminFun = require(Modules.AdminFun)
local S = AdminService.Services
return function(_, players: { Player }, id: string)
	local given, had = 0, 0
	for _, player in players do
		if S.DataService.Grant(player, "Abilities", id) then
			given += 1
			S.DataService.Notify(player, "Toast", { Text = ("An admin gave you: %s"):format(id), Icon = "IconGift" })
		else
			had += 1
		end
	end
	return ("Gave ability %s to %d player(s)%s."):format(id, given, if had > 0 then (" (%d already had it or weren't loaded)"):format(had) else "")
end
