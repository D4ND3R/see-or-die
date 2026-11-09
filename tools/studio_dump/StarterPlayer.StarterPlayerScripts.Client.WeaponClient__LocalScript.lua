--!strict
--[[
	WeaponClient
	Tipo: LocalScript
	Ruta: StarterPlayer > StarterPlayerScripts > Client > WeaponClient

	Armas a distancia (Kind "Hitscan"/"Projectile", atributo "WeaponName" en la Tool):
	apuntan con la cámara (el centro de la pantalla con Shift Lock, el ratón sin él) y
	piden el disparo al servidor (WeaponRemote "Fire"). El cuerpo a cuerpo lo lleva
	MeleeClient y el RPG sus propios scripts.
	El daño lo decide solo el servidor (WeaponService + WeaponModule + DamageService).

	También reproduce los disparos de los demás (WeaponRemote "Shot": trazadoras de los
	perdigones) y anima las armas con la skin Arcoíris.
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Debris = game:GetService("Debris")
local UserInputService = game:GetService("UserInputService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SettingsFolder = game:GetService("ReplicatedStorage"):WaitForChild("Settings")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local WeaponsConfig = require(SettingsFolder:WaitForChild("WeaponsConfig"))
local SfxController = require(Shared:WaitForChild("Controllers"):WaitForChild("SfxController"))
local VfxController = require(Shared:WaitForChild("Controllers"):WaitForChild("VfxController"))
local WeaponRemote = Shared:WaitForChild("Remotes"):WaitForChild("WeaponRemote") :: RemoteEvent

type ToolState = {
	ReadyAt: number,
	Connection: RBXScriptConnection,
}

local player = Players.LocalPlayer
local toolStates: { [Tool]: ToolState } = {}

local function muzzleOf(tool: Tool, root: BasePart): Vector3
	local handle = tool:FindFirstChild("Handle")
	local muzzle = handle and handle:FindFirstChild("Muzzle")
	if muzzle and muzzle:IsA("Attachment") then
		return muzzle.WorldPosition
	end
	if handle and handle:IsA("BasePart") then
		return handle.Position
	end
	return root.Position
end

-- Dirección de disparo: del cañón al punto de la pantalla al que apuntas
local function aimDirection(tool: Tool, root: BasePart, range: number): Vector3
	local camera = workspace.CurrentCamera
	if not camera then
		return root.CFrame.LookVector
	end
	local screenPoint = if UserInputService.MouseBehavior == Enum.MouseBehavior.LockCenter
		then camera.ViewportSize / 2
		else UserInputService:GetMouseLocation()
	local ray = camera:ViewportPointToRay(screenPoint.X, screenPoint.Y)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { player.Character :: Instance }
	local distance = range + (camera.CFrame.Position - root.Position).Magnitude
	local hit = workspace:Raycast(ray.Origin, ray.Direction * distance, params)
	local target = if hit then hit.Position else ray.Origin + ray.Direction * distance
	local direction = target - muzzleOf(tool, root)
	return if direction.Magnitude > 0.1 then direction.Unit else root.CFrame.LookVector
end

local function onToolAdded(child: Instance)
	if not child:IsA("Tool") or toolStates[child] then
		return
	end
	local tool = child
	local weaponName = tool:GetAttribute("WeaponName")
	local settings = if type(weaponName) == "string" then WeaponsConfig[weaponName] else nil
	if not settings or (settings.Kind ~= "Hitscan" and settings.Kind ~= "Projectile") then
		return
	end
	local state: ToolState
	state = {
		ReadyAt = 0,
		Connection = tool.Activated:Connect(function()
			local now = os.clock()
			local character = tool.Parent
			if now < state.ReadyAt or not character or not character:IsA("Model") then
				return
			end
			local stunnedUntil = character:GetAttribute("StunnedUntil")
			if (type(stunnedUntil) == "number" and workspace:GetServerTimeNow() < stunnedUntil)
				or character:GetAttribute("MovementLocked") == true
				or character:GetAttribute("Frozen") == true
			then
				return
			end
			state.ReadyAt = now + settings.Cooldown
			-- Para la barra de objetos (HotbarClient): cuándo vuelve a estar listo (solo en este cliente)
			tool:SetAttribute("CooldownEnds", now + settings.Cooldown)
			tool:SetAttribute("CooldownTime", settings.Cooldown)
			local root = character:FindFirstChild("HumanoidRootPart")
			if not root or not root:IsA("BasePart") then
				return
			end
			local direction = aimDirection(tool, root, settings.Range or 100)
			WeaponRemote:FireServer("Fire", tool, direction)
			if settings.FireSound then
				SfxController.PlayAt(settings.FireSound, root)
			end
			if settings.MuzzleVfx then
				local muzzle = muzzleOf(tool, root)
				VfxController.Play(settings.MuzzleVfx, CFrame.lookAt(muzzle, muzzle + direction), { Direction = direction, Scale = 0.6 })
			end
		end),
	}
	toolStates[tool] = state
	tool.Destroying:Connect(function()
		state.Connection:Disconnect()
		toolStates[tool] = nil
	end)
end

local function watchOwnCharacter(character: Model)
	for _, child in character:GetChildren() do
		onToolAdded(child)
	end
	character.ChildAdded:Connect(onToolAdded)
end

local function watchPlayer(other: Player)
	local function onCharacter(character: Model)
		if other == player then
			watchOwnCharacter(character)
		end
	end
	if other.Character then
		onCharacter(other.Character)
	end
	other.CharacterAdded:Connect(onCharacter)
end

for _, other in Players:GetPlayers() do
	watchPlayer(other)
end
Players.PlayerAdded:Connect(watchPlayer)

--------------------------------------------------------------------------------
-- Disparos (trazadoras, sonido y efectos de impacto)
--------------------------------------------------------------------------------
local tracerFolder = Instance.new("Folder")
tracerFolder.Name = "Tracers_Local"
tracerFolder.Parent = workspace

local function tracer(from: Vector3, to: Vector3)
	local length = (to - from).Magnitude
	if length < 0.5 then
		return
	end
	local part = Instance.new("Part")
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Material = Enum.Material.Neon
	part.Color = Color3.fromRGB(255, 230, 150)
	part.Size = Vector3.new(0.08, 0.08, length)
	part.CFrame = CFrame.lookAt((from + to) / 2, to)
	part.Parent = tracerFolder
	Debris:AddItem(part, 0.08)
end

WeaponRemote.OnClientEvent:Connect(function(kind: string, character: Model?, weaponName: string, origin: Vector3, points: { Vector3 })
	if kind ~= "Shot" or typeof(origin) ~= "Vector3" then
		return
	end
	local settings = WeaponsConfig[weaponName]
	if not settings then
		return
	end
	local own = character == player.Character
	if not own and character and character:IsA("Model") then
		local root = character:FindFirstChild("HumanoidRootPart")
		if settings.FireSound then
			SfxController.PlayAt(settings.FireSound, if root and root:IsA("BasePart") then root else origin)
		end
		if settings.MuzzleVfx then
			VfxController.Play(settings.MuzzleVfx, origin, { Scale = 0.6 })
		end
	end
	if type(points) ~= "table" then
		return
	end
	for _, point in points do
		if typeof(point) == "Vector3" then
			tracer(origin, point)
			if settings.ImpactVfx then
				VfxController.Play(settings.ImpactVfx, point, { Scale = 0.5 })
			end
		end
	end
end)

--------------------------------------------------------------------------------
-- Skin Arcoíris: el color va cambiando (en local, para todas las armas con la skin)
--------------------------------------------------------------------------------
RunService.Heartbeat:Connect(function()
	local hue = (os.clock() * 0.25) % 1
	for _, other in Players:GetPlayers() do
		local character = other.Character
		if not character then
			continue
		end
		for _, tool in character:GetChildren() do
			if tool:IsA("Tool") and tool:GetAttribute("SkinRainbow") == true then
				local color = Color3.fromHSV(hue, 0.8, 1)
				for _, part in tool:GetDescendants() do
					if part:IsA("BasePart") and part.Transparency < 1 then
						part.Color = color
					end
				end
			end
		end
	end
end)
