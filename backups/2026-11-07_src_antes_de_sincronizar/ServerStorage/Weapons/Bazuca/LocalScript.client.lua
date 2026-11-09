--[[
	RPG (LocalScript de la Tool, ServerStorage > Weapons > Bazuca)
	Animaciones, disparo y sacudida de cámara del RPG tal cual venían. Cambios para el
	juego: sin la interfaz propia del RPG (RPG_HUD) y la sacudida se aplica después de
	la cámara del juego (prioridad Camera + 2; CameraController va en Camera + 1).
]]

local tool = script.Parent
local event = tool:WaitForChild("RemoteEvent")

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Lighting = game:GetService("Lighting")

local player = Players.LocalPlayer
local mouse = player:GetMouse()

local fxEvent = ReplicatedStorage:WaitForChild("RPG_GlobalFX")

local CONFIG = {
	ShakeRadius = 100,
	ShakeDuration = 0.4,
	MaxShake = 0.8,
	BlurStrength = 10,
}

local equipped = false
local tracks = {}
local cooldownEnd = 0

local rng = Random.new()
local shakeStart = 0
local shakePower = 0

local renderName = "RPG_Camera_" .. player.UserId

-- EFECTOS DE PANTALLA

local blur = Instance.new("BlurEffect")
blur.Name = "RPG_Blur"
blur.Size = 0
blur.Parent = Lighting

local color = Instance.new("ColorCorrectionEffect")
color.Name = "RPG_ColorCorrection"
color.Brightness = 0
color.Contrast = 0
color.Saturation = 0
color.Parent = Lighting

local blurTween
local colorTween

local function screenImpact(strength)
	if blurTween then blurTween:Cancel() end
	if colorTween then colorTween:Cancel() end

	blur.Size = CONFIG.BlurStrength * strength
	color.Contrast = 0.18 * strength
	color.Saturation = -0.35 * strength

	blurTween = TweenService:Create(
		blur,
		TweenInfo.new(0.7),
		{Size = 0}
	)

	colorTween = TweenService:Create(
		color,
		TweenInfo.new(0.8),
		{
			Contrast = 0,
			Saturation = 0
		}
	)

	blurTween:Play()
	colorTween:Play()
end

-- ANIMACIONES

local function loadAnimation(name, priority, looped)
	local animation = script:FindFirstChild(name)

	if not animation or not animation:IsA("Animation") then
		return
	end

	local character = player.Character
	if not character then return end

	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if not humanoid then return end

	local animator = humanoid:FindFirstChildOfClass("Animator")
	if not animator then return end

	local track = animator:LoadAnimation(animation)

	track.Priority = priority
	track.Looped = looped

	tracks[name] = track
end

local function playAnimation(name)
	local track = tracks[name]

	if track then
		track:Stop(0)
		track:Play(0.1)
	end
end

local function stopAnimations()
	for _, track in pairs(tracks) do
		track:Stop(0.1)
		track:Destroy()
	end

	table.clear(tracks)
end

-- SACUDIDA DE CÁMARA

local function shakeCamera(position)
	local character = player.Character
	if not character then return end

	local root = character:FindFirstChild("HumanoidRootPart")
	if not root then return end

	local distance = (root.Position - position).Magnitude

	if distance >= CONFIG.ShakeRadius then
		return
	end

	local factor = 1 - distance / CONFIG.ShakeRadius
	local strength = CONFIG.MaxShake * factor

	shakePower = math.max(shakePower, strength)
	shakeStart = os.clock()

	screenImpact(factor)
end

RunService:BindToRenderStep(
	renderName,
	Enum.RenderPriority.Camera.Value + 2, -- después de la cámara del juego
	function()
		if shakePower <= 0 then return end

		local elapsed = os.clock() - shakeStart
		local factor = 1 - elapsed / CONFIG.ShakeDuration

		if factor <= 0 then
			shakePower = 0
			return
		end

		local camera = workspace.CurrentCamera
		if not camera then return end

		local power = shakePower * factor * factor

		local x = rng:NextNumber(-1, 1) * power
		local y = rng:NextNumber(-1, 1) * power

		local rx = math.rad(
			rng:NextNumber(-1, 1) * power
		)

		camera.CFrame *= CFrame.new(x, y, 0)
			* CFrame.Angles(rx, 0, 0)
	end
)

-- EQUIPAR

tool.Equipped:Connect(function()
	equipped = true

	stopAnimations()

	loadAnimation(
		"Idle",
		Enum.AnimationPriority.Action,
		true
	)

	loadAnimation(
		"Fire",
		Enum.AnimationPriority.Action4,
		false
	)

	playAnimation("Idle")
end)

-- DESEQUIPAR

tool.Unequipped:Connect(function()
	equipped = false

	stopAnimations()
end)

-- DISPARO

tool.Activated:Connect(function()
	if not equipped then return end

	if os.clock() < cooldownEnd then
		return
	end

	if tool:GetAttribute("Ready") == false then
		return
	end

	event:FireServer("Fire", mouse.Hit.Position)
end)

-- RESPUESTA DEL SERVIDOR

event.OnClientEvent:Connect(function(action)
	if action == "Fired" then
		local duration = tool:GetAttribute("Cooldown") or 4.5

		cooldownEnd = os.clock() + duration

		if equipped then
			playAnimation("Fire")
		end
	end
end)

-- EFECTOS GLOBALES

fxEvent.OnClientEvent:Connect(function(action, position)
	if action == "Explosion" and typeof(position) == "Vector3" then
		shakeCamera(position)
	end
end)

script.Destroying:Connect(function()
	RunService:UnbindFromRenderStep(renderName)

	stopAnimations()

	blur:Destroy()
	color:Destroy()
end)
