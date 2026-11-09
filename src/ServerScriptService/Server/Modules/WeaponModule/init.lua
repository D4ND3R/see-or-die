--!strict
--[[
	WeaponModule
	Tipo: ModuleScript (servidor)
	Ruta: ServerScriptService > Server > Modules > WeaponModule

	Un arma equipada por un jugador. WeaponService crea una por cada Tool que entrega.
	Aquí solo están las armas a distancia; las cuerpo a cuerpo usan MeleeService (el
	sistema de combate común) y las "Tool" (el RPG) llevan sus propios scripts.
	El daño lo decide DamageService (reglas del modo, escudo, parry); el sonido y los
	efectos inmediatos los pone el cliente (WeaponClient), y los demás jugadores animan el
	disparo gracias a los atributos AttackClip/AttackSpeed/AttackStamp del personaje.

	  Hitscan     Fire(dirección): perdigones con dispersión (escopeta)
	  Projectile  Fire(dirección): cohete que explota al chocar

	Puños con skin: al equiparlos se ponen unos guantes con la skin (sin skin, puño limpio).
	Aturdido (StunnedUntil), cargando una habilidad (MovementLocked) o congelado mientras
	se carga el mapa (Frozen): no se puede atacar.
]]

local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SettingsFolder = game:GetService("ReplicatedStorage"):WaitForChild("Settings")

local DamageService = require(script.Parent:WaitForChild("DamageService"))
local EffectService = require(script.Parent:WaitForChild("EffectService"))
local NoiseService = require(script.Parent:WaitForChild("NoiseService"))
local LagCompensation = require(script.Parent:WaitForChild("LagCompensation"))
local NoiseMeterService = require(script.Parent:WaitForChild("NoiseMeterService"))
local Shared = ReplicatedStorage:WaitForChild("Shared")
local WeaponsConfig = require(SettingsFolder:WaitForChild("WeaponsConfig"))
local SkinApplier = require(Shared:WaitForChild("Modules"):WaitForChild("SkinApplier"))
local WeaponRemote = Shared:WaitForChild("Remotes"):WaitForChild("WeaponRemote") :: RemoteEvent

local weapon = {}
weapon.__index = weapon

export type WeaponSettings = WeaponsConfig.WeaponSettings

export type WeaponInstance = typeof(setmetatable(
	{} :: {
		Name: string,
		Settings: WeaponSettings,
		Player: Player,
		Tool: Tool,
		Skin: string,

		_readyAt: number,
		_destroyed: boolean,
		_gloves: { BasePart },
	}, weapon
))

local LATENCY_TOLERANCE = 0.15
local random = Random.new()

function weapon.new(player: Player, tool: Tool, name: string, settings: WeaponSettings, skin: string): WeaponInstance
	return setmetatable({
		Name = name,
		Settings = settings,
		Player = player,
		Tool = tool,
		Skin = skin,

		_readyAt = 0,
		_destroyed = false,
		_gloves = {},
	}, weapon)
end

local function livingParts(self: WeaponInstance): (Model?, Humanoid?, BasePart?)
	local character = self.Player.Character
	if not character or self.Tool.Parent ~= character then
		return nil, nil, nil
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local root = character:FindFirstChild("HumanoidRootPart")
	if not humanoid or humanoid.Health <= 0 or not root or not root:IsA("BasePart") then
		return nil, nil, nil
	end
	if DamageService.IsStunned(character) or character:GetAttribute("MovementLocked") == true or character:GetAttribute("Frozen") == true then
		return nil, nil, nil
	end
	return character, humanoid, root
end

local function tryCooldown(self: WeaponInstance): boolean
	local now = os.clock()
	if now < self._readyAt - LATENCY_TOLERANCE then
		return false
	end
	self._readyAt = now + self.Settings.Cooldown
	return true
end

