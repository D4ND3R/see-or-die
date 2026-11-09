--[[
	LeaderboardsConfig
	Tipo: ModuleScript
	Ruta: ReplicatedStorage > Settings > LeaderboardsConfig

	Tablas globales (GlobalStatsService + panel LEADERBOARDS del MENÚ, mosaico STATS).
	Cada tabla lee una estadística guardada del jugador (DataService):
	  "Wins"               victorias
	  "Stats.Kills"        eliminaciones
	  "Stats.CoinsEarned"  monedas ganadas en total
	  "Stats.Rounds"       rondas jugadas
	Cambiar StoreVersion empieza las tablas de cero (las anteriores quedan guardadas).
]]

return {
	Enabled = true,
	StoreVersion = "v1",
	UploadInterval = 120, -- s entre subidas de las estadísticas de los jugadores
	RefreshInterval = 180, -- s entre descargas de las tablas
	Size = 50, -- jugadores por tabla

	Boards = {
		{ Id = "Wins", Title = "WINS", Stat = "Wins", Icon = "IconTrophy", Color = Color3.fromRGB(255, 214, 64) },
		{ Id = "Kills", Title = "ELIMINATIONS", Stat = "Stats.Kills", Icon = "IconSkull", Color = Color3.fromRGB(255, 110, 110) },
		{ Id = "Coins", Title = "COINS", Stat = "Stats.CoinsEarned", Icon = "IconCoin", Color = Color3.fromRGB(255, 196, 56) },
		{ Id = "Rounds", Title = "ROUNDS", Stat = "Stats.Rounds", Icon = "IconClock", Color = Color3.fromRGB(130, 200, 255) },
	},
}
