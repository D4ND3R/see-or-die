
--!strict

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

local MapsFolder = ServerStorage:WaitForChild("Maps")

assert(RunService:IsServer(), "RoundModule solo funciona en el servidor")

local Remotes = ReplicatedStorage.Shared.Remotes
local RoundGuiRemote = Remotes.RoundGuiRemote

type Winner = "blind" | "survivor" | "draw"
type Participant = {
	character: Model,
	humanoid: Humanoid,
}

type MapInstance = MapManager.MapInstance

local DEFAULT_MIN_PLAYERS = 2

-- Posición a la que se moverá el pivote de cada mapa.
local MAP_POSITION = CFrame.new(0, 0, 0)

local time = 0
local status: GameState.GameState = "waiting"
local winner: Winner? = nil
local started = false
local random = Random.new()
local soloRound = false -- ronda de prueba en Studio con un único jugador
local studioDummy: Model? = nil

local participants: { [Player]: Participant } = {}
local RoundSystem = {}

--==================================================
-- CONFIGURACIÓN
--==================================================

local function getDuration(key: string, default: number): number
	local value = GameConfig:GetConfig(key)

	if typeof(value) == "number" and value >= 0 and value < math.huge then
		return math.floor(value)
	end

	return default
end

-- En Studio, con STUDIO_SOLO_TEST, se puede jugar una ronda en solitario para probar.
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

--==================================================
-- GUI Y ESTADO DE LA RONDA
--==================================================

local function LoadRoundGui(player: Player?)
	if player then
		RoundGuiRemote:FireClient(player, status, time, winner)
	else
		RoundGuiRemote:FireAllClients(status, time, winner)
	end
end

local lastStatus: GameState.GameState? = nil
local lastTime: number? = nil
local lastWinner: Winner? = nil

local function publish()
	workspace:SetAttribute("RoundStatus", status)
	workspace:SetAttribute("RoundTime", time)
	workspace:SetAttribute("RoundWinner", winner or "")
	workspace:SetAttribute("MinPlayers", getMinPlayers())

	if lastStatus == status
		and lastTime == time
		and lastWinner == winner then
		return
	end

	lastStatus = status
	lastTime = time
	lastWinner = winner

	LoadRoundGui(nil)
end

local function setStatus(value: GameState.GameState)
	status = value
	time = 0
	publish()
end

--==================================================
-- JUGADORES
--==================================================

local function getLivingCharacter(
	player: Player
): (Model?, Humanoid?, BasePart?)
	local character = player.Character

	if not character or not character:IsDescendantOf(workspace) then
		return nil, nil, nil
	end

	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local root = character:FindFirstChild("HumanoidRootPart")

	if not humanoid or humanoid.Health <= 0 then
		return nil, nil, nil
	end

	if not root or not root:IsA("BasePart") then
		return nil, nil, nil
	end

	return character, humanoid, root
end

local function registerPlayer(player: Player)
	if PlayerManager:IsPlaying(player) ~= nil then
		return
	end

	PlayerManager:AddPlayer(player, {
		player = player,
		playing = false,
		role = "na",
		weapon = "",
		alive = false,
		status = "lobby",
	})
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

--==================================================
-- GANADOR
--==================================================

local function getWinner(): Winner?
	local blindAlive = 0
	local survivorsAlive = 0

	for player, participant in participants do
		if player.Parent ~= Players then
			continue
		end

		local valid =
			PlayerManager:IsPlaying(player) == true
			and PlayerManager:IsAlive(player) == true
			and PlayerManager:GetStatus(player) == "game"
			and player.Character == participant.character
			and participant.character:IsDescendantOf(workspace)
			and participant.humanoid.Health > 0

		if not valid then
			local optedOut = PlayerManager:GetStatus(player) == "noplay"

			-- Fuera de la partida (muerto o desconectado): sin armas
			WeaponService.StripAll(player)
			PlayerManager:UpdateState(player, {
				playing = false,
				alive = false,
				status = if optedOut then "noplay" else "spectator",
			})

			continue
		end

		local role = PlayerManager:GetRole(player)

		if role == "blind" then
			blindAlive += 1
		elseif role == "survivor" then
			survivorsAlive += 1
		end
	end

	if blindAlive == 0 and survivorsAlive == 0 then
		return "draw"
	elseif soloRound then
		-- Prueba en solitario: la ronda dura hasta que se acaba el tiempo o mueres
		return nil
	elseif blindAlive == 0 then
		return "survivor"
	elseif survivorsAlive == 0 then
		return "blind"
	end

	return nil
end

--==================================================
-- TEMPORIZADOR
--==================================================

local function countdown(
	duration: number,
	cancel: (() -> boolean)?
): boolean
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