local function markAttack(self: WeaponInstance, character: Model, clip: string?)
	character:SetAttribute("AttackWeapon", self.Name)
	-- Texto (atributo): ruta del clip o rbxassetid (animador híbrido, AnimationSpec)
	character:SetAttribute("AttackClip", require(game:GetService("ReplicatedStorage").Shared.Modules.AnimationSpec).Key(clip))
	character:SetAttribute("AttackSpeed", self.Settings.AnimationSpeed)
	character:SetAttribute("AttackStamp", workspace:GetServerTimeNow()) -- el último: los clientes reaccionan a este
	NoiseMeterService.Add(self.Player, "Attack") -- sound-o-meter
end

--------------------------------------------------------------------------------
-- A distancia
--------------------------------------------------------------------------------
local function muzzlePosition(self: WeaponInstance, root: BasePart): Vector3
	local handle = self.Tool:FindFirstChild("Handle")
	local muzzle = handle and handle:FindFirstChild("Muzzle")
	if muzzle and muzzle:IsA("Attachment") then
		return muzzle.WorldPosition
	end
	if handle and handle:IsA("BasePart") then
		return handle.Position
	end
	return root.Position + Vector3.new(0, 1, 0)
end

local function spreadDirection(direction: Vector3, degrees: number): Vector3
	local angle = math.rad(degrees) * math.sqrt(random:NextNumber())
	local spin = random:NextNumber(0, math.pi * 2)
	local basis = CFrame.lookAt(Vector3.zero, direction)
	return (basis * CFrame.Angles(0, 0, spin) * CFrame.Angles(angle, 0, 0)).LookVector
end

local function excludeList(character: Model): { Instance }
	local list: { Instance } = { character }
	local effects = workspace:FindFirstChild("LocalVfx")
	if effects then
		table.insert(list, effects)
	end
	local projectiles = workspace:FindFirstChild("Projectiles")
	if projectiles then
		table.insert(list, projectiles)
	end
	return list
end

local function fireHitscan(self: WeaponInstance, character: Model, root: BasePart, direction: Vector3)
	local settings = self.Settings
	local origin = muzzlePosition(self, root)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = excludeList(character)
	local range = settings.Range or 60
	local hits: { [Model]: number } = {}
	local points: { Vector3 } = {}
	-- Lag compensation: los personajes se comprueban donde estaban cuando el tirador los
	-- vio (cajas de LagCompensation, bajas si se deslizan); el rayo del mundo los ignora
	-- y solo sirve para saber dónde para el perdigón (paredes)
	local exclude = excludeList(character)
	for _, model in LagCompensation.TrackedModels() do
		table.insert(exclude, model)
	end
	params.FilterDescendantsInstances = exclude
	local ignore = { [character] = true }
	for _ = 1, settings.Pellets or 1 do
		local pelletDirection = spreadDirection(direction, settings.Spread or 0)
		local result = workspace:Raycast(origin, pelletDirection * range, params)
		local wallDistance = if result then result.Distance else range
		local hit = LagCompensation.Raycast(origin, pelletDirection, wallDistance, self.Player, ignore)
		if hit then
			table.insert(points, hit.Position)
			hits[hit.Model] = (hits[hit.Model] or 0) + 1
		elseif result then
			table.insert(points, result.Position)
			-- Humanoides sin historial (p. ej. muñecos sueltos): impacto normal
			local model = result.Instance:FindFirstAncestorOfClass("Model")
			if model and model:FindFirstChildOfClass("Humanoid") then
				hits[model] = (hits[model] or 0) + 1
			end
		else
			table.insert(points, origin + pelletDirection * range)
		end
	end
	for model, count in hits do
		DamageService.Apply(self.Player, model, settings.Damage * count, {
			Source = self.Name,
			Knockback = settings.Knockback * count,
			From = origin,
			Effect = settings.HitEffect,
		})
	end
	WeaponRemote:FireAllClients("Shot", character, self.Name, origin, points)
	NoiseService.Emit("Gunshot", origin, self.Player)
end

local function projectileTemplate(): BasePart
	local assets = ReplicatedStorage:FindFirstChild("Assets")
	local rocket = assets and assets:FindFirstChild("Rocket")
	if rocket and rocket:IsA("BasePart") then
		return rocket
	end
	local part = Instance.new("Part")
	part.Name = "Rocket"
	part.Size = Vector3.new(0.6, 0.6, 2)
	part.Color = Color3.fromRGB(90, 100, 110)
	part.Material = Enum.Material.Metal
	return part
