--!strict
--[[
	RagdollService
	Tipo: ModuleScript (servidor)
	Ruta: ServerScriptService > Server > Modules > RagdollService

	Ragdoll al morir (personajes R6 de los jugadores y el muñeco de pruebas):
	  · El personaje no se rompe al morir (Humanoid.BreakJointsOnDeath = false).
	  · Al morir, las articulaciones (cuello, hombros y caderas) pasan a ser
	    BallSocketConstraints con límites, cada extremidad recibe un colisionador
	    invisible y todo el cuerpo pasa al grupo de colisión "Ragdoll" (choca con el mapa
	    pero no con los jugadores vivos ni consigo mismo).
	  · La física la lleva el servidor (así todos ven el mismo cuerpo) y sale despedido
	    hacia atrás desde quien lo mató (DamageService.GetKiller) o hacia arriba.
	El cuerpo se queda hasta que el jugador reaparece (LoadCharacter lo quita).

	Atributo "Ragdoll" = true en el personaje mientras está hecho un trapo (TeamService no
	le cambia el grupo de colisión a las piezas nuevas).
]]

local Players = game:GetService("Players")
local PhysicsService = game:GetService("PhysicsService")
local RunService = game:GetService("RunService")

assert(RunService:IsServer(), "RagdollService solo funciona en el servidor")

local DamageService = require(script.Parent:WaitForChild("DamageService"))

local RagdollService = {}

local GROUP = "Ragdoll"
local FLING_SPEED = 38 -- studs/s hacia atrás desde el atacante
local FLING_UP = 22
local SPIN = 6 -- rad/s de giro al salir despedido

-- Límites de cada articulación R6: { UpperAngle, TwistLower, TwistUpper }
local JOINTS: { [string]: { number } } = {
	Neck = { 45, -60, 60 },
	["Left Shoulder"] = { 110, -70, 70 },
	["Right Shoulder"] = { 110, -70, 70 },
	["Left Hip"] = { 70, -40, 40 },
	["Right Hip"] = { 70, -40, 40 },
}

local started = false

local function registerGroup()
	if not PhysicsService:IsCollisionGroupRegistered(GROUP) then
		PhysicsService:RegisterCollisionGroup(GROUP)
	end
	PhysicsService:CollisionGroupSetCollidable(GROUP, GROUP, false)
	PhysicsService:CollisionGroupSetCollidable(GROUP, "Default", true)
	-- Los cuerpos no estorban a los vivos (grupos Team_<equipo> de TeamService)
	for _, info in PhysicsService:GetRegisteredCollisionGroups() do
		local name = info.name
		if name ~= GROUP and name ~= "Default" then
			PhysicsService:CollisionGroupSetCollidable(GROUP, name, string.sub(name, 1, 5) ~= "Team_")
		end
	end
end

-- Colisionador invisible pegado a una extremidad (las de R6 no chocan con nada)
local function addCollider(limb: BasePart)
	local collider = Instance.new("Part")
	collider.Name = "RagdollCollider"
	collider.Size = limb.Size * Vector3.new(0.8, 0.85, 0.8)
	collider.CFrame = limb.CFrame
	collider.Transparency = 1
	collider.CanCollide = true
	collider.CanQuery = false
	collider.CanTouch = false
	collider.Massless = true
	collider.CollisionGroup = GROUP
	local weld = Instance.new("WeldConstraint")
	weld.Part0 = limb
	weld.Part1 = collider
	weld.Parent = collider
	collider.Parent = limb
end

-- Cambia un Motor6D por una rótula con límites
local function toSocket(motor: Motor6D, limits: { number })
	local part0, part1 = motor.Part0, motor.Part1
	if not part0 or not part1 then
		return
	end
	local a0 = Instance.new("Attachment")
	a0.Name = "Ragdoll_" .. motor.Name .. "_0"
	a0.CFrame = motor.C0
	a0.Parent = part0
	local a1 = Instance.new("Attachment")
	a1.Name = "Ragdoll_" .. motor.Name .. "_1"
	a1.CFrame = motor.C1
	a1.Parent = part1
	local socket = Instance.new("BallSocketConstraint")
	socket.Name = "Ragdoll_" .. motor.Name
	socket.Attachment0 = a0
	socket.Attachment1 = a1
	socket.LimitsEnabled = true
	socket.UpperAngle = limits[1]
	socket.TwistLimitsEnabled = true
	socket.TwistLowerAngle = limits[2]
	socket.TwistUpperAngle = limits[3]
	socket.MaxFrictionTorque = 8
	socket.Restitution = 0.05
	socket.Parent = part0
	motor.Enabled = false
