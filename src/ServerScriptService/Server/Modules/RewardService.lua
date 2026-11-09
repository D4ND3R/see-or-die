--!strict
--[[
	RewardService
	Tipo: ModuleScript (servidor)
	Ruta: ServerScriptService > Server > Modules > RewardService

	Premios fuera de la ronda (RewardsConfig): recompensas diarias, grupo, códigos,
	invitaciones a amigos y el premio del tutorial. Los datos van en el perfil del jugador
	(DataService, campo Rewards).

	RewardsRemote (RemoteFunction) -> (ok, resultado | motivo)
	  ("ClaimDaily")       reclama el premio del día (si faltaste un día, empiezas en el 1)
	  ("RestoreDaily")     salvar la racha perdida con Robux (producto DailyRestore)
	  ("SkipDaily")        adelantar el día siguiente con Robux (producto DailySkip)
	  ("ClaimGroup")       premio de una vez por estar en el grupo (RewardsConfig.Group)
	  ("Redeem", código)   canjea un código (RewardsConfig.Codes + los creados en directo
	                       con el comando addcode, LiveOpsService)

	Recompensas diarias: Rewards.Daily = { Streak, LastDay }. Streak es el último día del
	ciclo que reclamaste (0..30) y LastDay el día UTC en que lo hiciste. Si faltaste algún
	día, la racha está rota: desde que vuelves tienes RewardsConfig.Daily.RestoreWindow
	segundos (24 h) para salvarla con Robux (RestoreUntil, hora unix). Pasado ese plazo se
	pierde y vuelves a empezar en el día 1.

	Invitaciones: cuando entra alguien que vino por tu invitación (GetJoinData
	ReferredByPlayerId) o siguiéndote (FollowUserId) y es tu amigo, se apunta en el
	DataStore "InviteCredits_v1" (una vez por amigo, aunque estés en otro servidor o
	desconectado). Los premios se cobran al entrar y cada pocos minutos.

	API: RewardService.Grant(player, reward, motivo) · RewardService.CompleteTutorial(player)
	· RewardService.DeclineTutorial(player)
]]

