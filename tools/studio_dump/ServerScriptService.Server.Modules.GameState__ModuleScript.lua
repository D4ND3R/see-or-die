--!strict

local state = {}

-- loading: los jugadores ya están en el mapa, congelados, mientras sus clientes lo cargan
export type GameState = "intermission" | "mapvote" | "modevote" | "waiting" | "loading" | "ingame" | "gameover"
export type Role = "blind" | "survivor" | "na"
export type PlayerStatus = "game" | "lobby" | "spectator" | "noplay"

export type PlayerState = {
	player: Player?,
	playing: boolean,
	role: Role?,
	weapon: string?,
	alive: boolean,
	root: BasePart?,
	humanoid: Humanoid?,
	status: PlayerStatus?,
}

return state
