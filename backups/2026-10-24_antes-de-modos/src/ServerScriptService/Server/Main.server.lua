--!strict

local Modules = game:GetService("ServerScriptService").Server.Modules
local GameConfig = require(Modules.GameConfig)
local RoundSystem = require(Modules.RoundModule)
local AbilityService = require(Modules.AbilityService)
local LoadoutService = require(Modules.LoadoutService)

GameConfig:Start({
	INTERMISSION_TIME = 15,
	ROUND_TIME = 180,
	WINNING_TIME = 5,
	MIN_PLAYERS = 2,
	STUDIO_SOLO_TEST = true,
	STUDIO_SOLO_ROLE = "blind", -- "blind" o "survivor"
	WEAPON_BY_ROLE = {
		blind = "Espada",
		survivor = "Baston",
	},
})

LoadoutService.Start()
AbilityService.Start()
RoundSystem:Start()
