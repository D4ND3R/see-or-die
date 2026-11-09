--!strict
--[[
	Pilla-pilla
	El ciego la lleva (con los puños, sin daño). Si golpea a un superviviente, se
	intercambian: el golpeado pasa a ser el ciego. Quien acaba de dejar de serlo es inmune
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
	ctx.GiveWeapon(player, "Puno")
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
	ctx.Announce({ target }, "¡TE HAN PILLADO! Ahora eres el ciego", "IconArm")
	ctx.Announce({ attacker }, "¡Pillado! Ya no la llevas", "IconCheck")
end

-- Caídas: vuelve con el mismo papel
function Tag.OnKilled(ctx: GameModes.Context, _killer: Player?, victim: Player): boolean
	task.delay(2, function()
		ctx.Respawn(victim, function(_character)
			local isIt = ctx.Data.It == victim
			if isIt then
				ctx.GiveWeapon(victim, "Puno")
			end
			ctx.Teleport(victim, ctx.SpawnFor(if isIt then "Blind" else "Survivor", ctx.Random:NextInteger(1, 8)))
		end)
	end)
	return true
end

function Tag.CheckWinner(ctx: GameModes.Context): GameModes.Result?
	local it = ctx.Data.It
	if it and it.Parent ~= Players then
		local alive = ctx.Alive(nil)
		if #alive > 0 then
			makeIt(ctx, alive[ctx.Random:NextInteger(1, #alive)], nil)
		end
	end
	return nil
end

function Tag.OnTimeUp(ctx: GameModes.Context): GameModes.Result
	local it = ctx.Data.It
	local winners: { Player } = {}
	for _, player in ctx.Players do
		if player.Parent == Players and player ~= it then
			table.insert(winners, player)
		end
	end
	if it and it.Parent == Players then
		ctx.Eliminate(it)
	end
	return {
		Winners = winners,
		Title = if it then ("¡%s LA LLEVABA!"):format(string.upper(it.DisplayName)) else "¡FIN DEL PILLA-PILLA!",
		Subtitle = "Ganan todos los demás.",
		Color = Color3.fromRGB(90, 200, 255),
	}
end

return Tag