--==================================================
-- MAPAS
--==================================================

-- Obtiene los spawns del CLON que se encuentra en Workspace.
local function getMapSpawns(
	mapModel: Model
): (BasePart?, BasePart?)
	local spawns = mapModel:FindFirstChild("RoundSpawns")

	if not spawns or not spawns:IsA("Folder") then
		warn(
			("El mapa %s no tiene una carpeta RoundSpawns")
				:format(mapModel.Name)
		)

		return nil, nil
	end

	local blindSpawn = spawns:FindFirstChild("Blind")
	local survivorSpawn = spawns:FindFirstChild("Survivors")

	if not blindSpawn or not blindSpawn:IsA("BasePart") then
		warn(
			("El mapa %s no tiene un spawn Blind válido")
				:format(mapModel.Name)
		)

		return nil, nil
	end

	if not survivorSpawn or not survivorSpawn:IsA("BasePart") then
		warn(
			("El mapa %s no tiene un spawn Survivors válido")
				:format(mapModel.Name)
		)

		return nil, nil
	end

	return blindSpawn, survivorSpawn
end

-- Selecciona tres mapas distintos para mostrar en MapChoose.
-- Se leen los modelos originales de ServerStorage.Maps; MapManager
-- seguirá siendo responsable de clonar/cargar el mapa elegido.
type MapVoteOptions = {
	A: MapInstance,
	B: MapInstance,
	C: MapInstance,
}

