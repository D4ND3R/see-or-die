--!strict
--[[
	ModesConfig
	Tipo: ModuleScript
	Ruta: ReplicatedStorage > Settings > ModesConfig

	Lo que se ve de cada modo de juego (votación, HUD, resultados) y de cada equipo
	(etiquetas sobre la cabeza, lista de jugadores). Las reglas están en el servidor:
	ServerScriptService > Server > Modules > GameModes > <Id>.

	Equipos: atributo "Team" de cada jugador (lo pone el servidor, TeamService).
	  Collide = false: los del mismo equipo se atraviesan (no se empujan entre ellos).
	  Los modos donde los del mismo bando sí se pueden atacar usan equipos con Collide = true.

	Catch: modos de ATRAPAR (no de matar). No hay armas: se atrapa con un clic al vacío
	(CatchClient / CatchService, ajustes en GameplayConfig.Catch). By = rol que atrapa
	("blind" o "survivor"); los que huyen no pueden.
]]

export type ModeInfo = {
	Id: string,
	Name: string,
	Short: string,
	Description: string,
	Icon: string,
	Color: Color3,
	MinPlayers: number,
	Order: number,
	Catch: { By: string }?,
}

export type TeamInfo = {
	Name: string,
	Color: Color3,
	Icon: string,
	Collide: boolean,
	Order: number,
}

local ModesConfig = {}

ModesConfig.VoteOptions = 3 -- modos que salen en la votación
ModesConfig.VoteTime = 12 -- segundos para votar

ModesConfig.Modes = {
	Classic = {
		Id = "Classic",
		Name = "Classic",
		Short = "CLASSIC",
		Description = "One Blind player tries to eliminate everyone. Survivors have no weapons: all they can do is hide.",
		Icon = "IconQuestion",
		Color = Color3.fromRGB(255, 110, 110),
		MinPlayers = 2,
		Order = 1,
	},
	Infection = {
		Id = "Infection",
		Name = "Infection",
		Short = "INFECTION",
		Description = "Anyone the Blind takes down becomes Blind too. The Blind work as a team. Leave no one standing!",
		Icon = "IconQuestion",
		Color = Color3.fromRGB(150, 230, 90),
		MinPlayers = 2,
		Order = 2,
	},
	Juggernaut = {
		Id = "Juggernaut",
		Name = "Juggernaut",
		Short = "JUGGERNAUT",
		Description = "The Blind is a juggernaut with tons of health and brutal abilities. Survivors get weapons: take it down!",
		Icon = "IconQuestion",
		Color = Color3.fromRGB(255, 160, 60),
		MinPlayers = 2,
		Order = 3,
	},
	PureBlindness = {
		Id = "PureBlindness",
		Name = "Total Blindness",
		Short = "TOTAL BLINDNESS",
		Description = "Everyone is Blind, free for all. Last one standing wins.",
		Icon = "IconQuestion",
		Color = Color3.fromRGB(180, 120, 255),
		MinPlayers = 2,
		Order = 4,
	},
	King = {
		Id = "King",
		Name = "King",
		Short = "KING",
		Description = "There's a Blind king. No weapons: click to catch the king and steal the crown. Whoever is king at the end wins.",
		Icon = "IconQuestion",
		Color = Color3.fromRGB(255, 205, 60),
		MinPlayers = 2,
		Order = 5,
		Catch = { By = "survivor" }, -- los aspirantes atrapan; el rey huye
	},
	Tag = {
		Id = "Tag",
		Name = "Tag",
		Short = "TAG",
		Description = "The Blind is it: if they catch you, you become the Blind. Whoever is Blind when time runs out loses.",
		Icon = "IconQuestion",
		Color = Color3.fromRGB(90, 200, 255),
		MinPlayers = 2,
		Order = 6,
		Catch = { By = "blind" }, -- el que la lleva atrapa; los demás huyen
	},
	TeamBlindness = {
		Id = "TeamBlindness",
		Name = "Blind War",
		Short = "BLIND WAR",
		Description = "Two teams of armed Blind players. You see your teammates' outlines. The last team standing wins.",
		Icon = "IconQuestion",
		Color = Color3.fromRGB(255, 120, 200),
		MinPlayers = 2,
		Order = 7,
	},
} :: { [string]: ModeInfo }

ModesConfig.Teams = {
	Lobby = { Name = "Lobby", Color = Color3.fromRGB(120, 180, 255), Icon = "IconQuestion", Collide = false, Order = 20 },
	Blind = { Name = "Blind", Color = Color3.fromRGB(255, 95, 95), Icon = "IconQuestion", Collide = false, Order = 1 },
	Survivor = { Name = "Survivors", Color = Color3.fromRGB(110, 220, 140), Icon = "IconSurvivorShoe", Collide = false, Order = 2 },
	Red = { Name = "Red team", Color = Color3.fromRGB(255, 90, 90), Icon = "IconQuestion", Collide = false, Order = 3 },
	Blue = { Name = "Blue team", Color = Color3.fromRGB(90, 150, 255), Icon = "IconQuestion", Collide = false, Order = 4 },
	King = { Name = "King", Color = Color3.fromRGB(255, 205, 60), Icon = "IconQuestion", Collide = true, Order = 1 },
	Challenger = { Name = "Challengers", Color = Color3.fromRGB(230, 230, 240), Icon = "IconQuestion", Collide = true, Order = 2 },
	Solo = { Name = "Free for all", Color = Color3.fromRGB(200, 200, 215), Icon = "IconSkull", Collide = true, Order = 2 },
} :: { [string]: TeamInfo }

function ModesConfig.Get(id: string?): ModeInfo?
	return if id then ModesConfig.Modes[id] else nil
end

function ModesConfig.GetTeam(id: string?): TeamInfo?
	return if id then ModesConfig.Teams[id] else nil
end

-- true si dos jugadores van en el mismo bando (Solo nunca comparte bando)
function ModesConfig.SameSide(a: Player, b: Player): boolean
	local teamA, teamB = a:GetAttribute("Team"), b:GetAttribute("Team")
	return type(teamA) == "string" and teamA == teamB and teamA ~= "Solo"
end

return ModesConfig
