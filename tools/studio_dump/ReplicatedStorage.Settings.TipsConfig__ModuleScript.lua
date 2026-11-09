--!strict
--[[
	TipsConfig
	Tipo: ModuleScript
	Ruta: ReplicatedStorage > Settings > TipsConfig

	Consejos que salen en las pantallas de carga (al entrar y al empezar cada partida).
	Edítalos libremente.
]]

local TipsConfig = {}

TipsConfig.Tips = {
	"The Blind can't see anything: they follow noises, footprints and their echo.",
	"Running with Shift makes noise. Walking is quieter.",
	"The dash (E) gets you out of trouble, but the Blind can hear it.",
	"Survivors whistle on their own every few seconds: don't stand still!",
	"Press G to open your emote wheel.",
	"In the MENU you can pick your abilities, weapon and emotes.",
	"Coins you pick up on the map are added to your balance when the round ends.",
	"With the 3 Abilities pass you bring one extra ability to every match.",
	"In King mode nobody deals damage: hit the king to steal the crown.",
	"In Infection, anyone the Blind takes down becomes Blind.",
	"From the lobby you can spectate the match being played.",
	"In Settings you can change the volume, sensitivity and field of view.",
}

function TipsConfig.Random(random: Random?): string
	local generator = random or Random.new()
	return TipsConfig.Tips[generator:NextInteger(1, #TipsConfig.Tips)]
end

return TipsConfig
