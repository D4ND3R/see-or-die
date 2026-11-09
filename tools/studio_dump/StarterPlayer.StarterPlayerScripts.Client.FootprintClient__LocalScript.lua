--!strict
--[[
	FootprintClient
	Tipo: LocalScript
	Ruta: StarterPlayer > StarterPlayerScripts > Client > FootprintClient

	Los jugadores en partida (atributo Status = "game") dejan huellas al caminar.
	Cada cliente las dibuja localmente a partir de la posición replicada de cada
	personaje, así que no gastan red ni dependen del servidor.

	  · Supervivientes y espectadores: huellas oscuras semitransparentes.
	  · Ciego: huellas opacas que BlindVision ilumina con un único Highlight sobre el
	    modelo LocalFootprints (los Highlights solo se dibujan sobre partes opacas, por eso
	    para el ciego se desvanecen encogiéndose en vez de volverse transparentes).
	  · Cada huella suena como un paso según el suelo (AudioConfig.Footsteps): el ciego
	    oye por dónde caminan los demás.
	  · Con la habilidad "Sigilo" (atributo Stealth del personaje) no hay huellas ni pasos.

	Ajustes en ReplicatedStorage > Shared > Modules > GameplayConfig (Footprints).
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SettingsFolder = game:GetService("ReplicatedStorage"):WaitForChild("Settings")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local GameplayConfig = require(SettingsFolder:WaitForChild("GameplayConfig"))
local AudioConfig = require(SettingsFolder:WaitForChild("AudioConfig"))
local SfxController = require(Shared:WaitForChild("Controllers"):WaitForChild("SfxController"))

local settings = GameplayConfig.Footprints
if not settings.Enabled then
	return
end

type Footprint = {
	Part: Part,
	Mesh: SpecialMesh,
	Born: number,
	Active: boolean,
}

type Tracker = {
	LastPosition: Vector3?,
	Distance: number,
	LeftFoot: boolean,
}

local player = Players.LocalPlayer
local CONTAINER_NAME = "LocalFootprints"
local GROUND_RAY_LENGTH = 4.5 -- el HumanoidRootPart de R6 está 3 studs por encima de los pies
local TELEPORT_DISTANCE = 8 -- un salto mayor entre frames no deja huellas
local FILTER_REFRESH = 1

local container = Instance.new("Model")
container.Name = CONTAINER_NAME
container.Parent = workspace

local footprints: { Footprint } = {}
local nextIndex = 1
local trackers: { [Model]: Tracker } = {}
local blindMode = player:GetAttribute("Blind") == true
local nextFilterRefresh = 0
local nextFadeUpdate = 0

local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Exclude
rayParams.RespectCanCollide = true
rayParams.IgnoreWater = true

local function refreshFilter()
	local list: { Instance } = { container }
	for _, other in Players:GetPlayers() do
		if other.Character then
			table.insert(list, other.Character)
		end
	end
	rayParams.FilterDescendantsInstances = list
end

local function applyAppearance(footprint: Footprint)
	local part = footprint.Part
	if blindMode then
		-- Opaca: con la oscuridad solo se ve el Highlight de BlindVision
		part.Color = Color3.new(0, 0, 0)
		part.Transparency = 0
	else
		part.Color = settings.Color
		part.Transparency = settings.Transparency
	end
	footprint.Mesh.Scale = settings.Size
end

local function createFootprint(): Footprint
	local part = Instance.new("Part")
	part.Name = "Footprint"
	part.Size = Vector3.one
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Material = Enum.Material.SmoothPlastic
	local mesh = Instance.new("SpecialMesh")
	mesh.MeshType = Enum.MeshType.Sphere
	mesh.Scale = settings.Size
	mesh.Parent = part
	part.Parent = container
	return { Part = part, Mesh = mesh, Born = 0, Active = false }
end

local function hide(footprint: Footprint)
	footprint.Active = false
	footprint.Mesh.Scale = Vector3.zero
	footprint.Part.Transparency = 1
end

local function placeFootprint(position: Vector3, normal: Vector3, direction: Vector3)
	local footprint = footprints[nextIndex]
	if not footprint then
		footprint = createFootprint()
		footprints[nextIndex] = footprint
	end
	nextIndex = nextIndex % settings.MaxPrints + 1

	-- La huella se apoya en la superficie y apunta hacia donde se movía el jugador
	local forward = direction - normal * direction:Dot(normal)
	forward = if forward.Magnitude > 1e-3 then forward.Unit else Vector3.zAxis
	local right = forward:Cross(normal)
	footprint.Part.CFrame = CFrame.fromMatrix(position + normal * 0.03, right, normal)
	footprint.Born = os.clock()
	footprint.Active = true
	applyAppearance(footprint)
end

local function playStep(position: Vector3, material: Enum.Material, own: boolean)
	local list = (AudioConfig.Footsteps :: any)[material] or AudioConfig.Footsteps.Default
	local name = list[math.random(1, #list)]
	SfxController.PlayAt(name, position, { Volume = if own then AudioConfig.OwnFootstepVolume else 1 })
end

local function stamp(tracker: Tracker, rootPosition: Vector3, direction: Vector3, own: boolean)
	local right = direction:Cross(Vector3.yAxis)
	local side = if tracker.LeftFoot then -settings.FootOffset else settings.FootOffset
	tracker.LeftFoot = not tracker.LeftFoot
	local origin = rootPosition + right * side
	local hit = workspace:Raycast(origin, Vector3.new(0, -GROUND_RAY_LENGTH, 0), rayParams)
	if hit and hit.Material ~= Enum.Material.Water then
		placeFootprint(hit.Position, hit.Normal, direction)
		playStep(hit.Position, hit.Material, own)
	end
end

local function trackCharacters(now: number)
	if now >= nextFilterRefresh then
		nextFilterRefresh = now + FILTER_REFRESH
		refreshFilter()
	end

	local seen: { [Model]: boolean } = {}
	for _, other in Players:GetPlayers() do
		if other:GetAttribute("Status") ~= "game" then
			continue
		end
		local character = other.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if not character or not humanoid or humanoid.Health <= 0 or not root or not root:IsA("BasePart") then
			continue
		end
		seen[character] = true
		if character:GetAttribute("Stealth") == true then
			trackers[character] = nil
			continue
		end
		local tracker = trackers[character]
		if not tracker then
			tracker = { LastPosition = nil, Distance = 0, LeftFoot = false }
			trackers[character] = tracker
		end
		local position = root.Position
		local last = tracker.LastPosition
		tracker.LastPosition = position
		if not last then
			continue
		end
		local delta = position - last
		local horizontal = Vector3.new(delta.X, 0, delta.Z)
		local distance = horizontal.Magnitude
		local velocity = root.AssemblyLinearVelocity
		local speed = Vector3.new(velocity.X, 0, velocity.Z).Magnitude
		if distance > TELEPORT_DISTANCE or speed < settings.MinSpeed or humanoid.FloorMaterial == Enum.Material.Air and other == player then
			continue
		end
		tracker.Distance += distance
		if tracker.Distance >= settings.Stride and distance > 1e-3 then
			tracker.Distance = 0
			stamp(tracker, position, horizontal.Unit, other == player)
		end
	end
	for character in trackers do
		if not seen[character] then
			trackers[character] = nil
		end
	end
end

local function updateFade(now: number)
	local fadeStart = settings.Lifetime - settings.FadeTime
	for _, footprint in footprints do
		if not footprint.Active then
			continue
		end
		local age = now - footprint.Born
		if age >= settings.Lifetime then
			hide(footprint)
		elseif age > fadeStart then
			local fade = (settings.Lifetime - age) / math.max(settings.FadeTime, 0.01)
			if blindMode then
				footprint.Mesh.Scale = settings.Size * fade
			else
				footprint.Part.Transparency = 1 - (1 - settings.Transparency) * fade
			end
		end
	end
end

player:GetAttributeChangedSignal("Blind"):Connect(function()
	blindMode = player:GetAttribute("Blind") == true
	for _, footprint in footprints do
		if footprint.Active then
			applyAppearance(footprint)
		end
	end
end)

RunService.Heartbeat:Connect(function()
	local now = os.clock()
	trackCharacters(now)
	if now >= nextFadeUpdate then
		nextFadeUpdate = now + settings.UpdateInterval
		updateFade(now)
	end
end)
