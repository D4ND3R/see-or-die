--!strict
--[[
	GameModes
	Tipo: ModuleScript (servidor) con un ModuleScript hijo por modo
	Ruta: ServerScriptService > Server > Modules > GameModes > <Id>

	Reglas de cada modo de juego. Lo que se ve (nombre, descripción, icono, mínimo de
	jugadores) está en ReplicatedStorage > Settings > ModesConfig.

	Cada modo devuelve una tabla con:
	  Setup(ctx)                         reparte roles, equipos y armas y teletransporta
	  Rule(ctx, attacker, target)        opcional: "damage" | "push" | "none"
	  OnHit(ctx, attacker, target, info, result)  opcional (robar la corona, pillar...)
	  OnKilled(ctx, killer, victim)      opcional: true = el modo se encarga (no se elimina)
	  CheckWinner(ctx)                   Result o nil (se comprueba varias veces por segundo)
	  OnTimeUp(ctx)                      Result al acabarse el tiempo
	  Rescue(ctx, player)                opcional: se cayó al vacío → CFrame donde volver
	                                     (en vez de morir)
	  Cleanup(ctx)                       opcional

	Result = { Winners = { Player }, Title, Subtitle?, Color?, Draw? }

	El contexto (ctx) lo crea RoundModule con las utilidades de la ronda: SetRole,
	GiveWeapon, Teleport, SpawnFor, Respawn, Eliminate, Alive, IsAlive...
]]

export type Result = {
	Winners: { Player },
	Title: string,
	Subtitle: string?,
	Color: Color3?,
	Draw: boolean?,
}

export type Context = {
	ModeId: string,
	Map: Model,
	Players: { Player },
	Solo: boolean,
	SoloRole: string,
	Random: Random,
	Data: { [string]: any }, -- estado propio del modo

	SetRole: (player: Player, role: string, team: string, speed: number?) -> (),
	GiveWeapon: (player: Player, weaponName: string?) -> (),
	StripWeapons: (player: Player) -> (),
	SpawnFor: (kind: string, index: number) -> CFrame,
	Teleport: (player: Player, destination: CFrame) -> (),
	Respawn: (player: Player, onCharacter: (character: Model) -> ()) -> (),
	Eliminate: (player: Player) -> (),
	IsAlive: (player: Player) -> boolean,
	Alive: (role: string?) -> { Player },
	AliveInTeam: (team: string) -> { Player },
	Announce: (players: { Player }?, text: string, icon: string?) -> (),
}

export type Mode = {
	Setup: (ctx: Context) -> (),
	Rule: ((ctx: Context, attacker: Player?, target: Player) -> string)?,
	OnHit: ((ctx: Context, attacker: Player?, target: Player?, info: any, result: string) -> ())?,
	OnKilled: ((ctx: Context, killer: Player?, victim: Player) -> boolean)?,
	CheckWinner: (ctx: Context) -> Result?,
	OnTimeUp: (ctx: Context) -> Result,
	Cleanup: ((ctx: Context) -> ())?,
}

local GameModes = {}

local cache: { [string]: Mode } = {}

function GameModes.Get(id: string): Mode?
	local cached = cache[id]
	if cached then
		return cached
	end
	local module = script:FindFirstChild(id)
	if not module or not module:IsA("ModuleScript") then
		return nil
	end
	local mode = require(module) :: Mode
	cache[id] = mode
	return mode
end

--------------------------------------------------------------------------------
-- Utilidades para los modos
--------------------------------------------------------------------------------
function GameModes.Shuffle(list: { Player }, random: Random): { Player }
	local copy = table.clone(list)
	for index = #copy, 2, -1 do
		local swap = random:NextInteger(1, index)
		copy[index], copy[swap] = copy[swap], copy[index]
	end
	return copy
end

-- Reparto clásico: blindCount ciegos con arma y el resto supervivientes.
-- survivorWeapons: si los supervivientes reciben su arma equipada.
function GameModes.SetupBlindVsSurvivors(ctx: Context, blindCount: number, blindSpeed: number, survivorWeapons: boolean)
	local order = GameModes.Shuffle(ctx.Players, ctx.Random)
	local blinds: { Player } = {}
	if ctx.Solo then
		if ctx.SoloRole == "blind" then
			table.insert(blinds, order[1])
		end
	else
		for index = 1, math.min(blindCount, #order - 1) do
			table.insert(blinds, order[index])
		end
	end
	local survivorIndex, blindIndex = 0, 0
	for _, player in order do
		if table.find(blinds, player) then
			blindIndex += 1
			ctx.SetRole(player, "blind", "Blind", blindSpeed)
			ctx.GiveWeapon(player, nil)
			ctx.Teleport(player, ctx.SpawnFor("Blind", blindIndex))
		else
			survivorIndex += 1
			ctx.SetRole(player, "survivor", "Survivor", 1)
			if survivorWeapons then
				ctx.GiveWeapon(player, nil)
			end
			ctx.Teleport(player, ctx.SpawnFor("Survivor", survivorIndex))
		end
	end
end

return GameModes
