--!strict
--[[
	MeleeClient
	Tipo: LocalScript
	Ruta: StarterPlayer > StarterPlayerScripts > Client > MeleeClient

	Mitad cliente del combate cuerpo a cuerpo (MeleeService): la del LocalScript de los
	puños de Rufus14, revisada para la cámara y el movimiento de este juego. Sirve para
	cualquier Tool con el atributo "MeleeWeapon" (lo pone WeaponService).

	  · Controles: Settings > MeleeConfig.Keys (clic/toque/R2 golpea; mantener encadena).
	    En móvil, ContextActionService crea los botones de bloquear, contraatacar y patear.
	  · Apuntar: al punto de la pantalla donde está el ratón, o al centro con Shift Lock
	    (CameraController bloquea el ratón ahí). La mira (ReplicatedStorage > Assets >
	    MeleeGui, la "fistgui" original) va en ese punto con las barras de espera.
	  · El personaje mira hacia donde apuntas con un AlignOrientation (sin tocar
	    HumanoidRootPart.CFrame, que pelea con la física y con el movimiento propio). Con
	    Shift Lock activo no hace nada: ShiftLockController ya lo orienta hacia la cámara.
	  · Hitbox: rayos entre la posición anterior y la actual de cada punto "MeleeHitPoint"
	    mientras dura el golpe; lo que tocan se manda al servidor, que decide.

	Cambios respecto al original: sin su cuerpo en primera persona ni su balanceo de
	cámara (la primera persona del juego la lleva CameraController), y el giro del
	personaje ya no escribe el CFrame del HumanoidRootPart cada frame.
]]

local ContextActionService = game:GetService("ContextActionService")
local Debris = game:GetService("Debris")
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local SettingsFolder = ReplicatedStorage:WaitForChild("Settings")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local MeleeConfig = require(SettingsFolder:WaitForChild("MeleeConfig")) :: any
local remote = Shared:WaitForChild("Remotes"):WaitForChild("MeleeRemote") :: RemoteEvent

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

local RENDER_NAME = "MeleeClientRender"
local LOOK_SPEED = 15 -- rapidez del giro hacia donde apuntas
local HITMARKER = { Id = "rbxassetid://6735107335", Volume = 3.5, Speed = 1, TimePosition = 0.1 }
local HORRIBLE_STATES = {
	[Enum.HumanoidStateType.Ragdoll] = true,
	[Enum.HumanoidStateType.FallingDown] = true,
	[Enum.HumanoidStateType.Physics] = true,
	[Enum.HumanoidStateType.Dead] = true,
}
local ACTIONS = { "Block", "Counter", "Kick", "HeavyKick" }
local ACTION_TITLES = { Block = "Block", Counter = "Counter", Kick = "Kick", HeavyKick = "Heavy" }

-- ShiftLockController (mismo módulo que usa el movimiento, gracias a la caché de require)
local shiftLock: any = nil
task.spawn(function()
	local scripts = player:WaitForChild("PlayerScripts")
	local controller = scripts:WaitForChild("CustomMovementController", 30)
	local modules = controller and controller:WaitForChild("Modules", 10)
	local module = modules and modules:WaitForChild("ShiftLockController", 10)
	if module and module:IsA("ModuleScript") then
		shiftLock = require(module) :: any
	end
end)

-- Estado del arma equipada
local tool: Tool? = nil
local character: Model? = nil
local humanoid: Humanoid? = nil
local root: BasePart? = nil
local gui: ScreenGui? = nil
local cross: GuiObject? = nil
local crit: ImageLabel? = nil
local bars: { [string]: { Shadow: GuiObject, Load: GuiObject, UseTick: number } } = {}
local onCooldown: { string } = {}
local attachments: { [string]: { Attachment } } = {}
local ignore: { Instance } = {}
local connections: { RBXScriptConnection } = {}
local rayConnection: RBXScriptConnection? = nil
local align: AlignOrientation? = nil
local alignAttachment: Attachment? = nil
local trackMouseY = true
local trackMouseLook = true
local holdingAttack = false
local hitPointName = "MeleeHitPoint"

