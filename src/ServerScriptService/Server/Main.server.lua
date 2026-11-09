--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Modules = game:GetService("ServerScriptService").Server.Modules
local GameConfig = require(Modules.GameConfig)
local AntiCheatService = require(Modules.AntiCheatService)
local TeamService = require(Modules.TeamService)
local DataService = require(Modules.DataService)
local LoadoutService = require(Modules.LoadoutService)
local ShopService = require(Modules.ShopService)
local RewardService = require(Modules.RewardService)
local LiveOpsService = require(Modules.LiveOpsService)
local TutorialService = require(Modules.TutorialService)
local WeaponService = require(Modules.WeaponService)
local EmoteService = require(Modules.EmoteService)
local AbilityService = require(Modules.AbilityService)
local NoiseMeterService = require(Modules.NoiseMeterService)
local BadgeAwardService = require(Modules.BadgeAwardService)
local CatchService = require(Modules.CatchService)
local RagdollService = require(Modules.RagdollService)
local GlobalStatsService = require(Modules.GlobalStatsService)
local RoundSystem = require(Modules.RoundModule)
local PlayerManager = require(Modules.PlayerManager)
local AdminService = require(Modules.AdminService)
local GlobalAbuseService = require(Modules.GlobalAbuseService)
local GlobalEventsService = require(Modules.GlobalEventsService)

-- Tiempos de la ronda, mínimo de jugadores y opciones de prueba: Settings > RoundConfig
GameConfig:Start(require(ReplicatedStorage:WaitForChild("Settings"):WaitForChild("RoundConfig")) :: any)

AntiCheatService.Start() -- el primero: vigila los RemoteEvents desde el principio
TeamService.Start()
RagdollService.Start() -- después de TeamService: los cuerpos no chocan con los grupos de equipo
DataService.Start()
LoadoutService.Start()
ShopService.Start()
LiveOpsService.Start() -- anuncios globales y códigos en directo (todos los servidores)
RewardService.Start() -- después de ShopService: registra sus productos de Robux
TutorialService.Start()
WeaponService.Start()
EmoteService.Start() -- los emotes de cada jugador, para los demás
AbilityService.Start()
NoiseMeterService.Start() -- sound-o-meter de los supervivientes
BadgeAwardService.Start() -- logros (BadgesConfig)
CatchService.Start() -- atrapar con un clic en Tag y King
GlobalStatsService.Start()
RoundSystem:Start() -- arranca también CorrectionService
-- Consola de admin (Cmdr, permisos en Settings > AdminConfig): al final, usa los demás servicios
AdminService.Start({
	AntiCheatService = AntiCheatService,
	DataService = DataService,
	RoundSystem = RoundSystem,
	WeaponService = WeaponService,
	PlayerManager = PlayerManager,
})
GlobalAbuseService.Start() -- GLOBAL ADMIN ABUSE (todos los servidores; se une si ya hay uno en marcha)
GlobalEventsService.Start() -- multiplicador global de monedas y regalos para todos los servidores
