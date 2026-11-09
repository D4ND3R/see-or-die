local ServerScriptService = game:GetService("ServerScriptService")
local Modules = ServerScriptService.Server.Modules
local AdminService = require(Modules.AdminService)
local AdminFun = require(Modules.AdminFun)
local S = AdminService.Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local EmotesConfig = require(ReplicatedStorage:WaitForChild("Settings").EmotesConfig)
local AnimationSpec = require(ReplicatedStorage.Shared.Modules.AnimationSpec)
return function(_, players: { Player }, emoteId: string)
	local emote = EmotesConfig.Emotes[emoteId]
	if not emote then
		return "Unknown emote."
	end
	for _, player in players do
		local character = player.Character
		if character then
			character:SetAttribute("EmoteClip", AnimationSpec.Key(emote.Clip))
			character:SetAttribute("EmoteSpeed", emote.Speed or 1)
			character:SetAttribute("EmoteStamp", workspace:GetServerTimeNow())
		end
	end
	return ("%d player(s) are dancing %s."):format(#players, emote.Name)
end
