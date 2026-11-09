--!strict
--[[
	Infección
	Empieza un ciego (dos con 8 jugadores o más). Quien cae ante un ciego se convierte en
	ciego y vuelve al mapa con su arma. Los ciegos van en equipo (no se dañan ni chocan).
	  · Ganan los ciegos si no queda ningún superviviente.
	  · Ganan los supervivientes que sigan vivos al acabar el tiempo.
]]

local GameModes = require(script.Parent)

local BLIND_SPEED = 1.15
local RESPAWN_DELAY = 2.5

local Infection = {}

function Infection.Setup(ctx: GameModes.Context)
	local blinds = if #ctx.Players >= 8 then 2 else 1
	GameModes.SetupBlindVsSurvivors(ctx, blinds, BLIND_SPEED, false)
	ctx.Data.Infected = 0
end

-- Nadie queda eliminado: quien muere vuelve como ciego
function Infection.OnKilled(ctx: GameModes.Context, _killer: Player?, victim: Player): boolean
	local wasSurvivor = victim:GetAttribute("Role") == "survivor"
	if wasSurvivor then
		ctx.Data.Infected = (ctx.Data.Infected or 0) + 1
	end
	ctx.SetRole(victim, "blind", "Blind", BLIND_SPEED)
	task.delay(RESPAWN_DELAY, function()
		ctx.Respawn(victim, function(_character)
			ctx.GiveWeapon(victim, nil)
			ctx.Teleport(victim, ctx.SpawnFor("Blind", ctx.Random:NextInteger(1, 4)))
			if wasSurvivor then
				ctx.Announce({ victim }, "YOU'VE BEEN INFECTED! You're Blind now", "IconDevil")
			end
		end)
	end)
	return true
end

-- Caer al vacío no infecta ni mata: vuelve al mapa con su papel
function Infection.Rescue(ctx: GameModes.Context, player: Player): CFrame
	local isBlind = player:GetAttribute("Role") == "blind"
	return ctx.SpawnFor(if isBlind then "Blind" else "Survivor", ctx.Random:NextInteger(1, 4))
end

function Infection.CheckWinner(ctx: GameModes.Context): GameModes.Result?
	if #ctx.Alive("survivor") == 0 then
		local winners: { Player } = {}
		for _, player in ctx.Players do
			if player.Parent and player:GetAttribute("Role") == "blind" then
				table.insert(winners, player)
			end
		end
		return {
			Winners = winners,
			Title = "THE INFECTION WINS!",
			Subtitle = "Everyone has turned Blind.",
			Color = Color3.fromRGB(150, 230, 90),
		}
	end
	return nil
end

function Infection.OnTimeUp(ctx: GameModes.Context): GameModes.Result
	local survivors = ctx.Alive("survivor")
	if #survivors > 0 then
		return {
			Winners = survivors,
			Title = "THEY SURVIVED THE INFECTION!",
			Subtitle = "They held out until the end.",
			Color = Color3.fromRGB(110, 220, 140),
		}
	end
	return Infection.CheckWinner(ctx) :: GameModes.Result
end

return Infection
