--!strict
--[[
	SafetyService
	Tipo: ModuleScript (servidor)
	Ruta: ServerScriptService > Server > Modules > SafetyService

	Red de seguridad para que nadie se quede "en el limbo":

	  · Vacío: quien cae por debajo del mapa (o del lobby, fuera del mapa) muere al momento,
    salvo que OnVoid lo rescate (modos donde morir no importa: Tag, Rey, Infección vuelven
    a ponerlo en el mapa sin matarlo).
	    Se mira en cada frame (cayendo se recorren cientos de studs entre dos comprobaciones)
	    y la altura de muerte nunca baja de MIN_KILL_HEIGHT, muy por encima de
	    FallenPartsDestroyHeight, para que Roblox no llegue a borrar las piezas antes de que
	    salte Humanoid.Died.
	  · Personaje roto: con vida pero sin HumanoidRootPart (se le borraron las piezas) durante
	    BROKEN_TIME → muere, y RoundModule lo trata como cualquier muerte.
	  · Limbo: si un jugador lleva LIMBO_TIME segundos sin personaje vivo en el Workspace
	    (muerto sin reaparecer, borrado sin morir, falló la carga...), se llama a OnLimbo
	    para que RoundModule lo elimine de la ronda si jugaba y le dé un personaje nuevo.
	  · Aviso del cliente (ReportStuck): la física del personaje la lleva su cliente; si en
	    su pantalla se cayó o perdió las piezas pero aquí sigue "vivo" en el aire, el
	    cliente avisa y el personaje muere también en el servidor.

	RoundModule llama a SetMap con el mapa cargado (y con nil al descargarlo).
	Atributo de Workspace "VoidHeight": por debajo de esa altura es vacío en cualquier
	sitio (lo usa el cliente para su aviso).

	  SafetyService.IsAlive(character)   personaje en el Workspace, con raíz y vivo de verdad
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

assert(RunService:IsServer(), "SafetyService solo funciona en el servidor")

local LIMBO_INTERVAL = 0.25
local FALL_MARGIN = 40 -- studs por debajo de la pieza más baja del mapa o del lobby
local EDGE_MARGIN = 12 -- la planta del mapa se agranda un poco: al borde aún cuenta su suelo
local LIMBO_TIME = 6
local BROKEN_TIME = 1
local REPORT_COOLDOWN = 2
local DESTROY_HEIGHT = -2000
local MIN_KILL_HEIGHT = DESTROY_HEIGHT + 1000
local LOBBY_CONTAINERS = { "Lobby", "MapChoose", "WinnerStage" }

type Callbacks = {
	OnLimbo: (player: Player) -> (),
	-- Cayó al vacío: true si lo rescató (lo devolvió al mapa) y no hay que matarlo
	OnVoid: ((player: Player) -> boolean)?,
}

local SafetyService = {}

local lobbyFloor: number? = nil
local mapBox: { Center: Vector3, Half: Vector3 }? = nil
local missingSince: { [Player]: number } = {}
local brokenSince: { [Player]: number } = {}
local lastReport: { [Player]: number } = {}
local lastRescue: { [Player]: number } = {}
local callbacksRef: Callbacks? = nil
local started = false
local RESCUE_COOLDOWN = 1

-- Parte más baja de un modelo o carpeta (nil si no tiene piezas)
local function lowestPoint(container: Instance): number?
	if container:IsA("Model") then
		local cframe, size = container:GetBoundingBox()
		return cframe.Position.Y - size.Y / 2
	end
	local lowest: number? = nil
	for _, item in container:GetDescendants() do
		if item:IsA("BasePart") then
			local cframe, size = item.CFrame, item.Size
			local halfY = (math.abs(cframe.RightVector.Y) * size.X + math.abs(cframe.UpVector.Y) * size.Y + math.abs(cframe.LookVector.Y) * size.Z) / 2
			local bottom = cframe.Position.Y - halfY
			if not lowest or bottom < lowest then
				lowest = bottom
			end
		end
	end
	return lowest
end

-- Suelo del lobby: lo más bajo del lobby, las plataformas de votación, el escenario de
-- ganadores y el punto de aparición
local function computeLobbyFloor(): number?
	local lowest: number? = nil
	local function consider(value: number?)
		if value and (not lowest or value < lowest) then
			lowest = value
		end
	end
	for _, name in LOBBY_CONTAINERS do
		local container = workspace:FindFirstChild(name)
		if container then
			consider(lowestPoint(container))
		end
	end
	local spawns = workspace:FindFirstChild("RoundSpawns")
	local lobbySpawn = spawns and spawns:FindFirstChild("LobbySpawn")
	if lobbySpawn and lobbySpawn:IsA("BasePart") then
		consider(lobbySpawn.Position.Y - 10)
	end
	return lowest
end

local function mapFloor(): number?
	local box = mapBox
	return if box then box.Center.Y - box.Half.Y else nil
end

-- Dentro de la planta del mapa cuenta el suelo del mapa; fuera, el del lobby
local function killHeight(position: Vector3): number
	local box = mapBox
	local floor: number?
	if box and math.abs(position.X - box.Center.X) <= box.Half.X + EDGE_MARGIN and math.abs(position.Z - box.Center.Z) <= box.Half.Z + EDGE_MARGIN then
		floor = mapFloor()
	else
		floor = lobbyFloor
	end
	return math.max(if floor then floor - FALL_MARGIN else MIN_KILL_HEIGHT, MIN_KILL_HEIGHT)
end

-- Por debajo de esto es vacío en cualquier sitio
local function publishVoidHeight()
	local lowest = lobbyFloor
	local map = mapFloor()
	if map and (not lowest or map < lowest) then
		lowest = map
	end
	workspace:SetAttribute("VoidHeight", math.max(if lowest then lowest - FALL_MARGIN else MIN_KILL_HEIGHT, MIN_KILL_HEIGHT))
end

-- Mapa cargado (nil al descargarlo)
function SafetyService.SetMap(model: Model?)
	if model then
		local cframe, size = model:GetBoundingBox()
		mapBox = { Center = cframe.Position, Half = size / 2 }
	else
		mapBox = nil
	end
	publishVoidHeight()
end

function SafetyService.IsAlive(character: Model?): boolean
	if not character or not character:IsDescendantOf(workspace) then
		return false
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local root = character:FindFirstChild("HumanoidRootPart")
	return humanoid ~= nil
		and humanoid.Health > 0
		and humanoid:GetState() ~= Enum.HumanoidStateType.Dead
		and root ~= nil
		and root:IsA("BasePart")
end

local function kill(humanoid: Humanoid)
	if humanoid.Health > 0 then
		humanoid.Health = 0
	end
	-- Si algo le devolvió la vida o tiene el estado Dead desactivado, se fuerza igual
	pcall(function()
		humanoid:ChangeState(Enum.HumanoidStateType.Dead)
	end)
end

-- Cayó al vacío: se intenta rescatar (OnVoid); si no, muere
local function fellIntoVoid(player: Player, humanoid: Humanoid)
	local now = os.clock()
	if now - (lastRescue[player] or 0) < RESCUE_COOLDOWN then
		return -- acaba de rescatarlo: el teletransporte aún no ha llegado
	end
	local onVoid = callbacksRef and callbacksRef.OnVoid
	if onVoid then
		local ok, rescued = pcall(onVoid, player)
		if ok and rescued == true then
			lastRescue[player] = now
			return
		end
	end
	kill(humanoid)
end

-- El cliente dice que en su pantalla el personaje se cayó o perdió las piezas
function SafetyService.ReportStuck(player: Player)
	local now = os.clock()
	if now - (lastReport[player] or 0) < REPORT_COOLDOWN then
		return
	end
	lastReport[player] = now
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if humanoid and character and character:IsDescendantOf(workspace) and humanoid.Health > 0 then
		-- Con las piezas y cayendo: es una caída al vacío (se puede rescatar)
		if character:FindFirstChild("HumanoidRootPart") then
			fellIntoVoid(player, humanoid)
		else
			kill(humanoid)
		end
	end
end

-- En cada frame: caídas al vacío y personajes sin raíz
local function checkVoid()
	local now = os.clock()
	for _, player in Players:GetPlayers() do
		local character = player.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		if not character or not humanoid or humanoid.Health <= 0 or not character:IsDescendantOf(workspace) then
			brokenSince[player] = nil
			continue
		end
		local root = character:FindFirstChild("HumanoidRootPart")
		if root and root:IsA("BasePart") then
			brokenSince[player] = nil
			if root.Position.Y < killHeight(root.Position) then
				fellIntoVoid(player, humanoid)
			end
		else
			local since = brokenSince[player]
			if not since then
				brokenSince[player] = now
			elseif now - since >= BROKEN_TIME then
				brokenSince[player] = nil
				kill(humanoid)
			end
		end
	end
end

local function checkLimbo(callbacks: Callbacks)
	local now = os.clock()
	for _, player in Players:GetPlayers() do
		if SafetyService.IsAlive(player.Character) then
			missingSince[player] = nil
		else
			local since = missingSince[player]
			if not since then
				missingSince[player] = now
			elseif now - since >= LIMBO_TIME then
				missingSince[player] = now
				task.spawn(callbacks.OnLimbo, player)
			end
		end
	end
end

function SafetyService.Start(callbacks: Callbacks)
	if started then
		return
	end
	started = true
	callbacksRef = callbacks
	lobbyFloor = computeLobbyFloor()
	publishVoidHeight()
	pcall(function()
		if workspace.FallenPartsDestroyHeight > DESTROY_HEIGHT then
			workspace.FallenPartsDestroyHeight = DESTROY_HEIGHT
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		missingSince[player] = nil
		brokenSince[player] = nil
		lastReport[player] = nil
		lastRescue[player] = nil
	end)
	local elapsed = 0
	RunService.Heartbeat:Connect(function(dt: number)
		checkVoid()
		elapsed += dt
		if elapsed >= LIMBO_INTERVAL then
			elapsed = 0
			checkLimbo(callbacks)
		end
	end)
end

return SafetyService
