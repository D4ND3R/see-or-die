--!strict
--[[
	BadgeAwardService
	Tipo: ModuleScript (servidor)
	Ruta: ServerScriptService > Server > Modules > BadgeAwardService

	Da los logros de BadgesConfig (los que tienen Id = 0 aún no existen y se saltan).

	  · Al entrar: FirstTimePlaying. MetTheOwner a quien coincide con el dueño.
	  · Perfil (DataService.Changed): rondas, victorias, kills, monedas, skins, racha
	    diaria, tutorial terminado y pase VIP.
	  · Eliminaciones (DamageService.Killed): FirstKill, Kamikaze (Self-Destruct), Bonk (puños).
	  · Fin de ronda (OnRoundEnd, desde RoundModule): FirstWin, Survivor, BlindChampion,
	    Untouchable, Massacre, Speedrun, SilentNinja, CoinRush y Pacifist. Lo que pasa
	    durante la ronda (golpes recibidos, ataques, monedas, ruido máximo) se cuenta aquí
	    y se reinicia al acabar cada ronda.
	  · Raros: Loudmouth (medidor al máximo), DiscoDanger (emote junto al ciego),
	    RubberDuck (tocar el patito: partes con la etiqueta "SecretDuck") y TouchGrass
	    (quieto 3 minutos en el lobby).

	Cada logro se pide una sola vez por jugador y servidor; si falla la red se reintenta.
]]

local BadgeService = game:GetService("BadgeService")
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local BadgesConfig = require(ReplicatedStorage:WaitForChild("Settings"):WaitForChild("BadgesConfig")) :: any
local DamageService = require(script.Parent:WaitForChild("DamageService")) :: any

local goals = BadgesConfig.Goals

type RoundTrack = { Hurt: boolean, Attacked: boolean, Coins: number }

local BadgeAwardService = {}

local given: { [Player]: { [string]: boolean } } = {}
local round: { [Player]: RoundTrack } = {}
local started = false

function BadgeAwardService.Award(player: Player, key: string)
	local badge = BadgesConfig.Badges[key]
	local badgeId = badge and badge.Id
	if type(badgeId) ~= "number" or badgeId <= 0 or not player.Parent then
		return
	end
	local done = given[player]
	if not done then
		done = {}
		given[player] = done
	end
	if done[key] then
		return
	end
	done[key] = true
	task.spawn(function()
		local okHas, has = pcall(BadgeService.UserHasBadgeAsync, BadgeService, player.UserId, badgeId)
		if okHas and has then
			return
		end
		local ok, err = pcall(BadgeService.AwardBadge, BadgeService, player.UserId, badgeId)
		if not ok then
			done[key] = nil -- se reintentará
			warn(("[BadgeAwardService] No se pudo dar %s a %s: %s"):format(key, player.Name, tostring(err)))
		end
	end)
end

local function track(player: Player): RoundTrack
	local entry = round[player]
	if not entry then
		entry = { Hurt = false, Attacked = false, Coins = 0 }
		round[player] = entry
	end
	return entry
end

local function isBlind(player: Player): boolean
	return player:GetAttribute("Blind") == true or player:GetAttribute("Role") == "blind"
end

local function rootOf(player: Player): BasePart?
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root else nil
end

--------------------------------------------------------------------------------
-- Perfil
--------------------------------------------------------------------------------
local function count(map: any): number
	local total = 0
	if type(map) == "table" then
		for _, value in map do
			if value then
				total += 1
			end
		end
	end
	return total
end

