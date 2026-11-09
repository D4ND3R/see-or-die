--[[
	HitboxClient
	Tipo: LocalScript
	Ruta: StarterPlayer > StarterPlayerScripts > Client > HitboxClient

	Hitbox rápida: en cada frame (RunService.Heartbeat, después de la física) manda al
	servidor la posición y el giro de tu personaje con la hora del servidor en la que eran
	ciertos, por Shared > Remotes > HitboxRemote (UnreliableRemoteEvent: no espera
	confirmaciones, así que no se atasca). El servidor (LagCompensation) lo usa como
	hitbox en vez de la posición que replica Roblox, que llega por lotes y suavizada.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local HitboxRemote = ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Remotes"):WaitForChild("HitboxRemote") :: UnreliableRemoteEvent

local player = Players.LocalPlayer

local SEND_RATE = 60 -- envíos por segundo como mucho
local interval = 1 / SEND_RATE
local accumulator = 0

RunService.Heartbeat:Connect(function(dt: number)
	accumulator += dt
	-- Margen de 1 ms: a 60 FPS cada frame dura casi exactamente el intervalo
	if accumulator < interval - 0.001 then
		return
	end
	accumulator = math.min(accumulator - interval, interval)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not root or not root:IsA("BasePart") or not humanoid or humanoid.Health <= 0 then
		return
	end
	local look = root.CFrame.LookVector
	local yaw = math.atan2(-look.X, -look.Z)
	HitboxRemote:FireServer(root.Position, yaw, workspace:GetServerTimeNow())
end)