--------------------------------------------------------------------------------
-- Apuntar
--------------------------------------------------------------------------------
local function aimScreenPoint(): Vector2
	local camera = workspace.CurrentCamera
	if UserInputService.MouseBehavior == Enum.MouseBehavior.LockCenter and camera then
		return camera.ViewportSize / 2
	end
	return UserInputService:GetMouseLocation()
end

local function aimPosition(distance: number): Vector3
	local camera = workspace.CurrentCamera
	if not camera then
		return Vector3.zero
	end
	local point = aimScreenPoint()
	local ray = camera:ViewportPointToRay(point.X, point.Y)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = ignore
	local result = workspace:Raycast(ray.Origin, ray.Direction * distance, params)
	return if result then result.Position else ray.Origin + ray.Direction * distance
end

--------------------------------------------------------------------------------
-- Hitbox (rayos entre fotogramas)
--------------------------------------------------------------------------------
local function stopRay()
	if rayConnection then
		rayConnection:Disconnect()
		rayConnection = nil
	end
end

local function startHitbox(points: { Attachment }?, duration: number, multihit: boolean)
	stopRay()
	if not points or #points == 0 then
		return
	end
	local started = os.clock()
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = ignore
	local last: { [Attachment]: Vector3 } = {}
	for _, point in points do
		last[point] = point.WorldPosition
	end
	local hitPeople: { [Instance]: boolean } = {}
	rayConnection = RunService.RenderStepped:Connect(function()
		if os.clock() >= started + duration then
			stopRay()
		end
		for _, point in points do
			local from = last[point]
			local to = point.WorldPosition
			last[point] = to
			if not from or not point.Parent then
				continue
			end
			local step = to - from
			if step.Magnitude < 1e-3 then
				continue
			end
			local result = workspace:Raycast(from, step, params)
			if result then
				local model = result.Instance:FindFirstAncestorOfClass("Model")
				local target = model and model:FindFirstChildOfClass("Humanoid") or result.Instance
				if not hitPeople[target] then
					hitPeople[target] = true
					remote:FireServer("Hit", result.Instance, result.Position, result.Normal)
					if not multihit then
						stopRay()
						return
					end
				end
			end
		end
	end)
end

local function collectPoints()
	table.clear(attachments)
	local function add(group: string, container: Instance)
		for _, item in container:GetDescendants() do
			if item:IsA("Attachment") and item.Name == hitPointName then
				local list = attachments[group] or {}
				attachments[group] = list
				table.insert(list, item)
			end
		end
	end
	if character then
		for _, limbName in { "Right Arm", "Left Arm", "Right Leg", "Left Leg" } do
			local limb = character:FindFirstChild(limbName)
			if limb then
				add(limbName, limb)
			end
		end
	end
	if tool then
		add("Weapon", tool)
	end
end

--------------------------------------------------------------------------------
-- Barras de espera y mira (las de la "fistgui" original)
--------------------------------------------------------------------------------
local function setupGui()
	local template = ReplicatedStorage:FindFirstChild("Assets") and (ReplicatedStorage :: any).Assets:FindFirstChild("MeleeGui")
	if not template then
		warn("[MeleeClient] Falta ReplicatedStorage > Assets > MeleeGui.")
		return
	end
	local copy = template:Clone() :: ScreenGui
	copy.ResetOnSpawn = false
	copy.Parent = playerGui
	gui = copy
	cross = copy:FindFirstChild("crosshair") :: GuiObject?
	crit = cross and cross:FindFirstChild("crit") :: ImageLabel?
	table.clear(bars)
	table.clear(onCooldown)
	local folder = copy:FindFirstChild("bars")
	if folder then
		for _, group in folder:GetChildren() do
			local shadow = group:FindFirstChild("behindbar") :: GuiObject?
			local load = shadow and shadow:FindFirstChild("loadbar") :: GuiObject?
			if shadow and load then
				load.Rotation = 180
				load.Visible = true
				shadow.Visible = false
				bars[(group.Name:gsub("bars", ""))] = { Shadow = shadow, Load = load, UseTick = os.clock() }
			end
		end
	end
