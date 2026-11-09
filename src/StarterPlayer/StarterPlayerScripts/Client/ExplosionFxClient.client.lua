--!strict
--[[
	ExplosionFxClient
	Tipo: LocalScript
	Ruta: StarterPlayer > StarterPlayerScripts > Client > ExplosionFxClient

	Escucha ReplicatedStorage > RPG_GlobalFX (lo usan el RPG y la autodestrucción) y
	dibuja en este cliente el cohete, la explosión (ExplosionFx), el cráter de rocas
	(GroundFx), el sonido y la sacudida de cámara (CameraShake) con un poco de desenfoque
	si estás cerca. Así el servidor solo calcula el daño y no replica piezas ni partículas.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Lighting = game:GetService("Lighting")

local Controllers = ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Controllers")
local ExplosionFx = require(Controllers:WaitForChild("ExplosionFx"))
local SfxController = require(Controllers:WaitForChild("SfxController"))
local GroundFx = require(Controllers:WaitForChild("GroundFx"))
local CameraShake = require(Controllers:WaitForChild("CameraShake"))
local fxEvent = ReplicatedStorage:WaitForChild("RPG_GlobalFX") :: RemoteEvent

local player = Players.LocalPlayer
local SHAKE_RADIUS = 90
local SHAKE_TIME = 0.4
local MAX_SHAKE = 0.7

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
	CameraShake.Shake(MAX_SHAKE * factor * math.min(scale, 1.6), SHAKE_TIME * math.clamp(scale, 1, 1.8))
	blur.Size = 8 * factor
	TweenService:Create(blur, TweenInfo.new(0.6), { Size = 0 }):Play()
end

fxEvent.OnClientEvent:Connect(function(action: string, a: any, b: any, c: any, d: any, e: any)
	if action == "Rocket" and type(a) == "number" and typeof(b) == "Vector3" and typeof(c) == "Vector3" then
		ExplosionFx.Rocket(a, b, c, if type(d) == "number" then d else 0, if type(e) == "number" then e else nil)
	elseif action == "Explosion" and typeof(a) == "Vector3" then
		local scale = if type(b) == "number" then b else 1
		ExplosionFx.StopRocket(if type(c) == "number" then c else nil)
		ExplosionFx.Explode(a, scale)
		-- Cráter de rocas del tamaño de la explosión (la autodestrucción usa scale 2)
		GroundFx.Crater(a, {
			Radius = 5 + 4.5 * scale,
			Rings = if scale >= 1.6 then 2 else 1,
			Size = 1.1 + 0.55 * scale,
			Duration = 2.2 + 0.5 * scale,
			Debris = math.floor(8 + 7 * scale),
		})
		SfxController.PlayAt("Explosion", a, { Volume = math.min(0.6 * scale, 1), RollOffMax = 300 })
		impact(a, scale)
	elseif action == "RocketEnd" and type(a) == "number" then
		ExplosionFx.StopRocket(a)
	end
end)
