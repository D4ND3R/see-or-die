local LiveOpsService = require(game:GetService("ServerScriptService").Server.Modules.LiveOpsService)
local RewardsConfig = require(game:GetService("ReplicatedStorage"):WaitForChild("Settings"):WaitForChild("RewardsConfig"))

return function(context)
	local list = LiveOpsService.ListCodes()
	if #list == 0 then
		return "There are no codes."
	end
	for _, entry in list do
		local expires = if entry.Expires then (if entry.Expires < os.time() then "  EXPIRED" else ("  expires in %.1fh"):format((entry.Expires - os.time()) / 3600)) else ""
		context:Reply(("%s [%s]  %s%s%s"):format(entry.Code, entry.Source, RewardsConfig.Describe(entry.Reward), expires, if entry.MaxUses then ("  max %d uses"):format(entry.MaxUses) else ""))
	end
	return ("%d code(s)."):format(#list)
end
