--!strict
--[[
	Guerra de ciegos
	Dos equipos (rojo y azul), todos ciegos y con su arma. Cada uno ve siempre el contorno
	de sus compañeros (BlindVision). Los compañeros no se dañan ni chocan.
	  · Gana el equipo que deje sin nadie al otro.
	  · Si se acaba el tiempo, gana el equipo con más vivos (si empatan, empate).
]]

local GameModes = require(script.Parent)

local TeamBlindness = {}

-- Gana todo el equipo, también los compañeros eliminados (al morir pasan al equipo Lobby,
-- por eso se usa el reparto guardado en Setup)
local function teamResult(ctx: GameModes.Context, team: string): GameModes.Result
	local winners: { Player } = {}
	for _, player in ctx.Players do
		if player.Parent and ctx.Data.TeamOf and ctx.Data.TeamOf[player] == team then
			table.insert(winners, player)
		end
	end
	local isRed = team == "Red"
	return {
		Winners = winners,
		Title = if isRed then "RED TEAM WINS!" else "BLUE TEAM WINS!",
		Color = if isRed then Color3.fromRGB(255, 90, 90) else Color3.fromRGB(90, 150, 255),
	}
end

function TeamBlindness.Setup(ctx: GameModes.Context)
	local order = GameModes.Shuffle(ctx.Players, ctx.Random)
	local redIndex, blueIndex = 0, 0
	ctx.Data.TeamOf = {}
	for index, player in order do
		local red = index % 2 == 1
		ctx.Data.TeamOf[player] = if red then "Red" else "Blue"
		ctx.SetRole(player, "blind", if red then "Red" else "Blue", 1)
		ctx.GiveWeapon(player, nil)
		if red then
			redIndex += 1
			ctx.Teleport(player, ctx.SpawnFor("Blind", redIndex))
		else
			blueIndex += 1
			ctx.Teleport(player, ctx.SpawnFor("Survivor", blueIndex))
		end
	end
end

function TeamBlindness.CheckWinner(ctx: GameModes.Context): GameModes.Result?
	local red = #ctx.AliveInTeam("Red")
	local blue = #ctx.AliveInTeam("Blue")
	if red == 0 and blue == 0 then
		return { Winners = {}, Title = "DRAW", Draw = true }
	elseif red == 0 then
		return teamResult(ctx, "Blue")
	elseif blue == 0 then
		return teamResult(ctx, "Red")
	end
	return nil
end

function TeamBlindness.OnTimeUp(ctx: GameModes.Context): GameModes.Result
	local red = #ctx.AliveInTeam("Red")
	local blue = #ctx.AliveInTeam("Blue")
	if red > blue then
		return teamResult(ctx, "Red")
	elseif blue > red then
		return teamResult(ctx, "Blue")
	end
	return { Winners = {}, Title = "DRAW", Subtitle = "Both teams are still standing.", Draw = true }
end

return TeamBlindness
