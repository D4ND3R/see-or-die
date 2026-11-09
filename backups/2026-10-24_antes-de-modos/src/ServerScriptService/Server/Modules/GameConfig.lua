--!strict

export type Settings = {
	GAME_MODE: string?,
	LOADING_SCREEN_TIME: number?,
	INTERMISSION_TIME: number?,
	LOADING_TIME: number?,
	ROUND_TIME: number?,
	WINNING_TIME: number?,
	TELEPORTING_TIME: number?,
	MIN_PLAYERS: number?,
	-- Solo en Studio: permite probar una ronda con un único jugador (no termina al no
	-- haber rival) con el rol indicado y un muñeco de pruebas para las armas.
	STUDIO_SOLO_TEST: boolean?,
	STUDIO_SOLO_ROLE: string?,
	-- Arma que recibe cada rol al empezar la ronda (nombre de ServerStorage.Weapons)
	WEAPON_BY_ROLE: { [string]: string }?,
}

local values: { [string]: any } = {}
local config = {}

function config:OverrideConfig(settings: Settings)
	for key, value in pairs(settings) do
		values[key] = value
	end
end

function config:Start(settings: Settings)
	table.clear(values)
	self:OverrideConfig(settings)
end

function config:GetConfig(key: string): any
	return values[key]
end

return config
