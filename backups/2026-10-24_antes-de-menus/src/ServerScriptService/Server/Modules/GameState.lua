--!strict

local state = {}

export type GameState = "intermission" | "modevote" | "waiting" | "ingame" | "gameover"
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
