--!strict
--[[
	CameraShake
	Tipo: ModuleScript (cliente)
	Ruta: ReplicatedStorage > Shared > Controllers > CameraShake

	Sacudida de cámara compartida (explosiones, pisotones, terremoto, parry...). Se aplica
	después de la cámara del juego (CameraController va en Camera + 1) y se suman varias
	sacudidas a la vez: manda la más fuerte.

	  CameraShake.Shake(power, seconds)               sacudida directa (power ≈ studs)
	  CameraShake.ShakeAt(position, radius, power, seconds?)
	      más fuerte cuanto más cerca estés de position; nada fuera de radius
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local CameraShake = {}

local MAX_POWER = 1.4
local random = Random.new()
local power = 0
local startedAt = 0
local duration = 0.4
local bound = false

local function bind()
	if bound then
		return
	end
	bound = true
	RunService:BindToRenderStep("CameraShake", Enum.RenderPriority.Camera.Value + 2, function()
		if power <= 0 then
			return
		end
		local factor = 1 - (os.clock() - startedAt) / duration
		if factor <= 0 then
			power = 0
			return
		end
		local camera = workspace.CurrentCamera
		if not camera then
			return
		end
		local amount = power * factor * factor
		camera.CFrame *= CFrame.new(random:NextNumber(-1, 1) * amount, random:NextNumber(-1, 1) * amount, 0)
			* CFrame.Angles(math.rad(random:NextNumber(-1, 1) * amount), math.rad(random:NextNumber(-1, 1) * amount * 0.5), 0)
	end)
end

function CameraShake.Shake(amount: number, seconds: number?)
	if amount <= 0 then
		return
	end
	bind()
	-- La que queda de la anterior contra la nueva: gana la más fuerte
	local left = 1 - (os.clock() - startedAt) / duration
	local current = if left > 0 then power * left * left else 0
	if amount >= current then
		power = math.min(amount, MAX_POWER)
		startedAt = os.clock()
		duration = math.max(seconds or 0.4, 0.05)
	end
end

function CameraShake.ShakeAt(position: Vector3, radius: number, amount: number, seconds: number?)
	local character = Players.LocalPlayer.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local from = if root and root:IsA("BasePart") then root.Position else (workspace.CurrentCamera and workspace.CurrentCamera.CFrame.Position)
	if not from then
		return
	end
	local distance = (from - position).Magnitude
	if distance >= radius then
		return
	end
	local factor = 1 - distance / radius
	CameraShake.Shake(amount * factor, seconds)
end

return CameraShake
