--!strict
--[[
	Pilla-pilla
	El ciego la lleva. Sin armas: atrapa con un clic (CatchService, modo de atrapar en
	ModesConfig). Si atrapa a un superviviente, se intercambian: el atrapado pasa a ser el ciego. Quien acaba de dejar de serlo es inmune
	unos segundos (no se la pueden devolver al momento).
	  · Al acabar el tiempo, quien sea el ciego pierde; ganan todos los demás.
]]

local Players = game:GetService("Players")
local ServerScriptService = game:GetService("ServerScriptService")

local GameModes = require(script.Parent)
local EffectService = require(ServerScriptService.Server.Modules.EffectService)

local IT_SPEED = 1.15
local IMMUNITY = 3

local Tag = {}

local function makeIt(ctx: GameModes.Context, player: Player, previous: Player?)
	if previous and previous.Parent == Players then
		ctx.StripWeapons(previous)
		ctx.SetRole(previous, "survivor", "Survivor", 1)
		ctx.Data.ImmuneUntil = ctx.Data.ImmuneUntil or {}
		ctx.Data.ImmuneUntil[previous] = os.clock() + IMMUNITY
	end
	ctx.Data.It = player
	ctx.SetRole(player, "blind", "Blind", IT_SPEED)
	ctx.StripWeapons(player) -- sin arma: se atrapa con un clic
end

function Tag.Setup(ctx: GameModes.Context)
	local order = GameModes.Shuffle(ctx.Players, ctx.Random)
	for index, player in order do
		ctx.SetRole(player, "survivor", "Survivor", 1)
		ctx.Teleport(player, ctx.SpawnFor(if index == 1 then "Blind" else "Survivor", index))
	end
	if order[1] then
		makeIt(ctx, order[1], nil)
	end
end

function Tag.Rule(ctx: GameModes.Context, attacker: Player?, target: Player): string
	if not attacker or attacker ~= ctx.Data.It or target == attacker then
		return "none"
	end
	if target:GetAttribute("Status") ~= "game" or target:GetAttribute("Role") ~= "survivor" then
		return "none"
	end
	local immune = ctx.Data.ImmuneUntil and ctx.Data.ImmuneUntil[target]
	if immune and os.clock() < immune then
		return "none"
	end
	return "push"
end

function Tag.OnHit(ctx: GameModes.Context, attacker: Player?, target: Player?, _info: any, result: string)
	if result ~= "push" or not attacker or not target or attacker ~= ctx.Data.It then
		return
	end
	makeIt(ctx, target, attacker)
	local character = target.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if root and root:IsA("BasePart") then
		EffectService.Play("Tagged", root)
	end
	ctx.Announce({ target }, "YOU GOT TAGGED! You're the Blind now", "IconArm")
	ctx.Announce({ attacker }, "Tagged! You're not it anymore", "IconCheck")
end

-- Caídas: vuelve con el mismo papel
function Tag.OnKilled(ctx: GameModes.Context, _killer: Player?, victim: Player): boolean
	task.delay(2, function()
		ctx.Respawn(victim, function(_character)
			local isIt = ctx.Data.It == victim
			ctx.Teleport(victim, ctx.SpawnFor(if isIt then "Blind" else "Survivor", ctx.Random:NextInteger(1, 8)))
		end)
	end)
	return true
end

-- Caer al vacío no mata: vuelve al mapa con su papel (RoundModule.onVoid)
function Tag.Rescue(ctx: GameModes.Context, player: Player): CFrame
	local isIt = ctx.Data.It == player
	return ctx.SpawnFor(if isIt then "Blind" else "Survivor", ctx.Random:NextInteger(1, 8))
end

-- Sigue en la partida (aunque esté reapareciendo tras caerse)
local function inMatch(player: Player): boolean
	return player.Parent == Players and player:GetAttribute("Status") == "game"
end

function Tag.CheckWinner(ctx: GameModes.Context): GameModes.Result?
	local it = ctx.Data.It
	if it and not inMatch(it) then
		-- El que la llevaba se fue: la lleva otro al azar
		local alive = ctx.Alive(nil)
		if #alive > 0 then
			makeIt(ctx, alive[ctx.Random:NextInteger(1, #alive)], nil)
		else
			ctx.Data.It = nil
		end
	end
	if ctx.Solo then
		return nil
	end
	local remaining = 0
	for _, player in ctx.Players do
		if inMatch(player) then
			remaining += 1
		end
	end
	if remaining <= 1 and #ctx.Players > 1 then
		return { Winners = {}, Title = "TAG IS OVER!", Subtitle = "There's no one left to play with.", Draw = true }
	end
	return nil
end

function Tag.OnTimeUp(ctx: GameModes.Context): GameModes.Result
	local it = ctx.Data.It
	local winners: { Player } = {}
	for _, player in ctx.Players do
		if inMatch(player) and player ~= it then
			table.insert(winners, player)
		end
	end
	if it and inMatch(it) then
		ctx.Eliminate(it)
	end
	return {
		Winners = winners,
		Title = if it then ("%s WAS IT!"):format(string.upper(it.DisplayName)) else "TAG IS OVER!",
		Subtitle = "Everyone else wins.",
		Color = Color3.fromRGB(90, 200, 255),
	}
end

return Tag
