--!strict
--[[
	RoundModule
	Tipo: ModuleScript (servidor)
	Ruta: ServerScriptService > Server > Modules > RoundModule

	Bucle de rondas:
	  waiting       esperando jugadores suficientes
	  intermission  descanso en el lobby (INTERMISSION_TIME, sin votar)
	  mapvote       votación del mapa (pisando las plataformas de MapChoose, MAP_VOTE_TIME)
	  modevote      votación del modo en pantalla (ModeVoteService, ModeVoteGui)
	  loading       ya en el mapa y congelados, con pantalla de carga, hasta que todos los
	                clientes confirman que lo tienen cargado (o MATCH_LOADING_TIMEOUT)
	  ingame        ronda con las reglas del modo elegido (GameModes)
	  gameover      cinemática de los ganadores + tabla de resultados (RoundStats)

	Al entrar, cada jugador está en el menú principal (atributo "InMenu"): no cuenta para
	las rondas hasta que pulsa JUGAR. RoundRemote (cliente → servidor):
	  ("Play")         sale del menú principal
	  ("LeaveMatch")   botón "Ir al lobby" en partida: queda eliminado y vuelve al lobby
	  ("MatchReady")   su cliente ya cargó el mapa de la ronda
	  ("Stuck")        en su pantalla el personaje cayó al vacío o perdió las piezas
	                   (SafetyClient); SafetyService lo mata también aquí
	  ("Revive")       pide revivir con Robux (producto "Revive" de ShopConfig)

	Al quedar eliminado en plena ronda, el servidor le manda ("Death", info): por qué
	murió (quién, con qué arma o habilidad, si se cayó) para la pantalla de muerte
	(DeathClient). Vuelve al lobby a los DEATH_SCREEN_TIME segundos, salvo que reviva:
	una vez por ronda, en el mismo papel y bando, en un punto de salida del mapa
	(("Revived") o ("ReviveFailed", { Reason })).

	Atributos de Workspace para los clientes: RoundStatus, RoundTime, RoundMode,
	RoundWinner, MinPlayers, EligiblePlayers (los que pueden entrar ya: sin "No juego", sin
	estar en el menú principal ni en el tutorial). RoundGuiRemote manda (estado, segundos, info).

	Los personajes se cargan desde aquí (Players.CharacterAutoLoads = false): al entrar,
	al morir en el lobby, al quedar eliminado (al lobby como espectador) y cuando un modo
	devuelve a alguien al mapa (infección, rey, pilla-pilla).
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")
local SettingsFolder = game:GetService("ReplicatedStorage"):WaitForChild("Settings")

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
local SafetyService = require(Modules.SafetyService)
local ModeVoteService = require(Modules.ModeVoteService)
local CutsceneService = require(Modules.CutsceneService)
local LoadoutService = require(Modules.LoadoutService)
local AbilityService = require(Modules.AbilityService)
local GameModes = require(Modules.GameModes)
local RagdollService = require(Modules.RagdollService)
local CorrectionService = require(Modules.CorrectionService)
local ShopService = require(Modules.ShopService)
local DataService = require(Modules.DataService)

local Shared = ReplicatedStorage:WaitForChild("Shared")
local ModesConfig = require(SettingsFolder:WaitForChild("ModesConfig"))
local ShopConfig = require(SettingsFolder:WaitForChild("ShopConfig"))
local WeaponsConfig = require(SettingsFolder:WaitForChild("WeaponsConfig"))
local AbilitiesConfig = require(SettingsFolder:WaitForChild("AbilitiesConfig"))

local MapsFolder = ServerStorage:WaitForChild("Maps")

assert(RunService:IsServer(), "RoundModule solo funciona en el servidor")

local Remotes = Shared.Remotes
local RoundGuiRemote = Remotes.RoundGuiRemote :: RemoteEvent
local RoundRemote = Remotes:WaitForChild("RoundRemote") :: RemoteEvent

type Participant = {
	Connections: { RBXScriptConnection },
}

-- Lo que hace falta para revivir a alguien como estaba
type ReviveInfo = {
	Role: string,
	Team: string,
	Speed: number?,
	Weapon: string?,
	Ctx: any,
	At: number,
}

type MapInstance = MapManager.MapInstance

local DEFAULT_MIN_PLAYERS = 2
local LOBBY_RESPAWN_TIME = 3
local ELIMINATED_RESPAWN_TIME = 4
local DEATH_SCREEN_TIME = 10 -- s de la pantalla de muerte (repetición) antes de volver al lobby
local roundEnding = false -- ya hay ganador (aunque aún no se haya puesto "gameover")
local LAST_DEATH_GRACE = 0.6 -- s antes de enseñar la repetición (si la ronda acaba en ese rato, no sale)
local REVIVE_WINDOW = 30 -- s desde la muerte en los que aún se puede revivir (la compra tarda)
local REVIVE_PRODUCT = "Revive"
local MIN_LOADING_TIME = 2.5 -- la pantalla de carga se ve al menos esto
local TRANSITION_TIME = 0.55 -- lo que tarda la cortina de transición en tapar la pantalla

-- Posición a la que se moverá el pivote de cada mapa: lejos del lobby, para que desde el
-- mapa no se vea el lobby y nadie caiga del lobby al mapa (ni al revés).
local MAP_POSITION = CFrame.new(2500, 0, 0)

local time = 0
local status: GameState.GameState = "waiting"
local statusInfo: { [string]: any } = {}
local started = false
local random = Random.new()
local soloRound = false
-- Solo en Studio (STUDIO_SOLO_DEATH_CAM): la ronda en solitario espera a que termine tu
-- pantalla de muerte antes de acabar
local soloDeathCamUntil = 0
local studioDummy: Model? = nil

local participants: { [Player]: Participant } = {}
local quitters: { [Player]: boolean } = {} -- se fueron al lobby con el botón: no ganan
local readyPlayers: { [Player]: boolean } = {} -- ya cargaron el mapa (fase loading)
local revivable: { [Player]: ReviveInfo } = {} -- eliminados en esta ronda que pueden revivir
local revived: { [Player]: boolean } = {} -- ya revivieron esta ronda (solo una vez)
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
local getEligiblePlayers: () -> { Player } -- más abajo (Jugadores)

local function publish(force: boolean?)
	workspace:SetAttribute("RoundStatus", status)
	workspace:SetAttribute("RoundTime", time)
	workspace:SetAttribute("RoundWinner", statusInfo.Winner or "")
	workspace:SetAttribute("MinPlayers", getMinPlayers())
	workspace:SetAttribute("EligiblePlayers", #getEligiblePlayers())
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
	-- El reloj de la ronda se pone en marcha con la cuenta atrás de la fase (countdown)
	workspace:SetAttribute("PhaseDuration", nil)
	workspace:SetAttribute("PhaseEndsAt", nil)
	publish(true)
end

--------------------------------------------------------------------------------
-- Jugadores
--------------------------------------------------------------------------------
local function getLivingCharacter(player: Player): (Model?, Humanoid?, BasePart?)
	local character = player.Character
	if not character or not SafetyService.IsAlive(character) then
		return nil, nil, nil
	end
	return character, character:FindFirstChildOfClass("Humanoid"), character:FindFirstChild("HumanoidRootPart") :: BasePart
end

-- Compras de revivir en curso (hora en que se abrió la ventana): mientras está abierta no
-- se le devuelve al lobby, así revivir le lleva directo al mapa
local pendingRevive: { [Player]: number } = {}
local PENDING_REVIVE_MAX = 30 -- s como mucho esperando a que termine la compra
-- Hasta cuándo un muerto espera a propósito su personaje nuevo (pantalla de muerte, compra
-- de revivir): SafetyService no debe tomarlo por atascado y devolverlo antes al lobby
local awaitingRespawn: { [Player]: number } = {}

local function loadCharacterLater(player: Player, delay: number)
	awaitingRespawn[player] = os.clock() + delay + PENDING_REVIVE_MAX + 2
	task.delay(delay, function()
		while pendingRevive[player] and os.clock() - pendingRevive[player] < PENDING_REVIVE_MAX and player.Parent == Players do
			task.wait(0.25)
		end
		pendingRevive[player] = nil
		awaitingRespawn[player] = nil
		if player.Parent ~= Players then
			return
		end
		-- Si un modo ya lo devolvió al mapa, no se toca
		if SafetyService.IsAlive(player.Character) then
			return
		end
		pcall(function()
			player:LoadCharacter()
		end)
	end)
end

-- Cortina de transición en la pantalla de estos jugadores (TransitionClient)
local function coverScreens(list: { Player }, text: string, sub: string?)
	for _, player in list do
		if player.Parent == Players then
			RoundRemote:FireClient(player, "Transition", { Action = "Cover", Text = text, Sub = sub, Hold = 20 })
		end
	end
end

local onParticipantDied: (player: Player, humanoid: Humanoid) -> ()

local function watchCharacter(player: Player, character: Model)
	local humanoid = character:WaitForChild("Humanoid", 10)
	if not humanoid or not humanoid:IsA("Humanoid") then
		return
	end
	-- Muerte o personaje borrado sin morir (caída al vacío): se trata una sola vez
	local handled = false
	local function onGone()
		if handled then
			return
		end
		handled = true
		if participants[player] and player:GetAttribute("Status") == "game" then
			onParticipantDied(player, humanoid)
		else
			loadCharacterLater(player, LOBBY_RESPAWN_TIME)
		end
	end
	humanoid.Died:Connect(onGone)
	character.AncestryChanged:Connect(function()
		if not character:IsDescendantOf(workspace) and player.Character == character then
			onGone()
		end
	end)
	local speed = roleSpeeds[player]
	if speed and speed ~= 1 then
		character:SetAttribute("RoleSpeedMultiplier", speed)
	end
end

-- Mientras está en el menú principal (antes de pulsar PLAY) el personaje no se puede mover.
-- Antes de congelarlo y antes de soltarlo se comprueba que esté de pie en el lobby: si
-- apareció en el aire (lejos del punto de aparición o sin suelo debajo), se le pone en
-- RoundSpawns > LobbySpawn. Así nunca se queda flotando ni cae al vacío al pulsar PLAY.
local MENU_SPAWN_RADIUS = 40 -- studs desde LobbySpawn que cuentan como "en el lobby"

local function standingInLobby(character: Model, root: BasePart, spawn: BasePart): boolean
	local offset = root.Position - spawn.Position
	if offset.Magnitude > MENU_SPAWN_RADIUS then
		return false
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { character }
	params.RespectCanCollide = true
	return workspace:Raycast(root.Position, Vector3.new(0, -8, 0), params) ~= nil
end

local function applyMenuFreeze(player: Player, pressedPlay: boolean?)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not character or not root then
		return
	end
	local spawns = workspace:FindFirstChild("RoundSpawns")
	local spawn = spawns and spawns:FindFirstChild("LobbySpawn")
	-- Solo en el menú o justo al pulsar PLAY: un personaje nuevo fuera del menú (revivir,
	-- reaparecer en el mapa) no se toca, o se le llevaría al lobby antes que al mapa
	local inMenu = player:GetAttribute("InMenu") == true
	local inLobby = (inMenu or pressedPlay == true) and PlayerManager:GetStatus(player) ~= "game"
	if inLobby and spawn and spawn:IsA("BasePart") and not standingInLobby(character, root, spawn) then
		warn(("[RoundModule] %s estaba fuera del lobby en el menú (%s): se le pone en LobbySpawn"):format(player.Name, tostring(root.Position)))
		root.AssemblyLinearVelocity = Vector3.zero
		PlayerManager:MoveCharacter(player, spawn.CFrame * CFrame.new(0, 3, 0))
	end
	root.Anchored = player:GetAttribute("InMenu") == true
end

local function registerPlayer(player: Player)
	-- Empieza en el menú principal (el cliente avisa con "Play")
	if player:GetAttribute("InMenu") == nil then
		player:SetAttribute("InMenu", true)
	end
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
	player:GetAttributeChangedSignal("InMenu"):Connect(function()
		applyMenuFreeze(player, player:GetAttribute("InMenu") == false)
	end)
	if player.Character then
		task.defer(applyMenuFreeze, player)
	end
	player.CharacterAdded:Connect(function(character)
		watchCharacter(player, character)
		task.defer(function()
			character:WaitForChild("HumanoidRootPart", 10)
			applyMenuFreeze(player)
		end)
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

getEligiblePlayers = function(): { Player }
	local result: { Player } = {}
	for _, player in Players:GetPlayers() do
		if PlayerManager:GetStatus(player) == "noplay" or player:GetAttribute("InMenu") == true or player:GetAttribute("InTutorial") == true then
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
	-- Todo anclado (una pieza suelta se caería al vacío) y el total de piezas para que los
	-- clientes sepan cuándo lo tienen entero
	local partCount = 0
	for _, descendant in loadedMap.model:GetDescendants() do
		if descendant:IsA("BasePart") then
			descendant.Anchored = true
			partCount += 1
		end
	end
	loadedMap.model:SetAttribute("PartCount", partCount)
	if workspace.StreamingEnabled then
		loadedMap.model.ModelStreamingMode = Enum.ModelStreamingMode.Persistent
	end
	local blindSpawn, survivorSpawn = getMapSpawns(loadedMap.model)
	if not blindSpawn or not survivorSpawn then
		MapManager.UnloadCurrentMap()
		return nil, nil, nil
	end
	SafetyService.SetMap(loadedMap.model)
	return loadedMap, blindSpawn, survivorSpawn
end

local function unloadCurrentMap()
	local map = MapManager.GetCurrentMap()
	if map then
		print(("Descargando mapa: %s"):format(map.name))
		MapManager.UnloadCurrentMap()
		SafetyService.SetMap(nil)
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
			humanoid.DisplayName = "Dummy (Studio)"
		end
		dummy:PivotTo(at)
		dummy.Parent = workspace
		RagdollService.Watch(dummy)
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
		-- Solo mientras dura la ronda: si ya acabó, returnToLobby le da personaje en el lobby
		-- at: dónde debe aparecer el personaje nuevo. Se coloca ahí en cuanto existe, antes
		-- de que los clientes lo vean (si no, se le veía un instante en el lobby)
		Respawn = function(player: Player, onCharacter: (character: Model) -> (), at: CFrame?)
			if player.Parent ~= Players or not participants[player] or status ~= "ingame" or currentContext ~= ctx then
				return
			end
			task.spawn(function()
				local placing: RBXScriptConnection? = nil
				if at then
					placing = player.CharacterAdded:Connect(function(newCharacter: Model)
						if placing then
							placing:Disconnect()
						end
						newCharacter:SetAttribute("TeleportedAt", workspace:GetServerTimeNow())
						newCharacter:PivotTo(at)
					end)
				end
				local ok = pcall(function()
					player:LoadCharacter()
				end)
				if placing then
					placing:Disconnect()
				end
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
				-- Si el modo falla al devolverlo al mapa, se queda en el lobby como eliminado
				local okMode, modeError = pcall(function()
					onCharacter(character)
				end)
				if not okMode then
					warn("[RoundModule] Error al reaparecer en el mapa: " .. tostring(modeError))
					pcall(function()
						eliminate(player)
					end)
				end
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

--------------------------------------------------------------------------------
-- Pantalla de muerte y revivir
--------------------------------------------------------------------------------
local function describeSource(source: string?): string?
	if not source then
		return nil
	end
	local weapon = (WeaponsConfig :: any)[source]
	if weapon and weapon.DisplayName then
		return weapon.DisplayName
	end
	local ability = AbilitiesConfig.Abilities[source]
	if ability then
		return ability.Name
	end
	return source
end

local function canRevive(player: Player): boolean
	local info = revivable[player]
	local modeId = workspace:GetAttribute("RoundMode")
	local modeInfo = if type(modeId) == "string" then ModesConfig.Get(modeId) else nil
	return info ~= nil
		and ShopConfig.Products[REVIVE_PRODUCT] ~= nil
		and not revived[player]
		and not (modeInfo and (modeInfo :: any).NoRevive == true)
		and status == "ingame"
		and currentContext == info.Ctx
		and participants[player] ~= nil
		and player.Parent == Players
		and os.clock() - info.At <= REVIVE_WINDOW
end

local function sendDeath(player: Player, humanoid: Humanoid, killer: Player?)
	local hit = DamageService.GetLastHit(humanoid)
	local character = humanoid.Parent
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local voidHeight = workspace:GetAttribute("VoidHeight")
	local fell = root == nil
		or not root:IsDescendantOf(workspace)
		or (type(voidHeight) == "number" and root:IsA("BasePart") and root.Position.Y < voidHeight + 8)
	local byOther = killer ~= nil and killer ~= player
	local product = ShopConfig.Products[REVIVE_PRODUCT]
	-- Caja del mapa: la cámara del muerto se coloca encima (DeathClient)
	local mapCenter: Vector3? = nil
	local mapSize: Vector3? = nil
	local ctx = currentContext
	if ctx and ctx.Map and ctx.Map.Parent then
		local cframe, size = ctx.Map:GetBoundingBox()
		mapCenter, mapSize = cframe.Position, size
	end
	RoundRemote:FireClient(player, "Death", {
		MapCenter = mapCenter,
		MapSize = mapSize,
		Cause = if byOther then "killed" elseif hit then "hit" elseif fell then "fell" else "eliminated",
		Killer = if byOther and killer then killer.UserId else nil,
		KillerName = if byOther and killer then killer.DisplayName else nil,
		Source = describeSource(hit and hit.Source),
		Duration = DEATH_SCREEN_TIME,
		CanRevive = canRevive(player),
		ReviveRobux = if product then product.Robux else 0,
	})
end

local function revive(player: Player): boolean
	local info = revivable[player]
	local ctx = currentContext
	if not info or not ctx or not canRevive(player) then
		return false
	end
	revivable[player] = nil
	revived[player] = true
	pendingRevive[player] = nil
	RoundStats.MarkRevived(player)
	ctx.SetRole(player, info.Role, info.Team, info.Speed)
	-- Aparece directamente en el mapa (sin pasar por el lobby)
	local kind = if info.Role == "blind" then "Blind" else "Survivor"
	local destination = ctx.SpawnFor(kind, random:NextInteger(1, 8))
	ctx.Respawn(player, function(_character: Model)
		ctx.Teleport(player, destination)
		if info.Weapon and info.Weapon ~= "" then
			ctx.GiveWeapon(player, info.Weapon)
		end
		RoundRemote:FireClient(player, "Revived", {})
	end, destination)
	return true
end

local function requestRevive(player: Player)
	if not canRevive(player) then
		RoundRemote:FireClient(player, "ReviveFailed", { Reason = "You can't revive anymore" })
		return
	end
	local ok, reason = ShopService.PromptProduct(player, REVIVE_PRODUCT)
	if ok then
		pendingRevive[player] = os.clock()
	else
		RoundRemote:FireClient(player, "ReviveFailed", { Reason = reason or "Couldn't open the purchase" })
	end
end

-- Cada paso va protegido: pase lo que pase, quien muere acaba reapareciendo (si no, se
-- quedaba en el limbo)
onParticipantDied = function(player: Player, humanoid: Humanoid)
	local killer: Player? = nil
	local okStats, statsError = pcall(function()
		killer = DamageService.GetKiller(humanoid)
		if killer and killer ~= player and participants[killer] then
			RoundStats.AddKill(killer)
		end
		PlayerManager:UpdateState(player, { alive = false })
	end)
	if not okStats then
		warn("[RoundModule] Error al registrar la muerte: " .. tostring(statsError))
	end
	local mode, ctx = currentMode, currentContext
	local handled = false
	if mode and ctx and mode.OnKilled and status == "ingame" then
		local ok, result = pcall(mode.OnKilled, ctx, killer, player)
		if not ok then
			warn("[RoundModule] Error en OnKilled: " .. tostring(result))
		end
		handled = ok and result == true
	end
	if not handled then
		-- En plena ronda: se recuerda cómo estaba por si revive y se le enseña la repetición
		local inRound = status == "ingame" and ctx ~= nil
		local role = player:GetAttribute("Role")
		local team = player:GetAttribute("Team")
		if inRound and type(role) == "string" and type(team) == "string" then
			revivable[player] = {
				Role = role,
				Team = team,
				Speed = roleSpeeds[player],
				Weapon = PlayerManager:GetWeapon(player),
				Ctx = ctx,
				At = os.clock(),
			}
		end
		local ok, err = pcall(function()
			eliminate(player)
		end)
		if not ok then
			warn("[RoundModule] Error al eliminar: " .. tostring(err))
		end
		-- ¿Pantalla de muerte con la cámara sobre el mapa? (RoundConfig: DEATH_CAM_ENABLED,
		-- DEATH_CAM_SKIP_LAST_DEATHS, STUDIO_SOLO_DEATH_CAM). Los últimos en morir no la ven:
		-- la ronda está a punto de acabar y van directos a la pantalla del ganador.
		local showDeathCam = false
		if inRound and GameConfig:GetConfig("DEATH_CAM_ENABLED") ~= false then
			if soloRound and RunService:IsStudio() and GameConfig:GetConfig("STUDIO_SOLO_DEATH_CAM") == true then
				showDeathCam = true
				soloDeathCamUntil = os.clock() + LAST_DEATH_GRACE + DEATH_SCREEN_TIME
			elseif not soloRound and ctx then
				local skipLast = GameConfig:GetConfig("DEATH_CAM_SKIP_LAST_DEATHS")
				local remaining = #ctx.Alive(nil)
				showDeathCam = remaining > (if type(skipLast) == "number" then skipLast else 2)
			end
		end
		if inRound and showDeathCam then
			-- La pantalla de muerte (repetición) espera un instante: si esta muerte cierra
			-- la ronda (eras el último), no se manda y vas directo a la cinemática
			task.delay(LAST_DEATH_GRACE, function()
				if status ~= "ingame" or roundEnding or currentContext ~= ctx then
					return
				end
				local okDeath, deathError = pcall(sendDeath, player, humanoid, killer)
				if not okDeath then
					warn("[RoundModule] Error en la pantalla de muerte: " .. tostring(deathError))
				end
			end)
			loadCharacterLater(player, DEATH_SCREEN_TIME)
		else
			loadCharacterLater(player, ELIMINATED_RESPAWN_TIME)
		end
	end
end

-- Botón "Ir al lobby": abandona la partida (cuenta como eliminado y no puede ganar)
local function leaveMatch(player: Player)
	if not participants[player] or player:GetAttribute("Status") ~= "game" then
		return
	end
	if status ~= "loading" and status ~= "ingame" then
		return
	end
	quitters[player] = true
	-- Quien abandona no ve la cinemática ni la tabla de los ganadores
	CorrectionService.Exclude(player, "Cutscene")
	RoundStats.MarkQuit(player)
	PlayerManager:SetFrozen(player, false)
	eliminate(player)
	task.spawn(function()
		pcall(function()
			player:LoadCharacter()
		end)
	end)
end

-- SafetyService: cayó al vacío. En los modos con Rescue (morir no importa) vuelve al
-- mapa sin morir, con su mismo papel; devuelve true si lo rescató
local function onVoid(player: Player): boolean
	local ctx, mode = currentContext, currentMode
	if status ~= "ingame" or not ctx or not mode or not (mode :: any).Rescue or not participants[player] then
		return false
	end
	local ok, destination = pcall((mode :: any).Rescue, ctx, player)
	if not ok or typeof(destination) ~= "CFrame" then
		return false
	end
	ctx.Teleport(player, destination)
	local character = player.Character
	if character then
		-- El cliente frena la caída al ver este atributo (SafetyClient)
		character:SetAttribute("RescuedAt", workspace:GetServerTimeNow())
	end
	ctx.Announce({ player }, "You fell! Back into the game", "IconArrow")
	return true
end

-- SafetyService: lleva demasiado tiempo sin personaje vivo
local function onLimbo(player: Player)
	if player.Parent ~= Players then
		return
	end
	-- Está esperando a propósito (pantalla de muerte o compra de revivir): no es un limbo
	local hold = awaitingRespawn[player]
	if hold and os.clock() < hold then
		return
	end
	if participants[player] and player:GetAttribute("Status") == "game" then
		local ok, err = pcall(function()
			eliminate(player)
		end)
		if not ok then
			warn("[RoundModule] Error al eliminar (limbo): " .. tostring(err))
		end
	end
	pcall(function()
		player:LoadCharacter()
	end)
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
	table.clear(quitters)
	table.clear(readyPlayers)
	table.clear(revivable)
	table.clear(revived)
	CorrectionService.ClearExclusions("Cutscene")
	soloRound = false
end

--------------------------------------------------------------------------------
-- Temporizador
--------------------------------------------------------------------------------
local skipRequested = false -- RoundSystem:SkipPhase (comando de admin)
local nextModeOverride: string? = nil -- RoundSystem:SetNextMode
local nextMapOverride: string? = nil -- RoundSystem:SetNextMap (comando choosemap)

local function countdown(duration: number, cancel: (() -> boolean)?): boolean
	skipRequested = false
	local deadline = os.clock() + duration
	-- Para el reloj de los clientes: da una vuelta entera en "duration" segundos
	workspace:SetAttribute("PhaseDuration", duration)
	workspace:SetAttribute("PhaseEndsAt", workspace:GetServerTimeNow() + duration)
	while true do
		if cancel and cancel() then
			time = 0
			publish()
			return false
		end
		if skipRequested then
			skipRequested = false
			deadline = os.clock()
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
	if nextModeOverride and ModesConfig.Modes[nextModeOverride] then
		local chosen = nextModeOverride
		nextModeOverride = nil
		return chosen
	end
	local forced = GameConfig:GetConfig("FORCE_MODE")
	if RunService:IsStudio() and type(forced) == "string" and ModesConfig.Modes[forced] then
		return forced
	end
	setStatus("modevote")
	local voteTime = getDuration("MODE_VOTE_TIME", ModesConfig.VoteTime)
	local options = ModeVoteService.Start(#list, voteTime, soloRound or isSoloTestEnabled())
	countdown(voteTime, nil)
	local winner = ModeVoteService.Stop()
	-- Un momento para ver la carta ganadora antes de la cortina de transición
	task.wait(1.4)
	return winner or options[1] or "Classic"
end

local function playRound(modeId: string, map: Model, list: { Player }, blindSpawn: BasePart, survivorSpawn: BasePart)
	local mode = GameModes.Get(modeId)
	if not mode then
		warn(("[RoundModule] Modo desconocido: %s"):format(modeId))
		return
	end
	table.clear(participants)
	table.clear(quitters)
	table.clear(readyPlayers)
	table.clear(revivable)
	table.clear(revived)
	soloRound = isSoloTestEnabled() and #list == 1
	for _, player in list do
		participants[player] = { Connections = {} }
	end
	workspace:SetAttribute("RoundMode", modeId)
	RoundStats.Begin(modeId)
	local ctx = buildContext(modeId, map, list, blindSpawn, survivorSpawn)
	currentMode = mode
	currentContext = ctx

	-- 1. Carga: todos congelados en el mapa (nadie hace daño ni se cae) hasta que sus
	--    clientes confirman que tienen el mapa entero
	DamageService.SetRule(function(): string
		return "none"
	end)
	PlayerManager:SetBlindVision(false)
	-- La cortina tapa la pantalla antes de llevarlos al mapa; la quita la pantalla de carga
	local modeInfo = ModesConfig.Get(modeId)
	coverScreens(list, "GET READY!", if modeInfo then modeInfo.Name else nil)
	task.wait(TRANSITION_TIME)
	setStatus("loading", { Mode = modeId })
	for _, player in list do
		PlayerManager:SetFrozen(player, true)
	end
	local okSetup, setupError = pcall(function()
		mode.Setup(ctx)
	end)
	if not okSetup then
		warn("[RoundModule] Error al preparar el modo: " .. tostring(setupError))
	end
	for _, player in list do
		PlayerManager:SetFrozen(player, true)
		if player.Parent == Players then
			RoundRemote:FireClient(player, "MatchLoading", {
				Map = map.Name,
				Parts = map:GetAttribute("PartCount"),
				Mode = modeId,
			})
		end
	end
	local loadingStarted = os.clock()
	countdown(getDuration("MATCH_LOADING_TIMEOUT", 15), function(): boolean
		if os.clock() - loadingStarted < MIN_LOADING_TIME then
			return false
		end
		for _, player in list do
			if player.Parent == Players and participants[player] and player:GetAttribute("Status") == "game" and not readyPlayers[player] then
				return false
			end
		end
		return true
	end)
	for _, player in list do
		PlayerManager:SetFrozen(player, false)
	end

	-- 2. Ronda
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
	if soloRound and list[1] then
		spawnStudioDummy(ctx.SpawnFor("Survivor", 3) * CFrame.new(0, 0, -8))
	end
	CutsceneService.Snapshot(list)
	CoinService.SpawnForRound(map, #list)

	PlayerManager:SetBlindVision(true)
	RoundStats.StartClock()
	roundEnding = false
	setStatus("ingame", { Mode = modeId })
	local detected: GameModes.Result? = nil
	countdown(getDuration("ROUND_TIME", 180), function(): boolean
		if soloRound then
			return #ctx.Alive(nil) == 0 and os.clock() >= soloDeathCamUntil
		end
		local ok, result = pcall(mode.CheckWinner, ctx)
		if ok and result then
			detected = result
			return true
		end
		return false
	end)
	roundEnding = true
	local result: GameModes.Result
	if detected then
		result = detected
	else
		local ok, timeUp = pcall(mode.OnTimeUp, ctx)
		result = if ok and timeUp then timeUp else { Winners = {}, Title = "ROUND OVER", Draw = true }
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
	-- Quien se fue al lobby con el botón no gana
	local winners: { Player } = {}
	for _, player in result.Winners do
		if player.Parent == Players and not quitters[player] then
			table.insert(winners, player)
		end
	end
	-- Fuera la oscuridad del ciego: tiene que ver su cinemática y la tabla
	PlayerManager:SetBlindVision(false)
	local summaries = RoundStats.Finish(winners, result.Draw == true)
	-- Logros de fin de ronda (ganar, sin golpes, ruido máximo...)
	local NoiseMeterService = require(Modules.NoiseMeterService)
	require(Modules.BadgeAwardService).OnRoundEnd(winners, summaries, NoiseMeterService.GetPeak)
	NoiseMeterService.ResetPeaks()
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
		-- Todos los que jugaban la ronda, también los que ya murieron y están viendo su
		-- repetición (DeathClient la corta al llegar esto); no quien la abandonó
		if not CorrectionService.IsExcluded(player, "Cutscene") then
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
	-- Quien sigue en el mapa vuelve al lobby con la pantalla tapada (se destapa al tener el
	-- personaje nuevo; por si acaso, el servidor la destapa después)
	local goingBack: { Player } = {}
	for player in participants do
		if player.Parent == Players and player:GetAttribute("Status") == "game" then
			table.insert(goingBack, player)
		end
	end
	coverScreens(goingBack, "BACK TO THE LOBBY", nil)
	if #goingBack > 0 then
		task.wait(TRANSITION_TIME)
	end
	returnToLobby()
	task.delay(2.5, function()
		for _, player in goingBack do
			if player.Parent == Players then
				RoundRemote:FireClient(player, "Transition", { Action = "Reveal" })
			end
		end
	end)
	DamageService.SetRule(nil)
	PlayerManager:SetBlindVision(true)
end

--------------------------------------------------------------------------------
-- API pública
--------------------------------------------------------------------------------
function RoundSystem:GetStatus(): GameState.GameState
	return status
end

-- Termina ya la cuenta atrás de la fase actual (descanso, votaciones...)
function RoundSystem:SkipPhase()
	skipRequested = true
end

-- El próximo modo será este, sin votar (nil = votación normal)
function RoundSystem:SetNextMode(modeId: string?)
	nextModeOverride = modeId
end

-- Mapa de la siguiente ronda (nombre de un modelo de ServerStorage.Maps); false si no existe
function RoundSystem:SetNextMap(mapName: string?): boolean
	if mapName and not MapsFolder:FindFirstChild(mapName) then
		return false
	end
	nextMapOverride = mapName
	return true
end

function RoundSystem:GetMapNames(): { string }
	local names = {}
	for _, instance in MapsFolder:GetChildren() do
		if instance:IsA("Model") then
			table.insert(names, instance.Name)
		end
	end
	table.sort(names)
	return names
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
	CorrectionService.Start({ VotationManager = Votation, ModeVoteService = ModeVoteService })
	-- Compra "Revive": si ya no se puede (acabó la ronda), monedas a cambio
	ShopService.RegisterProductHandler(REVIVE_PRODUCT, function(player: Player): boolean
		if revive(player) then
			return true
		end
		local product = ShopConfig.Products[REVIVE_PRODUCT]
		local coins = (if product then product.Robux else 25) * 10
		DataService.AddCoins(player, coins)
		DataService.Notify(player, "Toast", { Text = ("The round ended: +%d coins instead"):format(coins), Icon = "IconCoin" })
		return true
	end)

	-- Cerró la ventana de compra sin comprar: ya puede volver al lobby
	game:GetService("MarketplaceService").PromptProductPurchaseFinished:Connect(function(userId: number, _productId: number, purchased: boolean)
		local player = Players:GetPlayerByUserId(userId)
		if player and not purchased then
			pendingRevive[player] = nil
		end
	end)
	Players.PlayerRemoving:Connect(function(player: Player)
		pendingRevive[player] = nil
		awaitingRespawn[player] = nil
	end)
	RoundGuiRemote.OnServerEvent:Connect(function(player: Player)
		LoadRoundGui(player)
	end)
	RoundRemote.OnServerEvent:Connect(function(player: Player, action: unknown)
		if action == "Play" then
			player:SetAttribute("InMenu", false)
		elseif action == "LeaveMatch" then
			leaveMatch(player)
		elseif action == "MatchReady" then
			if status == "loading" and participants[player] then
				readyPlayers[player] = true
			end
		elseif action == "Stuck" then
			SafetyService.ReportStuck(player)
		elseif action == "Revive" then
			requestRevive(player)
		end
	end)
	Players.PlayerAdded:Connect(registerPlayer)
	Players.PlayerRemoving:Connect(function(player: Player)
		participants[player] = nil
		quitters[player] = nil
		readyPlayers[player] = nil
		revivable[player] = nil
		revived[player] = nil
		roleSpeeds[player] = nil
		PlayerManager:RemovePlayer(player)
	end)
	SafetyService.Start({ OnLimbo = onLimbo, OnVoid = onVoid })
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
				workspace:SetAttribute("EligiblePlayers", #getEligiblePlayers())
				task.wait(0.5)
			end

			-- 1. Descanso en el lobby
			setStatus("intermission")
			local rested = countdown(getDuration("INTERMISSION_TIME", 60), function(): boolean
				return #getEligiblePlayers() < getMinPlayers()
			end)
			if not rested or #getEligiblePlayers() < getMinPlayers() then
				continue
			end

			-- 2. Votación del mapa (plataformas)
			setStatus("mapvote")
			local voteOptions = getVoteOptions()
			Votation.Stop()
			if voteOptions then
				Votation.Start(voteOptions)
			end
			local completed = countdown(getDuration("MAP_VOTE_TIME", 20), function(): boolean
				return #getEligiblePlayers() < getMinPlayers()
			end)
			if not completed or #getEligiblePlayers() < getMinPlayers() then
				Votation.Stop()
				continue
			end
			local selectedMap: MapInstance? = nil
			-- Un admin eligió el mapa (choosemap): manda sobre la votación
			local forcedMap = nextMapOverride and MapsFolder:FindFirstChild(nextMapOverride)
			nextMapOverride = nil
			if forcedMap and forcedMap:IsA("Model") then
				Votation.Stop()
				selectedMap = { name = forcedMap.Name, model = forcedMap }
			elseif voteOptions then
				selectedMap = Votation.GetWinner() or getRandomOption(voteOptions)
				Votation.Stop()
			else
				selectedMap = MapManager.GetMap()
			end

			-- 3. Votación del modo (pantalla)
			local list = getEligiblePlayers()
			soloRound = isSoloTestEnabled() and #list == 1
			local modeId = chooseMode(list)

			-- 4. Mapa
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

			-- 5. Ronda
			local roundList = list
			local ok, err = pcall(function()
				playRound(modeId, loadedMap.model, roundList, blindSpawn, survivorSpawn)
			end)
			if not ok then
				warn("[RoundModule] Error en la ronda: " .. tostring(err))
				currentMode = nil
				currentContext = nil
				DamageService.SetRule(nil)
				PlayerManager:SetBlindVision(true)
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
