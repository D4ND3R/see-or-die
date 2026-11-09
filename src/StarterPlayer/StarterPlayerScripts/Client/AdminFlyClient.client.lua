--!strict
--[[
	AdminFlyClient
	Tipo: LocalScript
	Ruta: StarterPlayer > StarterPlayerScripts > Client > AdminFlyClient

	Vuelo del comando de admin "fly" (el servidor pone el atributo AdminFly en el personaje
	y exime al jugador del anti-trampas mientras vuela).
	  · Se vuela hacia donde mira la cámara con el movimiento normal (teclado, mando o
	    joystick del móvil): sirve en todos los dispositivos.
	  · Espacio / botón A: subir · Ctrl o Q / botón B: bajar.
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local player = Players.LocalPlayer

local flying = false
local connection: RBXScriptConnection? = nil
local velocity: LinearVelocity? = nil
local align: AlignOrientation? = nil
local attachment: Attachment? = nil

local function stopFlying(character: Model?)
	flying = false
	if connection then
		connection:Disconnect()
		connection = nil
	end
	for _, item in { velocity, align, attachment } :: { Instance? } do
		if item then
			item:Destroy()
		end
	end
	velocity, align, attachment = nil, nil, nil
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if humanoid then
		humanoid.PlatformStand = false
		humanoid:ChangeState(Enum.HumanoidStateType.Freefall)
	end
end

local function vertical(): number
	local up = UserInputService:IsKeyDown(Enum.KeyCode.Space) or UserInputService:IsKeyDown(Enum.KeyCode.ButtonA)
	local down = UserInputService:IsKeyDown(Enum.KeyCode.LeftControl)
		or UserInputService:IsKeyDown(Enum.KeyCode.Q)
		or UserInputService:IsKeyDown(Enum.KeyCode.ButtonB)
	return (if up then 1 else 0) - (if down then 1 else 0)
end

local function startFlying(character: Model)
	if flying then
		return
	end
	local root = character:FindFirstChild("HumanoidRootPart")
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if not root or not root:IsA("BasePart") or not humanoid then
		return
	end
	flying = true
	local newAttachment = Instance.new("Attachment")
	newAttachment.Name = "AdminFlyAttachment"
	newAttachment.Parent = root
	local newVelocity = Instance.new("LinearVelocity")
	newVelocity.Attachment0 = newAttachment
	newVelocity.MaxForce = math.huge
	newVelocity.RelativeTo = Enum.ActuatorRelativeTo.World
	newVelocity.VectorVelocity = Vector3.zero
	newVelocity.Parent = root
	local newAlign = Instance.new("AlignOrientation")
	newAlign.Mode = Enum.OrientationAlignmentMode.OneAttachment
	newAlign.Attachment0 = newAttachment
	newAlign.MaxTorque = math.huge
	newAlign.Responsiveness = 30
	newAlign.Parent = root
	attachment, velocity, align = newAttachment, newVelocity, newAlign
	humanoid.PlatformStand = true

	connection = RunService.RenderStepped:Connect(function()
		local camera = workspace.CurrentCamera
		if not camera or not root.Parent then
			return
		end
		local speed = character:GetAttribute("AdminFlySpeed")
		speed = if type(speed) == "number" then speed else 60
		-- MoveDirection (de cualquier dispositivo) relativo a la cámara, en 3D
		local move = humanoid.MoveDirection
		local look = camera.CFrame.LookVector
		local flatLook = Vector3.new(look.X, 0, look.Z)
		flatLook = if flatLook.Magnitude > 0.01 then flatLook.Unit else Vector3.zAxis
		local flatRight = Vector3.new(-flatLook.Z, 0, flatLook.X)
		local forward = move:Dot(flatLook)
		local right = move:Dot(flatRight)
		local direction = look * forward + camera.CFrame.RightVector * right + Vector3.yAxis * vertical()
		newVelocity.VectorVelocity = if direction.Magnitude > 0.01 then direction.Unit * (speed :: number) else Vector3.zero
		newAlign.CFrame = CFrame.lookAt(Vector3.zero, flatLook)
	end)
end

local function watch(character: Model)
	stopFlying(nil)
	local function refresh()
		if character:GetAttribute("AdminFly") == true then
			startFlying(character)
		elseif flying then
			stopFlying(character)
		end
	end
	character:GetAttributeChangedSignal("AdminFly"):Connect(refresh)
	refresh()
end

player.CharacterAdded:Connect(watch)
if player.Character then
	watch(player.Character)
end