end

local responses: { [string]: (...any) -> () } = {
	changestate = function(state: Enum.HumanoidStateType)
		if humanoid then
			humanoid:ChangeState(state)
		end
	end,
	showredcross = function(speed: number)
		if not gui or not crit then
			return
		end
		local sound = Instance.new("Sound")
		sound.SoundId = HITMARKER.Id
		sound.Volume = HITMARKER.Volume
		sound.PlaybackSpeed = HITMARKER.Speed
		sound.TimePosition = HITMARKER.TimePosition
		sound.Parent = gui
		sound:Play()
		Debris:AddItem(sound, 6)
		crit.Visible = true
		crit.ImageTransparency = 0
		TweenService:Create(crit, TweenInfo.new(speed, Enum.EasingStyle.Sine, Enum.EasingDirection.In), { ImageTransparency = 1 }):Play()
	end,
	startray = function(group: string, duration: number, multihit: boolean)
		startHitbox(attachments[group], duration, multihit)
	end,
	suddenraystop = function()
		stopRay()
	end,
	trackbool = function(first: boolean, second: boolean)
		trackMouseY, trackMouseLook = first, second
	end,
	isholding = function()
		if holdingAttack then
			remote:FireServer("Swing")
		end
	end,
	stopbar = function(name: string)
		local bar = bars[name]
		if bar then
			bar.UseTick = os.clock()
			bar.Shadow.Visible = false
			local index = table.find(onCooldown, name)
			if index then
				table.remove(onCooldown, index)
			end
		end
	end,
	bar = function(name: string, duration: number, fill: boolean)
		local bar = bars[name]
		if not bar then
			return
		end
		bar.UseTick = os.clock()
		local stamp = bar.UseTick
		bar.Shadow.Visible = true
		local startSize, endSize = UDim2.fromScale(1, 1), UDim2.fromScale(1, 0)
		if fill then
			startSize, endSize = endSize, startSize
		end
		if not table.find(onCooldown, name) then
			table.insert(onCooldown, name)
		end
		bar.Load.Size = startSize
		TweenService:Create(bar.Load, TweenInfo.new(duration, Enum.EasingStyle.Linear, Enum.EasingDirection.InOut), { Size = endSize }):Play()
		task.delay(duration, function()
			if stamp == bar.UseTick then
				bar.Shadow.Visible = false
				local index = table.find(onCooldown, name)
				if index then
					table.remove(onCooldown, index)
				end
			end
		end)
	end,
	init = function(pointName: string)
		hitPointName = pointName or hitPointName
		-- Los puntos llegan por replicación: se buscan otra vez dentro de un momento
		collectPoints()
		task.delay(0.5, collectPoints)
	end,
}

remote.OnClientEvent:Connect(function(kind: string, ...: any)
	local handler = responses[kind]
	if handler and tool then
		handler(...)
	end
end)

--------------------------------------------------------------------------------
-- Controles
--------------------------------------------------------------------------------
local function onAction(actionName: string, state: Enum.UserInputState): Enum.ContextActionResult
	if state == Enum.UserInputState.Begin and tool then
		local name = actionName:gsub("^Melee", "")
		remote:FireServer("Action", name)
		return Enum.ContextActionResult.Sink
	end
	return Enum.ContextActionResult.Pass
end

local function bindActions()
	for _, name in ACTIONS do
		local keys = MeleeConfig.Keys[name] or {}
		ContextActionService:BindActionAtPriority("Melee" .. name, onAction, true, Enum.ContextActionPriority.High.Value, table.unpack(keys))
		ContextActionService:SetTitle("Melee" .. name, ACTION_TITLES[name])
	end
	ContextActionService:BindActionAtPriority(PAD_COMBO_ACTION, onPadCombo, false, Enum.ContextActionPriority.High.Value + 20,
		Enum.KeyCode.ButtonR2, Enum.KeyCode.ButtonR1, Enum.KeyCode.ButtonL1)
end

