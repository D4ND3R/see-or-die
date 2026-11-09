--[[
	RoundConfig
	Tipo: ModuleScript
	Ruta: ReplicatedStorage > Settings > RoundConfig

	Tiempos de cada fase de la ronda, mínimo de jugadores y opciones para probar en Studio.
	Lo lee el servidor al arrancar (Main → GameConfig). Los tiempos van en segundos.
]]

return {
	INTERMISSION_TIME = 60, -- descanso en el lobby antes de votar (sin votación)
	MAP_VOTE_TIME = 20, -- votación del mapa (plataformas del lobby)
	MODE_VOTE_TIME = 12, -- votación del modo (cartas en pantalla)
	ROUND_TIME = 180, -- duración de la partida (el reloj da una vuelta entera en este tiempo)
	CUTSCENE_TIME = 10, -- cinemática de los ganadores (después sale la tabla de resultados)
	WINNING_TIME = 15, -- tiempo total de fin de ronda (cinemática + tabla)
	MATCH_LOADING_TIMEOUT = 15, -- máximo esperando a que todos carguen el mapa
	MIN_PLAYERS = 2,

	-- Pantalla de muerte: la cámara sube encima del mapa 10 s con la opción de revivir
	DEATH_CAM_ENABLED = true, -- false: nunca sale (ni el botón de revivir)
	DEATH_CAM_SKIP_LAST_DEATHS = 2, -- si al morir quedan estos vivos o menos, no sale: vas
	-- directo a la pantalla del ganador (2 = ni el último ni el penúltimo en morir la ven)

	-- Solo en Studio: una ronda con un único jugador (con un muñeco de pruebas)
	STUDIO_SOLO_TEST = true,
	STUDIO_SOLO_ROLE = "survivor", -- "blind" o "survivor" (modos con ciego y supervivientes)
	-- Solo en Studio, con STUDIO_SOLO_TEST: al morir en solitario ves la pantalla de muerte
	-- (la ronda espera a que termine antes de pasar a la pantalla del ganador)
	STUDIO_SOLO_DEATH_CAM = true,
	-- Solo en Studio: fuerza un modo sin votar ("Classic", "Infection", "Juggernaut",
	-- "PureBlindness", "King", "Tag", "TeamBlindness"); nil = votación normal
	FORCE_MODE = nil,
}
