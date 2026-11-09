--!strict
--[[
	SafetyClient
	Tipo: LocalScript
	Ruta: StarterPlayer > StarterPlayerScripts > Client > SafetyClient

	La física de tu personaje la calcula tu cliente. Si en tu pantalla el personaje cae por
	debajo del vacío (atributo "VoidHeight" de Workspace), pierde sus piezas o queda muerto
	mientras el servidor aún lo da por vivo, durante STUCK_TIME seguidos, se avisa al
	servidor (RoundRemote "Stuck") para que muera allí también y reaparezca. Así nadie se
	queda en el limbo.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local RoundRemote = ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Remotes"):WaitForChild("RoundRemote") :: RemoteEvent

local player = Players.LocalPlayer

local CHECK_INTERVAL = 0.25
local STUCK_TIME = 1.5
local RESEND_TIME = 3

local function isStuck(): boolean
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	-- Sin personaje o ya muerto en el servidor (vida 0): de eso se encarga el servidor
	if not character or not humanoid or humanoid.Health <= 0 then
		return false
	end
	local root = character:FindFirstChild("HumanoidRootPart")
	if not root or not root:IsA("BasePart") or not root:IsDescendantOf(workspace) then
		return true
	end
	if humanoid:GetState() == Enum.HumanoidStateType.Dead then
		return true
	end
	local voidHeight = workspace:GetAttribute("VoidHeight")
	return type(voidHeight) == "number" and root.Position.Y < voidHeight
end

-- Rescatado del vacío (modos donde morir no importa): se frena la caída al aparecer
local function watchRescue(character: Model)
	character:GetAttributeChangedSignal("RescuedAt"):Connect(function()
		local root = character:FindFirstChild("HumanoidRootPart")
		if root and root:IsA("BasePart") then
			root.AssemblyLinearVelocity = Vector3.zero
			root.AssemblyAngularVelocity = Vector3.zero
		end
	end)
end
player.CharacterAdded:Connect(watchRescue)
if player.Character then
	watchRescue(player.Character)
end

local stuckSince: number? = nil
local lastSent = 0
while true do
	task.wait(CHECK_INTERVAL)
	if not isStuck() then
		stuckSince = nil
		continue
	end
	local now = os.clock()
	stuckSince = stuckSince or now
	if now - (stuckSince :: number) >= STUCK_TIME and now - lastSent >= RESEND_TIME then
		lastSent = now
		RoundRemote:FireServer("Stuck")
	end
end
