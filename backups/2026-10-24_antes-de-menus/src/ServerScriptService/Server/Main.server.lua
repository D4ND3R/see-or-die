--!strict

local Modules = game:GetService("ServerScriptService").Server.Modules
local GameConfig = require(Modules.GameConfig)
local TeamService = require(Modules.TeamService)
local DataService = require(Modules.DataService)
local LoadoutService = require(Modules.LoadoutService)
local ShopService = require(Modules.ShopService)
local WeaponService = require(Modules.WeaponService)
local AbilityService = require(Modules.AbilityService)
local RoundSystem = require(Modules.RoundModule)

GameConfig:Start({
	INTERMISSION_TIME = 15, -- votación del mapa (plataformas)
	MODE_VOTE_TIME = 12, -- votación del modo (pantalla)
	ROUND_TIME = 180,
	CUTSCENE_TIME = 7, -- cinemática de los ganadores (después sale la tabla de resultados)
	WINNING_TIME = 15, -- tiempo total de fin de ronda (cinemática + tabla)
	MIN_PLAYERS = 2,
	STUDIO_SOLO_TEST = true,
	STUDIO_SOLO_ROLE = "blind", -- "blind" o "survivor" (modos con ciego y supervivientes)
	-- Solo en Studio: fuerza un modo sin votar ("Classic", "Infection", "Juggernaut",
	-- "PureBlindness", "King", "Tag", "TeamBlindness"); nil = votación normal
	FORCE_MODE = nil,
})

TeamService.Start()
DataService.Start()
LoadoutService.Start()
ShopService.Start()
WeaponService.Start()
AbilityService.Start()
RoundSystem:Start()
