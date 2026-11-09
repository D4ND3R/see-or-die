--!strict
--[[
	Clásico
	Un ciego (con su arma) intenta eliminar a todos. Los supervivientes no tienen armas.
	  · Gana el ciego si no queda ningún superviviente.
	  · Ganan los supervivientes vivos si se acaba el tiempo o si el ciego muere.
]]

local GameModes = require(script.Parent)

local BLIND_SPEED = 1.15

local Classic = {}

local function survivorsWin(ctx: GameModes.Context): GameModes.Result
	return {
		Winners = ctx.Alive("survivor"),
		Title = "SURVIVORS WIN!",
		Subtitle = "They held out until the end.",
		Color = Color3.fromRGB(110, 220, 140),
	}
end

local function blindWins(ctx: GameModes.Context): GameModes.Result
	local winners: { Player } = {}
	for _, player in ctx.Players do
		if player:GetAttribute("Role") == "blind" and player.Parent then
			table.insert(winners, player)
		end
	end
	return {
		Winners = winners,
		Title = "THE BLIND WINS!",
		Subtitle = "No one is left standing.",
		Color = Color3.fromRGB(255, 95, 95),
	}
end

function Classic.Setup(ctx: GameModes.Context)
	GameModes.SetupBlindVsSurvivors(ctx, 1, BLIND_SPEED, false)
end

function Classic.CheckWinner(ctx: GameModes.Context): GameModes.Result?
	local blinds = #ctx.Alive("blind")
	local survivors = #ctx.Alive("survivor")
	if blinds == 0 and survivors == 0 then
		return { Winners = {}, Title = "DRAW", Draw = true }
	elseif blinds == 0 then
		return survivorsWin(ctx)
	elseif survivors == 0 then
		return blindWins(ctx)
	end
	return nil
end

function Classic.OnTimeUp(ctx: GameModes.Context): GameModes.Result
	if #ctx.Alive("survivor") > 0 then
		return survivorsWin(ctx)
	end
	return blindWins(ctx)
end

return Classic