-- Mando: Contraataque y patadas no tienen botón libre. Manteniendo LT (bloquear):
-- RT = contraataque, RB = patada, LB = patada fuerte (sin LT, esos botones hacen lo suyo)
local PAD_COMBO_ACTION = "MeleePadCombo"
local PAD_COMBO = {
	[Enum.KeyCode.ButtonR2] = "Counter",
	[Enum.KeyCode.ButtonR1] = "Kick",
	[Enum.KeyCode.ButtonL1] = "HeavyKick",
}
local function onPadCombo(_: string, state: Enum.UserInputState, input: InputObject): Enum.ContextActionResult
	local name = PAD_COMBO[input.KeyCode]
	if not name or not tool or not UserInputService:IsGamepadButtonDown(input.UserInputType, Enum.KeyCode.ButtonL2) then
		return Enum.ContextActionResult.Pass
	end
	if state == Enum.UserInputState.Begin then
		remote:FireServer("Action", name)
	end
	return Enum.ContextActionResult.Sink
end

local function unbindActions()
	for _, name in ACTIONS do
		ContextActionService:UnbindAction("Melee" .. name)
	end
	ContextActionService:UnbindAction(PAD_COMBO_ACTION)
end

--------------------------------------------------------------------------------
-- Giro hacia donde apuntas
--------------------------------------------------------------------------------
local function shiftLocked(): boolean
	return shiftLock ~= nil and shiftLock.IsEffective ~= nil and shiftLock.IsEffective() == true
end

local function canTurn(): boolean
	if not humanoid or not root or not trackMouseY or humanoid.PlatformStand then
		return false
	end
	if HORRIBLE_STATES[humanoid:GetState()] or not character then
		return false
	end
	local stunned = character:GetAttribute("StunnedUntil")
	if type(stunned) == "number" and workspace:GetServerTimeNow() < stunned then
		return false
	end
	return character:GetAttribute("Frozen") ~= true and character:GetAttribute("Ragdoll") ~= true
end

local function render(dt: number)
	if not tool or not root or not humanoid then
		return
	end
	local aim = aimPosition(500)
	-- Mira y barras en el punto al que apuntas (la mira sustituye al cursor)
	UserInputService.MouseIconEnabled = false
	local screen = aimScreenPoint() - GuiService:GetGuiInset()
	if cross then
		cross.Position = UDim2.fromOffset(screen.X, screen.Y)
		local sideways = root.CFrame:VectorToObjectSpace(root.AssemblyLinearVelocity).X
		cross.Rotation += math.clamp(sideways / 15, -1, 1) * dt * 60
		if cross.Rotation > 90 or cross.Rotation < -90 then
			cross.Rotation = 0
		end
	end
	for name, bar in bars do
		local offset = table.find(onCooldown, name) or 0
		bar.Shadow.Position = UDim2.new(-0.014 - ((offset - 1) / 200), screen.X, 0, screen.Y)
	end
	-- La pieza de puntería (es nuestra en la física): el servidor inclina la cabeza y los
	-- brazos hacia ella
	local lookPart = character and character:FindFirstChild("aimpartfist")
	if lookPart and lookPart:IsA("BasePart") then
		local headPosition = root.Position + root.CFrame.UpVector * 1.5
		if trackMouseLook and (headPosition - aim).Magnitude > 0.1 then
			lookPart.CFrame = CFrame.new(headPosition - (headPosition - aim).Unit)
		else
			lookPart.CFrame = CFrame.new(headPosition + root.CFrame.LookVector * 2, headPosition)
		end
		lookPart.AssemblyLinearVelocity = Vector3.zero
	end
	-- Giro del personaje (sin Shift Lock: con él ya lo hace ShiftLockController)
	local turning = canTurn() and not shiftLocked()
	if align then
		align.Enabled = turning
		if turning then
			local flat = Vector3.new(aim.X, root.Position.Y, aim.Z)
			if (flat - root.Position).Magnitude > 0.5 then
				align.CFrame = CFrame.lookAt(root.Position, flat)
			end
		end
	end
	if not shiftLocked() then
		humanoid.AutoRotate = not turning
	end
end