local function getVoteOptions(): MapVoteOptions?
	local available: { MapInstance } = {}

	for _, instance in MapsFolder:GetChildren() do
		if instance:IsA("Model") then
			table.insert(available, {
				name = instance.Name,
				model = instance,
			})
		end
	end

	if #available < 3 then
		warn(("Se necesitan al menos 3 modelos en ServerStorage.Maps para votar; hay %d."):format(#available))
		return nil
	end

	-- Barajar para que las opciones y su orden cambien en cada ronda.
	for index = #available, 2, -1 do
		local swapIndex = random:NextInteger(1, index)
		available[index], available[swapIndex] = available[swapIndex], available[index]
	end

	return {
		A = available[1],
		B = available[2],
		C = available[3],
	}
end

local function getRandomOption(options: MapVoteOptions): MapInstance
	local index = random:NextInteger(1, 3)

	if index == 1 then
		return options.A
	elseif index == 2 then
		return options.B
	end

	return options.C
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

	if not map then
		return
	end

	print(("Descargando mapa: %s"):format(map.name))
	MapManager.UnloadCurrentMap()
end

--==================================================
-- PRUEBAS EN STUDIO
--==================================================

-- Muñeco R6 para probar las armas en una ronda en solitario (solo Studio).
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

--==================================================
-- PREPARAR RONDA
--==================================================

local function giveWeapon(player: Player, role: GameState.Role)
	local weapons = GameConfig:GetConfig("WEAPON_BY_ROLE")
	local weaponName = if type(weapons) == "table" then weapons[role] else nil
	if type(weaponName) == "string" and WeaponService.Give(player, weaponName) then
		PlayerManager:UpdateState(player, { weapon = weaponName })
	end
end

local function prepareRound(
	list: { Player },
	blindSpawn: BasePart,
	survivorSpawn: BasePart
)
	table.clear(participants)
	soloRound = isSoloTestEnabled() and #list == 1

	local blind = list[random:NextInteger(1, #list)]
	local survivorIndex = 0

	for _, player in list do
		local character, humanoid, root = getLivingCharacter(player)

		if not character or not humanoid or not root then
			continue
		end

		-- Asignar roles.
		local role: GameState.Role =
			if player == blind then "blind" else "survivor"

		if soloRound then
			role = if GameConfig:GetConfig("STUDIO_SOLO_ROLE") == "survivor" then "survivor" else "blind"
		end

		participants[player] = {
			character = character,
			humanoid = humanoid,
		}

		PlayerManager:UpdateState(player, {
			playing = true,
			alive = true,
			role = role,
			weapon = "",
			root = root,
			humanoid = humanoid,
			status = "game",
		})

		giveWeapon(player, role)

		-- Determinar la ubicación según el rol.
		local destination: CFrame

		if role == "blind" then
			destination = blindSpawn.CFrame * CFrame.new(0, 3, 0)
		else
			destination = survivorSpawn.CFrame * CFrame.new(
				(survivorIndex % 4) * 4,
				3,
				math.floor(survivorIndex / 4) * 4
			)

			survivorIndex += 1
		end

		PlayerManager:Teleport({ player }, destination)

		if soloRound then
			spawnStudioDummy(destination * CFrame.new(0, 0, -8))
		end
	end
end

--==================================================
-- REGRESAR AL LOBBY
--==================================================

local function returnToLobby(lobbySpawn: BasePart)
	removeStudioDummy()

	for player in participants do
		if player.Parent ~= Players then
			continue
		end

		local character, humanoid = getLivingCharacter(player)
		local optedOut = PlayerManager:GetStatus(player) == "noplay"

		WeaponService.StripAll(player)
		PlayerManager:UpdateState(player, {
			playing = false,
			alive = humanoid ~= nil,
			role = "na",
			weapon = "",
			status = if optedOut then "noplay" else "lobby",
		})

		if character then
			PlayerManager:MoveCharacter(player, lobbySpawn.CFrame * CFrame.new(0, 3, 0))
		end
	end

	table.clear(participants)
	soloRound = false
end

--==================================================
-- API PÚBLICA
--==================================================

function RoundSystem:GetStatus(): GameState.GameState
	return status
end

function RoundSystem:GetTime(): number
	return time
end

--==================================================
-- INICIAR SISTEMA
--==================================================

function RoundSystem:Start()
	if started then
		return
	end

	started = true

	-- El cliente puede solicitar el estado actual de la GUI.
	RoundGuiRemote.OnServerEvent:Connect(function(player: Player)
		LoadRoundGui(player)
	end)

	Players.PlayerAdded:Connect(registerPlayer)

	Players.PlayerRemoving:Connect(function(player: Player)
		PlayerManager:RemovePlayer(player)
	end)

	for _, player in Players:GetPlayers() do
		registerPlayer(player)
	end

	publish()

	-- El lobby es independiente de los mapas de las rondas.
	local globalSpawns = workspace:WaitForChild("RoundSpawns")
	local lobbySpawnInstance = globalSpawns:WaitForChild("LobbySpawn")

	assert(
		lobbySpawnInstance:IsA("BasePart"),
		"Workspace.RoundSpawns.LobbySpawn debe ser un Part"
	)

	local lobbySpawn = lobbySpawnInstance :: BasePart

	task.spawn(function()
		while true do
			winner = nil
			setStatus("waiting")

			-- 1. Esperar suficientes jugadores.
			while #getEligiblePlayers() < getMinPlayers() do
				task.wait(0.5)
			end

			-- 2. Intermisión y votación de mapas.
			setStatus("intermission")

			local voteOptions = getVoteOptions()
			local selectedMap: MapInstance? = nil

			-- Garantizar que no quede una votación anterior activa.
			Votation.Stop()

			if voteOptions then
				Votation.Start(voteOptions)
			end

			local completed = countdown(
				getDuration("INTERMISSION_TIME", 15),
				function(): boolean
					return #getEligiblePlayers() < getMinPlayers()
				end
			)

			if not completed then
				Votation.Stop()
				continue
			end

			local list = getEligiblePlayers()

			if #list < getMinPlayers() then
				Votation.Stop()
				continue
			end

			-- Elegir el ganador antes de detener la votación.
			if voteOptions then
				selectedMap = Votation.GetWinner()
				Votation.Stop()

				-- Si nadie votó, se elige uno de los tres al azar
				if not selectedMap then
					selectedMap = getRandomOption(voteOptions)
				end
			else
				-- Compatibilidad: si hay menos de 3 mapas, no se puede votar.
				selectedMap = MapManager.GetMap()
			end

			-- 3. Cargar el mapa seleccionado por la votación.
			local loadedMap, blindSpawn, survivorSpawn = loadMap(selectedMap)

			if not loadedMap or not blindSpawn or not survivorSpawn then
				-- No se inicia una ronda con un mapa inválido.
				task.wait(1)
				continue
			end

			-- 4. Verificar que todavía haya jugadores.
			list = getEligiblePlayers()

			if #list < getMinPlayers() then
				unloadCurrentMap()
				continue
			end

			-- 5. Asignar roles y teletransportar jugadores.
			prepareRound(list, blindSpawn, survivorSpawn)

			-- 6. Comenzar la ronda.
			setStatus("ingame")

			local detectedWinner: Winner? = nil

			countdown(
				getDuration("ROUND_TIME", 180),
				function(): boolean
					detectedWinner = getWinner()
					return detectedWinner ~= nil
				end
			)

			-- Si se termina el tiempo, se aplica el resultado original.
			winner = detectedWinner or getWinner() or "survivor"

			-- 7. Mostrar el ganador.
			setStatus("gameover")

			countdown(getDuration("WINNING_TIME", 5), nil)

			-- 8. Regresar jugadores y descargar el mapa.
			returnToLobby(lobbySpawn)
			unloadCurrentMap()
		end
	end)
end

return RoundSystem