local Players = game:GetService("Players")
local DataStoreService = game:GetService("DataStoreService")
local GroupService = game:GetService("GroupService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SettingsFolder = ReplicatedStorage:WaitForChild("Settings")

assert(RunService:IsServer(), "RewardService solo funciona en el servidor")

local RewardsConfig = require(SettingsFolder:WaitForChild("RewardsConfig"))
local LiveOpsService = require(script.Parent:WaitForChild("LiveOpsService"))
local ShopConfig = require(SettingsFolder:WaitForChild("ShopConfig"))
local DataService = require(script.Parent:WaitForChild("DataService"))
local ShopService = require(script.Parent:WaitForChild("ShopService"))
local AntiCheatService = require(script.Parent:WaitForChild("AntiCheatService"))
local RewardsRemote = ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Remotes"):WaitForChild("RewardsRemote") :: RemoteFunction

type Reward = RewardsConfig.Reward

local INVITE_STORE = "InviteCredits_v1"
local INVITE_POLL = 120 -- s entre comprobaciones de amigos que entraron por tu invitación
local ITEM_DUPLICATE_COINS = 150
local CYCLE = #RewardsConfig.Daily.Days

local RewardService = {}
local started = false
local inviteStore: DataStore? = nil
local spinNames: { [string]: string } = {}
for key, spin in ShopConfig.Spins do
	spinNames[key] = spin.Name
end

--------------------------------------------------------------------------------
-- Entregar premios
--------------------------------------------------------------------------------
function RewardService.Grant(player: Player, reward: Reward, reason: string?): boolean
	if not DataService.Get(player) then
		return false
	end
	if reward.Coins and reward.Coins > 0 then
		DataService.AddCoins(player, reward.Coins)
	end
	if reward.Boost then
		DataService.AddBoost(player, reward.Boost.Multiplier, reward.Boost.Minutes)
	end
	-- Item (uno) o Items (varios, p. ej. códigos con skin + arma + emote)
	local items = {}
	if reward.Item then
		table.insert(items, reward.Item)
	end
	if type((reward :: any).Items) == "table" then
		for _, item in (reward :: any).Items do
			table.insert(items, item)
		end
	end
	for _, item in items do
		if not ShopService.GrantItem(player, item.Kind, item.Id) then
			DataService.AddCoins(player, ITEM_DUPLICATE_COINS)
		end
	end
	if reward.Spin then
		ShopService.GrantSpin(player, reward.Spin)
	end
	local text = RewardsConfig.Describe(reward, spinNames)
	DataService.Notify(player, "Toast", {
		Text = if reason then ("%s: %s"):format(reason, text) else text,
		Icon = RewardsConfig.IconOf(reward),
	})
	return true
end

--------------------------------------------------------------------------------
-- Recompensas diarias
--------------------------------------------------------------------------------
local function today(): number
	return ShopConfig.DayNumber()
end

local function nextDayOf(streak: number): number
	return streak % CYCLE + 1
end

local RESTORE_WINDOW = RewardsConfig.Daily.RestoreWindow or 86400

-- Faltó algún día (la racha está rota)
local function isMissed(daily: { Streak: number, LastDay: number }, day: number): boolean
	return daily.Streak > 0 and daily.LastDay < day - 1
end

-- Racha rota y ya pasó el plazo para salvarla: se pierde (vuelve al día 1)
local function isExpired(daily: { Streak: number, LastDay: number, RestoreUntil: number? }, day: number): boolean
	return isMissed(daily, day) and daily.RestoreUntil ~= nil and os.time() >= daily.RestoreUntil
end

-- Al volver con la racha rota empieza el plazo para salvarla (una sola vez)
local function startRestoreWindow(player: Player)
	local profile = DataService.Get(player)
	local daily = profile and profile.Rewards.Daily
	if daily and isMissed(daily, today()) and daily.RestoreUntil == nil then
		daily.RestoreUntil = os.time() + RESTORE_WINDOW
		DataService.MarkDirty(player)
	end
end

-- "claim" (puede reclamar), "claimed" (ya reclamó hoy) o "broken" (faltó algún día y aún
-- está dentro del plazo: puede salvar la racha con Robux; si reclama sin salvarla, vuelve
-- al día 1). Si el plazo pasó, la racha está perdida: "claim" del día 1
function RewardService.DailyState(player: Player): (string, number)
	local profile = DataService.Get(player)
	if not profile then
		return "claimed", 1
	end
	startRestoreWindow(player)
	local daily = profile.Rewards.Daily
	local day = today()
	if daily.LastDay >= day then
		return "claimed", nextDayOf(daily.Streak)
	elseif isExpired(daily, day) then
		return "claim", 1
	elseif daily.Streak > 0 and daily.LastDay < day - 1 then
		return "broken", nextDayOf(daily.Streak)
	end
	return "claim", nextDayOf(daily.Streak)
end

local function grantDaily(player: Player, keepDay: boolean): number?
	local profile = DataService.Get(player)
	if not profile then
		return nil
	end
	local daily = profile.Rewards.Daily
	local index = nextDayOf(daily.Streak)
	local reward = RewardsConfig.Daily.Days[index]
	if not reward then
		return nil
	end
	daily.Streak = index
	daily.RestoreUntil = nil
	if not keepDay then
		daily.LastDay = today()
	end
	DataService.MarkDirty(player)
	RewardService.Grant(player, reward, ("Day %d"):format(index))
	return index
end

local function claimDaily(player: Player): (boolean, any)
	local state = RewardService.DailyState(player)
	if state == "claimed" then
		return false, "Come back tomorrow for the next reward"
	end
	local profile = DataService.Get(player)
	if profile and (state == "broken" or isExpired(profile.Rewards.Daily, today())) then
		-- Perdió la racha: vuelve a empezar
		profile.Rewards.Daily.Streak = 0
	end
	local index = grantDaily(player, false)
	return index ~= nil, index
end

-- Compra DailyRestore: se salva la racha y se reclama el día que tocaba
local function onRestorePurchased(player: Player): boolean
	local profile = DataService.Get(player)
	if not profile then
		return false
	end
	local state = RewardService.DailyState(player)
	if state == "broken" then
		profile.Rewards.Daily.LastDay = today() - 1
		grantDaily(player, false)
	elseif state == "claim" then
		grantDaily(player, false)
	else
		-- Ya no hacía falta (reclamó mientras pagaba): adelanta el día siguiente
		grantDaily(player, true)
	end
	return true
end

-- Compra DailySkip: el premio del día siguiente ya, sin esperar a mañana
local function onSkipPurchased(player: Player): boolean
	local state = RewardService.DailyState(player)
	if state == "claimed" then
		return grantDaily(player, true) ~= nil
	elseif state == "broken" then
		local profile = DataService.Get(player)
		if profile then
			profile.Rewards.Daily.LastDay = today() - 1
		end
	end
	return grantDaily(player, false) ~= nil
end

--------------------------------------------------------------------------------
-- Grupo
--------------------------------------------------------------------------------
local function isInGroup(player: Player, groupId: number): boolean
	-- GetGroupsAsync no usa la caché de IsInGroup: vale si se unió hace un momento
	local ok, groups = pcall(function()
		return GroupService:GetGroupsAsync(player.UserId)
	end)
	if ok and type(groups) == "table" then
		for _, group in groups do
			if group.Id == groupId then
				return true
			end
		end
		return false
	end
	local okFallback, member = pcall(function()
		return player:IsInGroup(groupId)
	end)
	return okFallback and member == true
end

local function claimGroup(player: Player): (boolean, any)
	local profile = DataService.Get(player)
	local groupId = RewardsConfig.Group.GroupId
	if not profile then
		return false, "Your data is still loading"
	end
	if groupId == 0 then
		return false, "Group rewards aren't available yet"
	end
	if profile.Rewards.Group then
		return false, "You already claimed the group reward"
	end
	if not isInGroup(player, groupId) then
		return false, "Join the group first, then press claim again"
	end
	profile.Rewards.Group = true
	DataService.MarkDirty(player)
	RewardService.Grant(player, RewardsConfig.Group.Reward, "Group reward")
	return true, nil
end

--------------------------------------------------------------------------------
-- Códigos
--------------------------------------------------------------------------------
local function redeem(player: Player, raw: unknown): (boolean, any)
	local profile = DataService.Get(player)
	if not profile or type(raw) ~= "string" or #raw > 40 then
		return false, "Invalid code"
	end
	local code = string.upper((raw:gsub("%s", "")))
	-- Los fijos de RewardsConfig.Codes + los creados en directo (LiveOpsService, addcode)
	local entry = LiveOpsService.GetCode(code)
	if not entry then
		return false, "That code doesn't exist"
	end
	if entry.Expires and os.time() > entry.Expires then
		return false, "That code has expired"
	end
	if profile.Rewards.Codes[code] then
		return false, "You already used that code"
	end
	-- Códigos con usos limitados (para todo el juego): reserva uno
	if not LiveOpsService.ClaimUse(code, entry) then
		return false, "That code has no uses left"
	end
	profile.Rewards.Codes[code] = true
	DataService.MarkDirty(player)
	RewardService.Grant(player, entry.Reward, ("Code %s"):format(code))
	return true, RewardsConfig.Describe(entry.Reward, spinNames)
end

--------------------------------------------------------------------------------
-- Invitaciones
--------------------------------------------------------------------------------
local function getInviteStore(): DataStore?
	if inviteStore then
		return inviteStore
	end
	local ok, result = pcall(function()
		return DataStoreService:GetDataStore(INVITE_STORE)
	end)
	if ok then
		inviteStore = result
	end
	return inviteStore
end

local function inviterOf(player: Player): number?
	local ok, joinData = pcall(function()
		return player:GetJoinData()
	end)
	local candidate: number? = nil
	if ok and type(joinData) == "table" then
		local referred = joinData.ReferredByPlayerId
		if type(referred) == "number" and referred > 0 then
			candidate = referred
		elseif type(joinData.LaunchData) == "string" then
			candidate = tonumber(string.match(joinData.LaunchData, "^invite:(%d+)$"))
		end
	end
	if not candidate and player.FollowUserId > 0 then
		candidate = player.FollowUserId
	end
	if not candidate or candidate == player.UserId then
		return nil
	end
	local okFriends, friends = pcall(function()
		return player:IsFriendsWith(candidate :: number)
	end)
	return if okFriends and friends then candidate else nil
end

-- Cobra los amigos apuntados a su nombre
local function collectInvites(player: Player)
	local dataStore = getInviteStore()
	local profile = DataService.Get(player)
	if not dataStore or not profile or not DataService.IsLoaded(player) then
		return
	end
	local collected = 0
	local ok, err = pcall(function()
		dataStore:UpdateAsync("u_" .. player.UserId, function(data: any)
			collected = 0
			if type(data) ~= "table" or type(data.Pending) ~= "number" or data.Pending <= 0 then
				return nil
			end
			collected = data.Pending
			data.Pending = 0
			return data
		end)
	end)
	if not ok then
		warn("[RewardService] No se pudieron leer las invitaciones: " .. tostring(err))
		return
	end
	for _ = 1, collected do
		if player.Parent ~= Players then
			return
		end
		local invites = profile.Rewards.Invites
		invites.Count += 1
		DataService.MarkDirty(player)
		RewardService.Grant(player, RewardsConfig.Invites.PerFriend, "A friend joined")
		local milestone = RewardsConfig.Invites.Milestones[invites.Count]
		if milestone then
			RewardService.Grant(player, milestone, ("%d friends invited"):format(invites.Count))
		end
	end
end

local function creditInviter(newPlayer: Player)
	local inviterId = inviterOf(newPlayer)
	local dataStore = getInviteStore()
	if not inviterId or not dataStore then
		return
	end
	local credited = false
	local ok, err = pcall(function()
		dataStore:UpdateAsync("u_" .. inviterId, function(data: any)
			credited = false
			local record = if type(data) == "table" then data else { Friends = {}, Pending = 0 }
			record.Friends = if type(record.Friends) == "table" then record.Friends else {}
			record.Pending = if type(record.Pending) == "number" then record.Pending else 0
			local friendKey = tostring(newPlayer.UserId)
			if record.Friends[friendKey] then
				return nil -- ese amigo ya contó
			end
			record.Friends[friendKey] = true
			record.Pending += 1
			credited = true
			return record
		end)
	end)
	if not ok then
		warn("[RewardService] No se pudo apuntar la invitación: " .. tostring(err))
		return
	end
	local inviter = Players:GetPlayerByUserId(inviterId)
	if credited and inviter then
		collectInvites(inviter)
	end
end

--------------------------------------------------------------------------------
-- Tutorial
--------------------------------------------------------------------------------
function RewardService.CompleteTutorial(player: Player): boolean
	local profile = DataService.Get(player)
	if not profile or profile.Rewards.Tutorial == "done" then
		return false
	end
	profile.Rewards.Tutorial = "done"
	DataService.MarkDirty(player)
	RewardService.Grant(player, RewardsConfig.Tutorial.Reward, "Tutorial complete")
	return true
end

function RewardService.DeclineTutorial(player: Player)
	local profile = DataService.Get(player)
	if profile and profile.Rewards.Tutorial == "" then
		profile.Rewards.Tutorial = "declined"
		DataService.MarkDirty(player)
	end
end

--------------------------------------------------------------------------------
-- Arranque
--------------------------------------------------------------------------------
local function waitForData(player: Player): boolean
	local deadline = os.clock() + 40
	while player.Parent == Players and not DataService.IsLoaded(player) and os.clock() < deadline do
		task.wait(0.5)
	end
	return player.Parent == Players and DataService.IsLoaded(player)
end

local function onPlayerAdded(player: Player)
	task.spawn(creditInviter, player)
	task.spawn(function()
		if waitForData(player) then
			startRestoreWindow(player)
			collectInvites(player)
		end
	end)
end

function RewardService.Start()
	if started then
		return
	end
	started = true

	ShopService.RegisterProductHandler("DailyRestore", onRestorePurchased)
	ShopService.RegisterProductHandler("DailySkip", onSkipPurchased)

	RewardsRemote.OnServerInvoke = function(player: Player, action: unknown, argument: unknown): (boolean, any)
		if not AntiCheatService.Throttle(player, "RewardsRemote") then
			return false, "Slow down"
		end
		if not DataService.IsLoaded(player) then
			return false, "Your data is still loading"
		end
		if action == "ClaimDaily" then
			return claimDaily(player)
		elseif action == "RestoreDaily" then
			if RewardService.DailyState(player) ~= "broken" then
				return false, "Your streak isn't lost"
			end
			return ShopService.PromptProduct(player, RewardsConfig.Daily.RestoreProduct)
		elseif action == "SkipDaily" then
			if RewardService.DailyState(player) ~= "claimed" then
				return false, "Claim today's reward first"
			end
			return ShopService.PromptProduct(player, RewardsConfig.Daily.SkipProduct)
		elseif action == "ClaimGroup" then
			return claimGroup(player)
		elseif action == "Redeem" then
			return redeem(player, argument)
		end
		return false, "Unknown action"
	end

	Players.PlayerAdded:Connect(onPlayerAdded)
	for _, player in Players:GetPlayers() do
		onPlayerAdded(player)
	end
	task.spawn(function()
		while true do
			task.wait(INVITE_POLL)
			for _, player in Players:GetPlayers() do
				task.spawn(collectInvites, player)
			end
		end
	end)
end

return RewardService
