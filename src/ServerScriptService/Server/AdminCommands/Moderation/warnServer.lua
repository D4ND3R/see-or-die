local AdminService = require(game:GetService("ServerScriptService").Server.Modules.AdminService)
local S = AdminService.Services

return function(_, players: { Player }, message: string)
	for _, player in players do
		S.DataService.Notify(player, "Toast", { Text = "Warning: " .. message, Icon = "IconWarning" })
	end
	return ("Warned %d player(s)."):format(#players)
end