local function checkProfile(player: Player, profile: any)
	if type(profile) ~= "table" then
		return
	end
	local stats = profile.Stats or {}
	local rounds = stats.Rounds or 0
	local kills = stats.Kills or 0
	local wins = profile.Wins or 0
	if rounds >= goals.Rookie then
		BadgeAwardService.Award(player, "Rookie")
	end
	if rounds >= goals.Veteran then
		BadgeAwardService.Award(player, "Veteran")
	end
	if wins >= 1 then
		BadgeAwardService.Award(player, "FirstWin")
	end
	if wins >= goals.TenWins then
		BadgeAwardService.Award(player, "TenWins")
	end
	if wins >= goals.Champion then
		BadgeAwardService.Award(player, "Champion")
	end
	if kills >= 1 then
		BadgeAwardService.Award(player, "FirstKill")
	end
	if kills >= goals.Hunter then
		BadgeAwardService.Award(player, "Hunter")
	end
	if kills >= goals.Predator then
		BadgeAwardService.Award(player, "Predator")
	end
	if (profile.Coins or 0) >= goals.PiggyBank then
		BadgeAwardService.Award(player, "PiggyBank")
	end
	if count(profile.Owned and profile.Owned.Skins) >= goals.Fashionista then
		BadgeAwardService.Award(player, "Fashionista")
	end
	local rewards = profile.Rewards or {}
	if rewards.Daily and (rewards.Daily.Streak or 0) >= goals.WeekStreak then
		BadgeAwardService.Award(player, "WeekStreak")
	end
	if rewards.Tutorial == "done" then
		BadgeAwardService.Award(player, "Graduate")
	end
	if player:GetAttribute("VIP") == true then
		BadgeAwardService.Award(player, "VeryImportant")
	end
end

--------------------------------------------------------------------------------
-- Fin de ronda (RoundModule, después de RoundStats.Finish)
--------------------------------------------------------------------------------
function BadgeAwardService.OnRoundEnd(winners: { Player }, summaries: { [Player]: any }?, peakNoise: ((Player) -> number)?)
	for _, player in winners do
		BadgeAwardService.Award(player, "FirstWin")
	end
	for player, summary in summaries or {} do
		local won = summary.Result == "win"
		local entry = track(player)
		local role = tostring(summary.Role)
		if won then
			if role == "Survivor" then
				BadgeAwardService.Award(player, "Survivor")
				if peakNoise and peakNoise(player) <= goals.SilentNinja then
					BadgeAwardService.Award(player, "SilentNinja")
				end
			elseif role == "Blind" then
				BadgeAwardService.Award(player, "BlindChampion")
			end
			if not entry.Hurt then
				BadgeAwardService.Award(player, "Untouchable")
			end
			if not entry.Attacked then
				BadgeAwardService.Award(player, "Pacifist")
			end
			if (summary.TimeAlive or math.huge) < goals.Speedrun then
				BadgeAwardService.Award(player, "Speedrun")
			end
		end
		if (summary.Kills or 0) >= goals.Massacre then
			BadgeAwardService.Award(player, "Massacre")
		end
		if entry.Coins >= goals.CoinRush then
			BadgeAwardService.Award(player, "CoinRush")
		end
	end
	table.clear(round)
end

-- Llamado por NoiseMeterService en cada acción con ruido (antes de filtrar por rol)
function BadgeAwardService.OnNoiseAction(player: Player, action: string)
	if action == "Attack" then
		track(player).Attacked = true
	end
end

--------------------------------------------------------------------------------
-- Entrar, dueño, emotes, lobby
--------------------------------------------------------------------------------
local function ownerPresent(): boolean
	return Players:GetPlayerByUserId(BadgesConfig.OwnerUserId) ~= nil
end

local function watchCharacter(player: Player, character: Model)
	-- Emote junto al ciego en plena ronda
	character:GetAttributeChangedSignal("EmoteClip"):Connect(function()
		local clip = character:GetAttribute("EmoteClip")
		if type(clip) ~= "string" or clip == "" or isBlind(player) or player:GetAttribute("Status") ~= "game" then
			return
		end
		local root = rootOf(player)
		if not root then
			return
		end
		for _, other in Players:GetPlayers() do
			local otherRoot = rootOf(other)
			if other ~= player and isBlind(other) and otherRoot and (otherRoot.Position - root.Position).Magnitude <= goals.DiscoDanger then
				BadgeAwardService.Award(player, "DiscoDanger")
				return
			end
		end
	end)