end

function RagdollService.Ragdoll(character: Model)
	if character:GetAttribute("Ragdoll") == true then
		return
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local torso = character:FindFirstChild("Torso")
	local root = character:FindFirstChild("HumanoidRootPart")
	if not humanoid or not torso or not torso:IsA("BasePart") then
		return
	end
	character:SetAttribute("Ragdoll", true)
	-- Si estaba congelado (pantalla de carga) o anclado por algo, se suelta
	for _, descendant in character:GetDescendants() do
		if descendant:IsA("BasePart") then
			descendant.Anchored = false
		end
	end
	for _, descendant in character:GetDescendants() do
		if descendant:IsA("Motor6D") and JOINTS[descendant.Name] then
			toSocket(descendant, JOINTS[descendant.Name])
		end
	end
	for _, name in { "Left Arm", "Right Arm", "Left Leg", "Right Leg", "Head" } do
		local limb = character:FindFirstChild(name)
		if limb and limb:IsA("BasePart") then
			addCollider(limb)
		end
	end
	humanoid.AutoRotate = false
	humanoid.PlatformStand = true
	for _, descendant in character:GetDescendants() do
		if descendant:IsA("BasePart") then
			descendant.CollisionGroup = GROUP
			if descendant ~= root then
				-- El tronco y la cabeza chocan; la raíz no (va soldada al tronco)
				descendant.CanCollide = descendant.Name == "Torso" or descendant.Name == "RagdollCollider"
			end
		end
	end
	if root and root:IsA("BasePart") then
		root.CanCollide = false
		root.Massless = true
	end
	-- Física en el servidor: todos ven el mismo cuerpo y el empujón no lo anula el cliente
	-- (cada extremidad es ya su propio ensamblaje)
	for _, descendant in character:GetDescendants() do
		if descendant:IsA("BasePart") then
			pcall(function()
				descendant:SetNetworkOwner(nil)
			end)
		end
	end
	local killer = DamageService.GetKiller(humanoid)
	local killerRoot = killer and killer.Character and killer.Character:FindFirstChild("HumanoidRootPart")
	local away: Vector3
	if killerRoot and killerRoot:IsA("BasePart") then
		local flat = (torso.Position - killerRoot.Position) * Vector3.new(1, 0, 1)
		away = if flat.Magnitude > 0.1 then flat.Unit else -torso.CFrame.LookVector
	else
		away = -torso.CFrame.LookVector * 0.4
	end
	local speed = if killer then FLING_SPEED else FLING_SPEED * 0.35
	torso.AssemblyLinearVelocity = torso.AssemblyLinearVelocity * 0.3 + away * speed + Vector3.new(0, FLING_UP, 0)
	torso.AssemblyAngularVelocity = Vector3.new(math.random() - 0.5, math.random() - 0.5, math.random() - 0.5).Unit * SPIN
end

local function watch(character: Model)
	local humanoid = character:WaitForChild("Humanoid", 10)
	if not humanoid or not humanoid:IsA("Humanoid") then
		return
	end
	humanoid.BreakJointsOnDeath = false
	humanoid.Died:Connect(function()
		if character.Parent then
			local ok, err = pcall(function()
				RagdollService.Ragdoll(character)
			end)
			if not ok then
				warn("[RagdollService] " .. tostring(err))
			end
		end
	end)
end

-- Cualquier modelo con Humanoid (p. ej. el muñeco de pruebas de Studio)
function RagdollService.Watch(character: Model)
	task.spawn(watch, character)
end

function RagdollService.Start()
	if started then
		return
	end
	started = true
	registerGroup()
	local function onPlayer(player: Player)
		player.CharacterAdded:Connect(watch)
		if player.Character then
			task.spawn(watch, player.Character)
		end
	end
	Players.PlayerAdded:Connect(onPlayer)
	for _, player in Players:GetPlayers() do
		onPlayer(player)
	end
end

return RagdollService
