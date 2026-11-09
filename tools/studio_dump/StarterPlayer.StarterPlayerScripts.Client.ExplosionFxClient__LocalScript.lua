--!strict
--[[
	ExplosionFxClient
	Tipo: LocalScript
	Ruta: StarterPlayer > StarterPlayerScripts > Client > ExplosionFxClient

	Escucha ReplicatedStorage > RPG_GlobalFX (lo usan el RPG y la autodestrucción) y
	dibuja en este cliente el cohete, la explosión (ExplosionFx), el sonido y la sacudida
	de cámara con un poco de desenfoque si estás cerca. Así el servidor solo calcula el
	daño y no replica piezas ni partículas.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Lighting = game:GetService("Lighting")

local Controllers = ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Controllers")
local ExplosionFx = require(Controllers:WaitForChild("ExplosionFx"))
local SfxController = require(Controllers:WaitForChild("SfxController"))
local fxEvent = ReplicatedStorage:WaitForChild("RPG_GlobalFX") :: RemoteEvent

local player = Players.LocalPlayer
local SHAKE_RADIUS = 90
local SHAKE_TIME = 0.4
local MAX_SHAKE = 0.7

local random = Random.new()
local shakeStart, shakePower = 0, 0

local blur = Instance.new("BlurEffect")
blur.Name = "ExplosionBlur"
blur.Size = 0
blur.Parent = Lighting

local function impact(position: Vector3, scale: number)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not root or not root:IsA("BasePart") then
		return
	end
	local radius = SHAKE_RADIUS * scale
	local distance = (root.Position - position).Magnitude
	if distance >= radius then
		return
	end
	local factor = 1 - distance / radius
	shakePower = math.max(shakePower, MAX_SHAKE * factor * math.min(scale, 1.6))
	shakeStart = os.clock()
	blur.Size = 8 * factor
	TweenService:Create(blur, TweenInfo.new(0.6), { Size = 0 }):Play()
end

-- Después de la cámara del juego (CameraController va en Camera + 1)
RunService:BindToRenderStep("ExplosionShake", Enum.RenderPriority.Camera.Value + 2, function()
	if shakePower <= 0 then
		return
	end
	local factor = 1 - (os.clock() - shakeStart) / SHAKE_TIME
	if factor <= 0 then
		shakePower = 0
		return
	end
	local camera = workspace.CurrentCamera
	if camera then
		local power = shakePower * factor * factor
		camera.CFrame *= CFrame.new(random:NextNumber(-1, 1) * power, random:NextNumber(-1, 1) * power, 0)
			* CFrame.Angles(math.rad(random:NextNumber(-1, 1) * power), 0, 0)
	end
end)

fxEvent.OnClientEvent:Connect(function(action: string, a: any, b: any, c: any, d: any, e: any)
	if action == "Rocket" and type(a) == "number" and typeof(b) == "Vector3" and typeof(c) == "Vector3" then
		ExplosionFx.Rocket(a, b, c, if type(d) == "number" then d else 0, if type(e) == "number" then e else nil)
	elseif action == "Explosion" and typeof(a) == "Vector3" then
		local scale = if type(b) == "number" then b else 1
		ExplosionFx.StopRocket(if type(c) == "number" then c else nil)
		ExplosionFx.Explode(a, scale)
		SfxController.PlayAt("Explosion", a, { Volume = math.min(0.6 * scale, 1), RollOffMax = 300 })
		impact(a, scale)
	elseif action == "RocketEnd" and type(a) == "number" then
		ExplosionFx.StopRocket(a)
	end
end)
