--!strict

export type Settings = {
	GAME_MODE: string?,
	LOADING_SCREEN_TIME: number?,
	INTERMISSION_TIME: number?,
	MAP_VOTE_TIME: number?,
	LOADING_TIME: number?,
	ROUND_TIME: number?,
	WINNING_TIME: number?,
	TELEPORTING_TIME: number?,
	MIN_PLAYERS: number?,
	-- Solo en Studio: permite probar una ronda con un único jugador (no termina al no
	-- haber rival) con el rol indicado y un muñeco de pruebas para las armas.
	STUDIO_SOLO_TEST: boolean?,
	STUDIO_SOLO_ROLE: string?,
	MODE_VOTE_TIME: number?,
	CUTSCENE_TIME: number?,
	-- Máximo de segundos esperando a que todos carguen el mapa antes de empezar
	MATCH_LOADING_TIMEOUT: number?,
	-- Solo en Studio: modo forzado (sin votación)
	FORCE_MODE: string?,
	-- Pantalla de muerte (cámara sobre el mapa): activada, cuántas de las últimas muertes
	-- no la ven, y (solo en Studio) verla al morir en una ronda en solitario
	DEATH_CAM_ENABLED: boolean?,
	DEATH_CAM_SKIP_LAST_DEATHS: number?,
	STUDIO_SOLO_DEATH_CAM: boolean?,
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