end

local function projectileFolder(): Folder
	local existing = workspace:FindFirstChild("Projectiles")
	if existing and existing:IsA("Folder") then
		return existing
	end
	local folder = Instance.new("Folder")
	folder.Name = "Projectiles"
	folder.Parent = workspace
	return folder
end

local function fireProjectile(self: WeaponInstance, character: Model, root: BasePart, direction: Vector3)
	local settings = self.Settings
	local origin = muzzlePosition(self, root) + direction * 1.5
	local rocket = projectileTemplate():Clone()
	rocket.Anchored = true
	rocket.CanCollide = false
	rocket.CanQuery = false
	rocket.CanTouch = false
	rocket.CFrame = CFrame.lookAt(origin, origin + direction)
	rocket.Parent = projectileFolder()
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = excludeList(character)
	local speed = settings.ProjectileSpeed or 90
	local maxDistance = settings.Range or 300
	local travelled = 0
	local position = origin
	local player = self.Player
	local connection: RBXScriptConnection
	local function explode(at: Vector3)
		connection:Disconnect()
		rocket:Destroy()
		EffectService.Play("Explosion", at)
		NoiseService.Emit("Explosion", at, player)
		DamageService.Explode(player, at, settings.BlastRadius or 10, settings.Damage, settings.Knockback, { Source = self.Name })
	end
	connection = RunService.Heartbeat:Connect(function(dt: number)
		local step = direction * speed * dt
		local result = workspace:Raycast(position, step, params)
		if result then
			explode(result.Position)
			return
		end
		position += step
		travelled += step.Magnitude
		rocket.CFrame = CFrame.lookAt(position, position + direction)
		if travelled >= maxDistance then
			explode(position)
		end
	end)
	WeaponRemote:FireAllClients("Shot", character, self.Name, origin, {})
end

function weapon.Fire(self: WeaponInstance, direction: Vector3)
	local kind = self.Settings.Kind
	if self._destroyed or (kind ~= "Hitscan" and kind ~= "Projectile") then
		return
	end
	if direction.Magnitude < 0.5 then
		return
	end
	local character, _humanoid, root = livingParts(self)
	if not character or not root or not tryCooldown(self) then
		return
	end
	-- La dirección la decide el cliente (apunta con la cámara); el origen, el servidor
	local unit = direction.Unit
	markAttack(self, character, nil)
	if self.Settings.Kind == "Hitscan" then
		fireHitscan(self, character, root, unit)
	else
		fireProjectile(self, character, root, unit)
	end
end

--------------------------------------------------------------------------------
-- Guantes de los puños
--------------------------------------------------------------------------------
function weapon.OnEquipped(self: WeaponInstance)
	if self.Name ~= "Puno" or self.Skin == "Default" or self._destroyed then
		return
	end
	local character = self.Player.Character
	if not character then
		return
	end
	self:OnUnequipped()
	for _, armName in { "Right Arm", "Left Arm" } do
		local arm = character:FindFirstChild(armName)
		if arm and arm:IsA("BasePart") then
			local glove = Instance.new("Part")
			glove.Name = "SkinGlove"
			glove.Shape = Enum.PartType.Ball
			glove.Size = Vector3.new(1.3, 1.3, 1.3)
			glove.CanCollide = false
			glove.CanQuery = false
			glove.CanTouch = false
			glove.Massless = true
			glove.CFrame = arm.CFrame * CFrame.new(0, -arm.Size.Y / 2, 0)
			local weld = Instance.new("WeldConstraint")
			weld.Part0 = arm
			weld.Part1 = glove
			weld.Parent = glove
			glove.Parent = character
			table.insert(self._gloves, glove)
		end
	end
	SkinApplier.ApplyToParts(self._gloves, self.Skin)
end

function weapon.OnUnequipped(self: WeaponInstance)
	for _, glove in self._gloves do
		glove:Destroy()
	end
	table.clear(self._gloves)
end

function weapon.Destroy(self: WeaponInstance)
	self._destroyed = true
	self:OnUnequipped()
end

return weapon
