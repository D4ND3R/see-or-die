--!strict
--[[
	Ceguera total
	Todos sois ciegos y todos contra todos (equipo "Solo": os chocáis y os hacéis daño).
	Cada uno lleva su arma y sus habilidades de ciego. Nadie está obligado a silbar.
	  · Gana el último en pie.
	  · Si se acaba el tiempo, gana quien más eliminaciones lleve entre los vivos.
]]

local GameModes = require(script.Parent)

local PureBlindness = {}

function PureBlindness.Setup(ctx: GameModes.Context)
	for index, player in GameModes.Shuffle(ctx.Players, ctx.Random) do
		ctx.SetRole(player, "blind", "Solo", 1)
		ctx.GiveWeapon(player, nil)
		ctx.Teleport(player, ctx.SpawnFor("Spread", index))
	end
end

function PureBlindness.CheckWinner(ctx: GameModes.Context): GameModes.Result?
	local alive = ctx.Alive(nil)
	if #alive == 1 then
		return {
			Winners = alive,
			Title = ("¡%s ES EL ÚLTIMO EN PIE!"):format(string.upper(alive[1].DisplayName)),
			Color = Color3.fromRGB(180, 120, 255),
		}
	elseif #alive == 0 then
		return { Winners = {}, Title = "EMPATE", Subtitle = "No ha quedado nadie.", Draw = true }
	end
	return nil
end

function PureBlindness.OnTimeUp(ctx: GameModes.Context): GameModes.Result
	local alive = ctx.Alive(nil)
	local best = -1
	local winners: { Player } = {}
	for _, player in alive do
		local kills = ctx.Data.Kills and ctx.Data.Kills[player] or 0
		if kills > best then
			best = kills
			winners = { player }
		elseif kills == best then
			table.insert(winners, player)
		end
	end
	if #winners == 0 then
		return { Winners = {}, Title = "EMPATE", Draw = true }
	end
	return {
		Winners = winners,
		Title = if #winners == 1 then ("¡GANA %s!"):format(string.upper(winners[1].DisplayName)) else "¡EMPATE A ELIMINACIONES!",
		Subtitle = ("%d eliminaciones"):format(math.max(best, 0)),
		Color = Color3.fromRGB(180, 120, 255),
	}
end

-- Lleva la cuenta de eliminaciones para el desempate por tiempo
function PureBlindness.OnKilled(ctx: GameModes.Context, killer: Player?, _victim: Player): boolean
	if killer then
		ctx.Data.Kills = ctx.Data.Kills or {}
		ctx.Data.Kills[killer] = (ctx.Data.Kills[killer] or 0) + 1
	end
	return false
end

return PureBlindness
