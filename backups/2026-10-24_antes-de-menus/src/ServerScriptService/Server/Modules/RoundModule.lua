--!strict
--[[
	RoundModule
	Tipo: ModuleScript (servidor)
	Ruta: ServerScriptService > Server > Modules > RoundModule

	Bucle de rondas:
	  waiting       esperando jugadores suficientes
	  intermission  votación del mapa (pisando las plataformas de MapChoose)
	  modevote      votación del modo en pantalla (ModeVoteService, ModeVoteGui)
	  ingame        ronda con las reglas del modo elegido (GameModes)
	  gameover      cinemática de los ganadores + tabla de resultados (RoundStats)

	Atributos de Workspace para los clientes: RoundStatus, RoundTime, RoundMode,
	RoundWinner, MinPlayers. RoundGuiRemote manda (estado, segundos, info).

	Los personajes se cargan desde aquí (Players.CharacterAutoLoads = false): al entrar,
	al morir en el lobby, al quedar eliminado (al lobby como espectador) y cuando un modo
	devuelve a alguien al mapa (infección, rey, pilla-pilla).
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Modules = game:GetService("ServerScriptService").Server.Modules

local GameConfig = require(Modules.GameConfig)
local GameState = require(Modules.GameState)
local PlayerManager = require(Modules.PlayerManager)
local MapManager = require(Modules.MapManager)
local Votation = require(Modules.VotationManager)
local WeaponService = require(Modules.WeaponService)
local TeamService = require(Modules.TeamService)
local DamageService = require(Modules.DamageService)
local CoinService = require(Modules.CoinService)
local RoundStats = require(Modules.RoundStats)
local ModeVoteService = require(Modules.ModeVoteService)
local CutsceneService = require(Modules.CutsceneService)
local LoadoutService = require(Modules.LoadoutService)
local AbilityService = require(Modules.AbilityService)
local GameModes = require(Modules.GameModes)

local Shared = ReplicatedStorage:WaitForChild("Shared")
local ModesConfig = require(Shared:WaitForChild("Modules"):WaitForChild("ModesConfig"))

local MapsFolder = ServerStorage:WaitForChild("Maps")

assert(RunService:IsServer(), "RoundModule solo funciona en el servidor")

local Remotes = Shared.Remotes
local RoundGuiRemote = Remotes.RoundGuiRemote :: RemoteEvent
local RoundRemote = Remotes:WaitForChild("RoundRemote") :: RemoteEvent

type Participant = {
	Connections: { RBXScriptConnection },
}

type MapInstance = MapManager.MapInstance

local DEFAULT_MIN_PLAYERS = 2
local LOBBY_RESPAWN_TIME = 3
local ELIMINATED_RESPAWN_TIME = 4

-- Posición a la que se moverá el pivote de cada mapa.
local MAP_POSITION = CFrame.new(0, 0, 0)

local time = 0
local status: GameState.GameState = "waiting"
local statusInfo: { [string]: any } = {}
local started = false
local random = Random.new()
local soloRound = false
local studioDummy: Model? = nil

local participants: { [Player]: Participant } = {}
local currentMode: GameModes.Mode? = nil
local currentContext: GameModes.Context? = nil
local roleSpeeds: { [Player]: number } = {}
local lobbySpawn: BasePart? = nil
local RoundSystem = {}

--------------------------------------------------------------------------------
-- Configuración
--------------------------------------------------------------------------------
local function getDuration(key: string, default: number): number
	local value = GameConfig:GetConfig(key)
	if typeof(value) == "number" and value >= 0 and value < math.huge then
		return math.floor(value)
	end
	return default
end

local function isSoloTestEnabled(): boolean
	return RunService:IsStudio() and GameConfig:GetConfig("STUDIO_SOLO_TEST") == true
end

local function getMinPlayers(): number
	if isSoloTestEnabled() then
		return 1
	end
	local value = GameConfig:GetConfig("MIN_PLAYERS")
	if typeof(value) == "number" and value >= 1 then
		return math.floor(value)
	end
	return DEFAULT_MIN_PLAYERS
end

--------------------------------------------------------------------------------
-- Estado público
--------------------------------------------------------------------------------
local function LoadRoundGui(player: Player?)
	if player then
		RoundGuiRemote:FireClient(player, status, time, statusInfo)
	else
		RoundGuiRemote:FireAllClients(status, time, statusInfo)
	end
end

local lastStatus: GameState.GameState? = nil
local lastTime: number? = nil

local function publish(force: boolean?)
	workspace:SetAttribute("RoundStatus", status)
	workspace:SetAttribute("RoundTime", time)
	workspace:SetAttribute("RoundWinner", statusInfo.Winner or "")
	workspace:SetAttribute("MinPlayers", getMinPlayers())
	if not force and lastStatus == status and lastTime == time then
		return
	end
	lastStatus = status
	lastTime = time
	LoadRoundGui(nil)
end

local function setStatus(value: GameState.GameState, info: { [string]: any }?)
	status = value
	time = 0
	statusInfo = info or {}
	publish(true)
end

--------------------------------------------------------------------------------
-- Jugadores
--------------------------------------------------------------------------------
local function getLivingCharacter(player: Player): (Model?, Humanoid?, BasePart?)
	local character = player.Character
	if not character or not character:IsDescendantOf(workspace) then
		return nil, nil, nil
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local root = character:FindFirstChild("HumanoidRootPart")
	if not humanoid or humanoid.Health <= 0 or not root or not root:IsA("BasePart") then
		return nil, nil, nil
	end
	return character, humanoid, root
end

local function loadCharacterLater(player: Player, delay: number)
	task.delay(delay, function()
		if player.Parent ~= Players then
			return
		end
		-- Si un modo ya lo devolvió al mapa, no se toca
		local character = player.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		if humanoid and humanoid.Health > 0 then
			return
		end
		pcall(function()
			player:LoadCharacter()
		end)
	end)
end

local onParticipantDied: (player: Player, humanoid: Humanoid) -> ()

local function watchCharacter(player: Player, character: Model)
	local humanoid = character:WaitForChild("Humanoid", 10)
	if not humanoid or not humanoid:IsA("Humanoid") then
		return
	end
	humanoid.Died:Connect(function()
		if participants[player] and player:GetAttribute("Status") == "game" then
			onParticipantDied(player, humanoid)
		else
			loadCharacterLater(player, LOBBY_RESPAWN_TIME)
		end
	end)
	local speed = roleSpeeds[player]
	if speed and speed ~= 1 then
		character:SetAttribute("RoleSpeedMultiplier", speed)
	end
end

local function registerPlayer(player: Player)
	if PlayerManager:IsPlaying(player) == nil then
		PlayerManager:AddPlayer(player, {
			player = player,
			playing = false,
			role = "na",
			weapon = "",
			alive = false,
			status = "lobby",
		})
	end
	player.CharacterAdded:Connect(function(character)
		watchCharacter(player, character)
		if not participants[player] then
			PlayerManager:UpdateState(player, { alive = true })
		end
	end)
	if player.Character then
		task.spawn(watchCharacter, player, player.Character)
	else
		pcall(function()
			player:LoadCharacter()
		end)
	end
end

local function getEligiblePlayers(): { Player }
	local result: { Player } = {}
	for _, player in Players:GetPlayers() do
		if PlayerManager:GetStatus(player) == "noplay" then
			continue
		end
		if getLivingCharacter(player) then
			table.insert(result, player)
		end
	end
	return result
end

--------------------------------------------------------------------------------
-- Mapas
--------------------------------------------------------------------------------
local function getMapSpawns(mapModel: Model): (BasePart?, BasePart?)
	local spawns = mapModel:FindFirstChild("RoundSpawns")
	if not spawns or not spawns:IsA("Folder") then
		warn(("El mapa %s no tiene una carpeta RoundSpawns"):format(mapModel.Name))
		return nil, nil
	end
	local blindSpawn = spawns:FindFirstChild("Blind")
	local survivorSpawn = spawns:FindFirstChild("Survivors")
	if not blindSpawn or not blindSpawn:IsA("BasePart") or not survivorSpawn or not survivorSpawn:IsA("BasePart") then
		warn(("El mapa %s necesita RoundSpawns > Blind y Survivors (partes)"):format(mapModel.Name))
		return nil, nil
	end
	return blindSpawn, survivorSpawn
end

type MapVoteOptions = { A: MapInstance, B: MapInstance, C: MapInstance }

local function getVoteOptions(): MapVoteOptions?
	local available: { MapInstance } = {}
	for _, instance in MapsFolder:GetChildren() do
		if instance:IsA("Model") then
			table.insert(available, { name = instance.Name, model = instance })
		end
	end
	if #available < 3 then
		warn(("Se necesitan al menos 3 modelos en ServerStorage.Maps para votar; hay %d."):format(#available))
		return nil
	end
	for index = #available, 2, -1 do
		local swapIndex = random:NextInteger(1, index)
		available[index], available[swapIndex] = available[swapIndex], available[index]
	end
	return { A = available[1], B = available[2], C = available[3] }
end

local function getRandomOption(options: MapVoteOptions): MapInstance
	local index = random:NextInteger(1, 3)
	return if index == 1 then options.A elseif index == 2 then options.B else options.C
end

local function loadMap(selectedMap: MapInstance?): (MapInstance?, BasePart?, BasePart?)
	if not selectedMap then
		warn("No hay ningún mapa seleccionado ni mapas disponibles en ServerStorage.Maps")
		return nil, nil, nil
	end
	local loadedMap = MapManager.LoadMap(selectedMap, MAP_POSITION)
	if not loadedMap then
		warn(("No se pudo cargar el mapa %s"):format(selectedMap.name))
		return nil, nil, nil
	end
	print(("Mapa cargado: %s"):format(loadedMap.name))
	local blindSpawn, survivorSpawn = getMapSpawns(loadedMap.model)
	if not blindSpawn or not survivorSpawn then
		MapManager.UnloadCurrentMap()
		return nil, nil, nil
	end
	return loadedMap, blindSpawn, survivorSpawn
end

local function unloadCurrentMap()
	local map = MapManager.GetCurrentMap()
	if map then
		print(("Descargando mapa: %s"):format(map.name))
		MapManager.UnloadCurrentMap()
	end
end

--------------------------------------------------------------------------------
-- Pruebas en Studio
--------------------------------------------------------------------------------
local function spawnStudioDummy(at: CFrame)
	task.spawn(function()
		local ok, result = pcall(function()
			return Players:CreateHumanoidModelFromDescription(Instance.new("HumanoidDescription"), Enum.HumanoidRigType.R6)
		end)
		if not ok or not result then
			warn("[RoundModule] No se pudo crear el muñeco de pruebas: " .. tostring(result))
			return
		end
		local dummy = result :: Model
		dummy.Name = "MuñecoDePruebas"
		dummy:SetAttribute("WeaponTarget", true)
		local humanoid = dummy:FindFirstChildOfClass("Humanoid")
		if humanoid then
			humanoid.DisplayName = "Muñeco (Studio)"
		end
		dummy:PivotTo(at)
		dummy.Parent = workspace
		studioDummy = dummy
	end)
end

local function removeStudioDummy()
	if studioDummy then
		studioDummy:Destroy()
		studioDummy = nil
	end
end

--------------------------------------------------------------------------------
-- Contexto para los modos
--------------------------------------------------------------------------------
local function spreadPoints(map: Model, blindSpawn: BasePart, survivorSpawn: BasePart): { BasePart }
	local points: { BasePart } = {}
	local spawns = map:FindFirstChild("Spawns")
	if spawns then
		for _, child in spawns:GetChildren() do
			if child:IsA("BasePart") then
				table.insert(points, child)
			end
		end
	end
	if #points == 0 then
		points = { blindSpawn, survivorSpawn }
	end
	table.sort(points, function(a, b)
		return a.Name < b.Name
	end)
	return points
end

local function eliminate(player: Player)
	if not participants[player] then
		return
	end
	local optedOut = PlayerManager:GetStatus(player) == "noplay"
	WeaponService.StripAll(player)
	RoundStats.MarkDeath(player)
	PlayerManager:UpdateState(player, {
		playing = false,
		alive = false,
		status = if optedOut then "noplay" else "spectator",
	})
	TeamService.SetTeam(player, "Lobby")
	roleSpeeds[player] = nil
end

local function buildContext(modeId: string, map: Model, list: { Player }, blindSpawn: BasePart, survivorSpawn: BasePart): GameModes.Context
	local points = spreadPoints(map, blindSpawn, survivorSpawn)
	local ctx: GameModes.Context
	ctx = {
		ModeId = modeId,
		Map = map,
		Players = list,
		Solo = soloRound,
		SoloRole = if GameConfig:GetConfig("STUDIO_SOLO_ROLE") == "survivor" then "survivor" else "blind",
		Random = Random.new(),
		Data = {},

		SetRole = function(player: Player, role: string, team: string, speed: number?)
			local character, humanoid, root = getLivingCharacter(player)
			PlayerManager:UpdateState(player, {
				playing = true,
				alive = character ~= nil,
				role = role :: any,
				status = "game",
				humanoid = humanoid,
				root = root,
			})
			TeamService.SetTeam(player, team)
			roleSpeeds[player] = speed or 1
			if character then
				character:SetAttribute("RoleSpeedMultiplier", if speed and speed ~= 1 then speed else nil)
			end
			RoundStats.Track(player, role, team)
		end,
		GiveWeapon = function(player: Player, weaponName: string?)
			WeaponService.StripAll(player)
			local name = weaponName or LoadoutService.GetWeapon(player)
			if WeaponService.Give(player, name, LoadoutService.GetSkin(player)) then
				PlayerManager:UpdateState(player, { weapon = name })
			end
		end,
		StripWeapons = function(player: Player)
			WeaponService.StripAll(player)
		end,
		SpawnFor = function(kind: string, index: number): CFrame
			if kind == "Blind" then
				local offset = (index - 1)
				return blindSpawn.CFrame * CFrame.new((offset % 3) * 4 - 4, 3, math.floor(offset / 3) * 4)
			elseif kind == "Survivor" then
				local offset = (index - 1)
				return survivorSpawn.CFrame * CFrame.new((offset % 4) * 4 - 6, 3, math.floor(offset / 4) * 4)
			end
			local point = points[(index - 1) % #points + 1]
			local ring = math.floor((index - 1) / #points)
			return point.CFrame * CFrame.new(ring * 3, 3, 0)
		end,
		Teleport = function(player: Player, destination: CFrame)
			PlayerManager:MoveCharacter(player, destination)
		end,
		Respawn = function(player: Player, onCharacter: (character: Model) -> ())
			if player.Parent ~= Players or not participants[player] then
				return
			end
			task.spawn(function()
				local ok = pcall(function()
					player:LoadCharacter()
				end)
				local character = player.Character
				if not ok or not character or not participants[player] or currentContext ~= ctx then
					return
				end
				local humanoid = character:WaitForChild("Humanoid", 5)
				local root = character:WaitForChild("HumanoidRootPart", 5)
				PlayerManager:UpdateState(player, {
					alive = true,
					playing = true,
					status = "game",
					humanoid = if humanoid and humanoid:IsA("Humanoid") then humanoid else nil,
					root = if root and root:IsA("BasePart") then root else nil,
				})
				onCharacter(character)
			end)
		end,
		Eliminate = eliminate,
		IsAlive = function(player: Player): boolean
			return participants[player] ~= nil
				and player.Parent == Players
				and player:GetAttribute("Status") == "game"
				and player:GetAttribute("Alive") == true
				and getLivingCharacter(player) ~= nil
		end,
		Alive = function(role: string?): { Player }
			local result: { Player } = {}
			for player in participants do
				if ctx.IsAlive(player) and (role == nil or player:GetAttribute("Role") == role) then
					table.insert(result, player)
				end
			end
			return result
		end,
		AliveInTeam = function(team: string): { Player }
			local result: { Player } = {}
			for player in participants do
				if ctx.IsAlive(player) and player:GetAttribute("Team") == team then
					table.insert(result, player)
				end
			end
			return result
		end,
		Announce = function(players: { Player }?, text: string, icon: string?)
			local payload = { Text = text, Icon = icon }
			if players then
				for _, player in players do
					RoundRemote:FireClient(player, "Announce", payload)
				end
			else
				for player in participants do
					if player.Parent == Players then
						RoundRemote:FireClient(player, "Announce", payload)
					end
				end
			end
		end,
	}
	return ctx
end

onParticipantDied = function(player: Player, humanoid: Humanoid)
	local killer = DamageService.GetKiller(humanoid)
	if killer and killer ~= player and participants[killer] then
		RoundStats.AddKill(killer)
	end
	PlayerManager:UpdateState(player, { alive = false })
	local mode, ctx = currentMode, currentContext
	local handled = false
	if mode and ctx and mode.OnKilled then
		local ok, result = pcall(mode.OnKilled, ctx, killer, player)
		if not ok then
			warn("[RoundModule] Error en OnKilled: " .. tostring(result))
		end
		handled = ok and result == true
	end
	if not handled then
		eliminate(player)
		loadCharacterLater(player, ELIMINATED_RESPAWN_TIME)
	end
end

--------------------------------------------------------------------------------
-- Volver al lobby
--------------------------------------------------------------------------------
local function returnToLobby()
	removeStudioDummy()
	for player in participants do
		if player.Parent ~= Players then
			continue
		end
		local optedOut = PlayerManager:GetStatus(player) == "noplay"
		local wasInGame = PlayerManager:GetStatus(player) == "game"
		WeaponService.StripAll(player)
		roleSpeeds[player] = nil
		PlayerManager:UpdateState(player, {
			playing = false,
			alive = true,
			role = "na",
			weapon = "",
			status = if optedOut then "noplay" else "lobby",
		})
		TeamService.SetTeam(player, "Lobby")
		-- Quien seguía en el mapa recibe un personaje nuevo (sin vida extra del juggernaut,
		-- atributos ni armas de la ronda); los eliminados ya están en el lobby
		if not wasInGame then
			continue
		end
		task.spawn(function()
			pcall(function()
				player:LoadCharacter()
			end)
			local spawn = lobbySpawn
			if spawn and player.Character then
				PlayerManager:MoveCharacter(player, spawn.CFrame * CFrame.new(0, 3, 0))
			end
		end)
	end
	table.clear(participants)
	soloRound = false
end

--------------------------------------------------------------------------------
-- Temporizador
--------------------------------------------------------------------------------
local function countdown(duration: number, cancel: (() -> boolean)?): boolean
	local deadline = os.clock() + duration
	while true do
		if cancel and cancel() then
			time = 0
			publish()
			return false
		end
		time = math.max(0, math.ceil(deadline - os.clock()))
		publish()
		if time == 0 then
			return true
		end
		task.wait(0.2)
	end
end

--------------------------------------------------------------------------------
-- Una ronda
--------------------------------------------------------------------------------
local function chooseMode(list: { Player }): string
	local forced = GameConfig:GetConfig("FORCE_MODE")
	if RunService:IsStudio() and type(forced) == "string" and ModesConfig.Modes[forced] then
		return forced
	end
	setStatus("modevote")
	local voteTime = getDuration("MODE_VOTE_TIME", ModesConfig.VoteTime)
	local options = ModeVoteService.Start(#list, voteTime, soloRound or isSoloTestEnabled())
	countdown(voteTime, nil)
	local winner = ModeVoteService.Stop()
	return winner or options[1] or "Classic"
end

local function playRound(modeId: string, map: Model, list: { Player }, blindSpawn: BasePart, survivorSpawn: BasePart)
	local mode = GameModes.Get(modeId)
	if not mode then
		warn(("[RoundModule] Modo desconocido: %s"):format(modeId))
		return
	end
	table.clear(participants)
	soloRound = isSoloTestEnabled() and #list == 1
	for _, player in list do
		participants[player] = { Connections = {} }
	end
	workspace:SetAttribute("RoundMode", modeId)
	RoundStats.Begin(modeId)
	local ctx = buildContext(modeId, map, list, blindSpawn, survivorSpawn)
	currentMode = mode
	currentContext = ctx

	DamageService.SetRule(function(attacker: Player?, target: Player): string
		if mode.Rule then
			return mode.Rule(ctx, attacker, target)
		end
		return DamageService.DefaultRule(attacker, target)
	end)
	local hitConnection = DamageService.Hit.Event:Connect(function(attacker, target, info, result)
		if mode.OnHit then
			local onHit = mode.OnHit :: any
			local ok, err = pcall(function()
				onHit(ctx, attacker, target, info, result)
			end)
			if not ok then
				warn("[RoundModule] Error en OnHit: " .. tostring(err))
			end
		end
	end)
	local coinConnection = CoinService.Collected.Event:Connect(function(player: Player, amount: number)
		RoundStats.AddCoins(player, amount)
	end)

	local okSetup, setupError = pcall(function()
		mode.Setup(ctx)
	end)
	if not okSetup then
		warn("[RoundModule] Error al preparar el modo: " .. tostring(setupError))
	end
	if soloRound and list[1] then
		spawnStudioDummy(ctx.SpawnFor("Survivor", 3) * CFrame.new(0, 0, -8))
	end
	CutsceneService.Snapshot(list)
	CoinService.SpawnForRound(map, #list)

	setStatus("ingame", { Mode = modeId })
	local detected: GameModes.Result? = nil
	countdown(getDuration("ROUND_TIME", 180), function(): boolean
		if soloRound then
			return #ctx.Alive(nil) == 0
		end
		local ok, result = pcall(mode.CheckWinner, ctx)
		if ok and result then
			detected = result
			return true
		end
		return false
	end)
	local result: GameModes.Result
	if detected then
		result = detected
	else
		local ok, timeUp = pcall(mode.OnTimeUp, ctx)
		result = if ok and timeUp then timeUp else { Winners = {}, Title = "RONDA TERMINADA", Draw = true }
	end

	-- Fin: premios, cinemática y resumen
	CoinService.Clear()
	AbilityService.ResetRound()
	-- Durante la cinemática nadie hace daño
	DamageService.SetRule(function(): string
		return "none"
	end)
	hitConnection:Disconnect()
	coinConnection:Disconnect()
	local winners: { Player } = {}
	for _, player in result.Winners do
		if player.Parent == Players then
			table.insert(winners, player)
		end
	end
	local summaries = RoundStats.Finish(winners, result.Draw == true)
	local shown = CutsceneService.Show(winners)
	local names: { string } = {}
	for _, player in winners do
		table.insert(names, player.DisplayName)
	end
	local cutsceneTime = getDuration("CUTSCENE_TIME", 7)
	local winningTime = getDuration("WINNING_TIME", 15)
	setStatus("gameover", {
		Mode = modeId,
		Winner = result.Title,
		Subtitle = result.Subtitle,
		Color = result.Color,
	})
	for player in participants do
		if player.Parent ~= Players then
			continue
		end
		local playerStatus = player:GetAttribute("Status")
		if playerStatus == "game" or playerStatus == "spectator" then
			RoundRemote:FireClient(player, "Cutscene", {
				Title = result.Title,
				Subtitle = result.Subtitle,
				Color = result.Color,
				Winners = shown,
				Names = names,
				Duration = cutsceneTime,
				Won = table.find(winners, player) ~= nil,
				Draw = result.Draw == true,
			})
			local summary = summaries[player]
			if summary then
				RoundRemote:FireClient(player, "Summary", summary)
			end
		end
	end
	countdown(winningTime, nil)

	if mode.Cleanup then
		pcall(mode.Cleanup, ctx)
	end
	currentMode = nil
	currentContext = nil
	CutsceneService.Clear()
	CutsceneService.ClearSnapshots()
	RoundStats.Clear()
	workspace:SetAttribute("RoundMode", nil)
	returnToLobby()
	DamageService.SetRule(nil)
end

--------------------------------------------------------------------------------
-- API pública
--------------------------------------------------------------------------------
function RoundSystem:GetStatus(): GameState.GameState
	return status
end

function RoundSystem:GetTime(): number
	return time
end

function RoundSystem:Start()
	if started then
		return
	end
	started = true
	Players.CharacterAutoLoads = false

	RoundGuiRemote.OnServerEvent:Connect(function(player: Player)
		LoadRoundGui(player)
	end)
	Players.PlayerAdded:Connect(registerPlayer)
	Players.PlayerRemoving:Connect(function(player: Player)
		participants[player] = nil
		roleSpeeds[player] = nil
		PlayerManager:RemovePlayer(player)
	end)
	for _, player in Players:GetPlayers() do
		registerPlayer(player)
	end
	ModeVoteService.Init()
	publish(true)

	local globalSpawns = workspace:WaitForChild("RoundSpawns")
	local lobbySpawnInstance = globalSpawns:WaitForChild("LobbySpawn")
	assert(lobbySpawnInstance:IsA("BasePart"), "Workspace.RoundSpawns.LobbySpawn debe ser un Part")
	lobbySpawn = lobbySpawnInstance

	task.spawn(function()
		while true do
			setStatus("waiting")
			while #getEligiblePlayers() < getMinPlayers() do
				task.wait(0.5)
			end

			-- 1. Votación del mapa (plataformas)
			setStatus("intermission")
			local voteOptions = getVoteOptions()
			Votation.Stop()
			if voteOptions then
				Votation.Start(voteOptions)
			end
			local completed = countdown(getDuration("INTERMISSION_TIME", 15), function(): boolean
				return #getEligiblePlayers() < getMinPlayers()
			end)
			if not completed or #getEligiblePlayers() < getMinPlayers() then
				Votation.Stop()
				continue
			end
			local selectedMap: MapInstance? = nil
			if voteOptions then
				selectedMap = Votation.GetWinner() or getRandomOption(voteOptions)
				Votation.Stop()
			else
				selectedMap = MapManager.GetMap()
			end

			-- 2. Votación del modo (pantalla)
			local list = getEligiblePlayers()
			soloRound = isSoloTestEnabled() and #list == 1
			local modeId = chooseMode(list)

			-- 3. Mapa
			local loadedMap, blindSpawn, survivorSpawn = loadMap(selectedMap)
			if not loadedMap or not blindSpawn or not survivorSpawn then
				task.wait(1)
				continue
			end
			list = getEligiblePlayers()
			if #list < getMinPlayers() then
				unloadCurrentMap()
				continue
			end

			-- 4. Ronda
			local roundList = list
			local ok, err = pcall(function()
				playRound(modeId, loadedMap.model, roundList, blindSpawn, survivorSpawn)
			end)
			if not ok then
				warn("[RoundModule] Error en la ronda: " .. tostring(err))
				currentMode = nil
				currentContext = nil
				DamageService.SetRule(nil)
				CoinService.Clear()
				AbilityService.ResetRound()
				workspace:SetAttribute("RoundMode", nil)
				returnToLobby()
			end
			unloadCurrentMap()
		end
	end)
end

return RoundSystem