end

local function onPlayerAdded(player: Player)
	BadgeAwardService.Award(player, "FirstTimePlaying")
	if player.UserId == BadgesConfig.OwnerUserId then
		for _, other in Players:GetPlayers() do
			if other ~= player then
				BadgeAwardService.Award(other, "MetTheOwner")
			end
		end
	elseif ownerPresent() then
		BadgeAwardService.Award(player, "MetTheOwner")
	end
	-- Medidor de ruido al máximo
	player:GetAttributeChangedSignal("NoiseLevel"):Connect(function()
		local level = player:GetAttribute("NoiseLevel")
		if type(level) == "number" and level >= 100 then
			BadgeAwardService.Award(player, "Loudmouth")
		end
	end)
	player:GetAttributeChangedSignal("VIP"):Connect(function()
		if player:GetAttribute("VIP") == true then
			BadgeAwardService.Award(player, "VeryImportant")
		end
	end)
	player.CharacterAdded:Connect(function(character)
		watchCharacter(player, character)
	end)
	if player.Character then
		watchCharacter(player, player.Character)
	end
end

-- Patito secreto: cualquier parte con la etiqueta "SecretDuck"
local function watchDuck(part: Instance)
	if not part:IsA("BasePart") then
		return
	end
	part.Touched:Connect(function(hit: BasePart)
		local model = hit:FindFirstAncestorOfClass("Model")
		local player = model and Players:GetPlayerFromCharacter(model)
		if player then
			BadgeAwardService.Award(player, "RubberDuck")
		end
	end)
end

-- Touch Grass: quieto en el lobby (comprobación cada pocos segundos)
local STILL_CHECK = 5
local stillSince: { [Player]: { Position: Vector3, Time: number } } = {}
local function checkStill()
	local now = os.clock()
	for _, player in Players:GetPlayers() do
		local root = rootOf(player)
		if not root or player:GetAttribute("Status") == "game" or player:GetAttribute("InTutorial") == true then
			stillSince[player] = nil
			continue
		end
		local entry = stillSince[player]
		if not entry or (entry.Position - root.Position).Magnitude > 0.5 then
			stillSince[player] = { Position = root.Position, Time = now }
		elseif now - entry.Time >= goals.TouchGrass then
			BadgeAwardService.Award(player, "TouchGrass")
		end
	end
end

function BadgeAwardService.Start()
	if started then
		return
	end
	started = true
	Players.PlayerAdded:Connect(onPlayerAdded)
	for _, player in Players:GetPlayers() do
		task.spawn(onPlayerAdded, player)
	end
	Players.PlayerRemoving:Connect(function(player)
		given[player] = nil
		round[player] = nil
		stillSince[player] = nil
	end)

	DamageService.Killed.Event:Connect(function(killer: Player?, victim: Player, source: string?)
		if not killer or killer == victim then
			return
		end
		BadgeAwardService.Award(killer, "FirstKill")
		if source == BadgesConfig.SelfDestructSource then
			BadgeAwardService.Award(killer, "Kamikaze")
		elseif source == BadgesConfig.FistsSource then
			BadgeAwardService.Award(killer, "Bonk")
		end
	end)
	DamageService.Hit.Event:Connect(function(_attacker: Player?, target: Player?)
		if target then
			track(target).Hurt = true
		end
	end)

	local CoinService = require(script.Parent:WaitForChild("CoinService")) :: any
	CoinService.Collected.Event:Connect(function(player: Player)
		local entry = track(player)
		entry.Coins += 1
	end)

	local DataService = require(script.Parent:WaitForChild("DataService")) :: any
	DataService.Changed.Event:Connect(checkProfile)

	CollectionService:GetInstanceAddedSignal("SecretDuck"):Connect(watchDuck)
	for _, part in CollectionService:GetTagged("SecretDuck") do
		watchDuck(part)
	end

	task.spawn(function()
		while true do
			task.wait(STILL_CHECK)
			checkStill()
		end
	end)
end

return BadgeAwardService
