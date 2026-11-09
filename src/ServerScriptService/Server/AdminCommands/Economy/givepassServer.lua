local AdminService = require(game:GetService("ServerScriptService").Server.Modules.AdminService)
local S = AdminService.Services

return function(_, players: { Player }, pass: string)
	local given, pending = 0, 0
	for _, player in players do
		-- Se guarda en sus datos al momento: no se pierde al salir y volver a entrar
		if S.DataService.GrantPass(player, pass) then
			given += 1
		else
			pending += 1
		end
	end
	if pending > 0 then
		return ("Gave %s to %d player(s). %d still loading or can't save right now (it will be applied when their data loads)."):format(pass, given, pending)
	end
	return ("Gave %s to %d player(s) (saved)."):format(pass, given)
end
