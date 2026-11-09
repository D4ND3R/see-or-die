--!strict
--[[
	ModesConfig
	Tipo: ModuleScript
	Ruta: ReplicatedStorage > Shared > Modules > ModesConfig

	Lo que se ve de cada modo de juego (votación, HUD, resultados) y de cada equipo
	(etiquetas sobre la cabeza, lista de jugadores). Las reglas están en el servidor:
	ServerScriptService > Server > Modules > GameModes > <Id>.

	Equipos: atributo "Team" de cada jugador (lo pone el servidor, TeamService).
	  Collide = false: los del mismo equipo se atraviesan (no se empujan entre ellos).
	  Los modos donde los del mismo bando sí se pueden atacar usan equipos con Collide = true.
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
		Name = "Clásico",
		Short = "CLÁSICO",
		Description = "Un ciego intenta eliminar a todos. Los supervivientes no tienen armas: solo pueden esconderse.",
		Icon = "IconBlindfold",
		Color = Color3.fromRGB(255, 110, 110),
		MinPlayers = 2,
		Order = 1,
	},
	Infection = {
		Id = "Infection",
		Name = "Infección",
		Short = "INFECCIÓN",
		Description = "Quien cae ante el ciego se convierte en ciego. Los ciegos van en equipo. ¡Que no quede nadie!",
		Icon = "IconDevil",
		Color = Color3.fromRGB(150, 230, 90),
		MinPlayers = 3,
		Order = 2,
	},
	Juggernaut = {
		Id = "Juggernaut",
		Name = "Juggernaut",
		Short = "JUGGERNAUT",
		Description = "El ciego es un juggernaut con mucha vida y habilidades brutales. Los supervivientes tienen armas: ¡derrotadlo!",
		Icon = "IconHammer",
		Color = Color3.fromRGB(255, 160, 60),
		MinPlayers = 3,
		Order = 3,
	},
	PureBlindness = {
		Id = "PureBlindness",
		Name = "Ceguera total",
		Short = "CEGUERA TOTAL",
		Description = "Todos sois ciegos y todos contra todos. Gana el último en pie.",
		Icon = "IconVision",
		Color = Color3.fromRGB(180, 120, 255),
		MinPlayers = 3,
		Order = 4,
	},
	King = {
		Id = "King",
		Name = "Rey",
		Short = "REY",
		Description = "Hay un rey ciego. Nadie hace daño: golpea al rey para robarle la corona. Gana quien sea rey al final.",
		Icon = "IconCrown",
		Color = Color3.fromRGB(255, 205, 60),
		MinPlayers = 3,
		Order = 5,
	},
	Tag = {
		Id = "Tag",
		Name = "Pilla-pilla",
		Short = "PILLA-PILLA",
		Description = "El ciego la lleva: si te golpea, el ciego pasas a ser tú. Quien sea ciego al acabar el tiempo pierde.",
		Icon = "IconArm",
		Color = Color3.fromRGB(90, 200, 255),
		MinPlayers = 3,
		Order = 6,
	},
	TeamBlindness = {
		Id = "TeamBlindness",
		Name = "Guerra de ciegos",
		Short = "GUERRA DE CIEGOS",
		Description = "Dos equipos de ciegos con armas. Ves el contorno de tus compañeros. Gana el equipo que quede en pie.",
		Icon = "IconSword",
		Color = Color3.fromRGB(255, 120, 200),
		MinPlayers = 4,
		Order = 7,
	},
} :: { [string]: ModeInfo }

ModesConfig.Teams = {
	Lobby = { Name = "Lobby", Color = Color3.fromRGB(120, 180, 255), Icon = "IconHouse", Collide = false, Order = 20 },
	Blind = { Name = "Ciegos", Color = Color3.fromRGB(255, 95, 95), Icon = "IconBlindfold", Collide = false, Order = 1 },
	Survivor = { Name = "Supervivientes", Color = Color3.fromRGB(110, 220, 140), Icon = "IconSurvivorShoe", Collide = false, Order = 2 },
	Red = { Name = "Equipo rojo", Color = Color3.fromRGB(255, 90, 90), Icon = "IconSword", Collide = false, Order = 3 },
	Blue = { Name = "Equipo azul", Color = Color3.fromRGB(90, 150, 255), Icon = "IconSword", Collide = false, Order = 4 },
	King = { Name = "Rey", Color = Color3.fromRGB(255, 205, 60), Icon = "IconCrown", Collide = true, Order = 1 },
	Challenger = { Name = "Aspirantes", Color = Color3.fromRGB(230, 230, 240), Icon = "IconArm", Collide = true, Order = 2 },
	Solo = { Name = "Todos contra todos", Color = Color3.fromRGB(200, 200, 215), Icon = "IconSkull", Collide = true, Order = 2 },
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