--------------------------------------------------------------------------------
-- Equipar / desequipar
--------------------------------------------------------------------------------
local function unequip()
	if not tool then
		return
	end
	tool = nil
	holdingAttack = false
	stopRay()
	unbindActions()
	RunService:UnbindFromRenderStep(RENDER_NAME)
	for _, connection in connections do
		connection:Disconnect()
	end
	table.clear(connections)
	if align then
		align:Destroy()
		align = nil
	end
	if alignAttachment then
		alignAttachment:Destroy()
		alignAttachment = nil
	end
	if humanoid and not shiftLocked() then
		humanoid.AutoRotate = true
	end
	if gui then
		gui:Destroy()
		gui = nil
	end
	cross, crit = nil, nil
	UserInputService.MouseIconEnabled = true
	table.clear(attachments)
	trackMouseY, trackMouseLook = true, true
end

local function equip(newTool: Tool)
	unequip()
	local char = newTool.Parent
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local hrp = char and char:FindFirstChild("HumanoidRootPart")
	if not char or not char:IsA("Model") or not hum or not hrp or not hrp:IsA("BasePart") then
		return
	end
	tool = newTool
	character = char
	humanoid = hum
	root = hrp
	table.clear(ignore)
	table.insert(ignore, char)
	for _, folderName in { "LocalVfx", "Projectiles", "Tracers_Local" } do
		local folder = workspace:FindFirstChild(folderName)
		if folder then
			table.insert(ignore, folder)
		end
	end
	-- Los accesorios de todos (pelo, sombreros) no cuentan como golpe
	for _, item in workspace:GetDescendants() do
		if item:IsA("BasePart") and item.Name == "Handle" and item.Parent and item.Parent:IsA("Accessory") then
			table.insert(ignore, item)
		end
	end
	setupGui()
	bindActions()
	local attachment = Instance.new("Attachment")
	attachment.Name = "MeleeAlignAttachment"
	attachment.Parent = hrp
	alignAttachment = attachment
	local newAlign = Instance.new("AlignOrientation")
	newAlign.Name = "MeleeAlign"
	newAlign.Mode = Enum.OrientationAlignmentMode.OneAttachment
	newAlign.Attachment0 = attachment
	newAlign.Responsiveness = LOOK_SPEED * 3
	newAlign.MaxTorque = math.huge
	newAlign.RigidityEnabled = false
	newAlign.Enabled = false
	newAlign.Parent = hrp
	align = newAlign
	RunService:BindToRenderStep(RENDER_NAME, Enum.RenderPriority.Camera.Value + 5, render)
	table.insert(connections, UserInputService.InputBegan:Connect(function(input, processed)
		if processed or not tool then
			return
		end
		if input.UserInputType == Enum.UserInputType.MouseButton1 then
			holdingAttack = true
			remote:FireServer("Swing")
		end
	end))
	table.insert(connections, UserInputService.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 then
			holdingAttack = false
		end
	end))
	-- Toque y mando (R2): Activated de la Tool (el ratón ya va por InputBegan)
	table.insert(connections, newTool.Activated:Connect(function()
		local last = UserInputService:GetLastInputType()
		if last ~= Enum.UserInputType.MouseButton1 and last ~= Enum.UserInputType.MouseMovement then
			remote:FireServer("Swing")
		end
	end))
	table.insert(connections, workspace.DescendantAdded:Connect(function(item)
		if item:IsA("BasePart") and item.Name == "Handle" and item.Parent and item.Parent:IsA("Accessory") then
			table.insert(ignore, item)
		end
	end))
end

local function watchCharacter(char: Model)
	char.ChildAdded:Connect(function(child)
		if child:IsA("Tool") and child:GetAttribute("MeleeWeapon") ~= nil then
			equip(child)
		end
	end)
	char.ChildRemoved:Connect(function(child)
		if child == tool then
			unequip()
		end
	end)
	for _, child in char:GetChildren() do
		if child:IsA("Tool") and child:GetAttribute("MeleeWeapon") ~= nil then
			equip(child)
		end
	end
end

player.CharacterAdded:Connect(function(char)
	unequip()
	watchCharacter(char)
end)
if player.Character then
	watchCharacter(player.Character)
end
