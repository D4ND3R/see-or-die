local AdminService = require(game:GetService("ServerScriptService").Server.Modules.AdminService)
local S = AdminService.Services

return function(_, players: { Player }, exempt: boolean)
	for _, player in players do
		S.AntiCheatService.SetExempt(player, exempt)
	end
	return ("%s %d player(s)."):format(if exempt then "Exempted" else "Un-exempted", #players)
end
