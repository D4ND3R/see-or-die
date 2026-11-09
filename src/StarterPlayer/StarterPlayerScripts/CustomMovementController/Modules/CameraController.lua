--[[
	CameraController
	Tipo: ModuleScript
	Ruta: StarterPlayer > StarterPlayerScripts > CustomMovementController > Modules > CameraController

	ÚNICO responsable de escribir en workspace.CurrentCamera y en
	UserInputService.MouseBehavior.

	· Pone la cámara en CameraType.Scriptable: el CameraModule de PlayerModule deja de
	  controlarla (para Scriptable desactiva su controlador activo), así que no hay dos
	  sistemas escribiendo la cámara. El ControlModule (WASD, joystick táctil, gamepad,
	  salto) sigue funcionando y mueve al personaje relativo a esta cámara.
	· Se actualiza desde RunService:BindToRenderStep con prioridad Camera + 1 (lo
	  registra el LocalScript principal).
	· Órbita en tercera persona con suavizado, límites verticales, zoom, desplazamiento
	  de hombro (Shift Lock), colisión por Spherecast, fundido del personaje al acercarse,
	  FOV de sprint y pequeño hundimiento de cámara al aterrizar.
	· Stop() restaura CameraType, FieldOfView y el ratón.
	· BlendFrom(cframe, duración, fov?) hace que la cámara llegue volando en arco desde
	  ese punto hasta su sitio normal (al pulsar JUGAR en el menú principal).
	· Primera persona (MovementConfig.Camera.FirstPerson): acercar del todo con la rueda o
	  el pellizco (sin tecla; con mando, R3 dos veces). Adaptación de los scripts del
	  dueño (Workspace > first person use): cámara en la cabeza + Offset, con balanceo
	  al andar (Bobbing). Se ve el cuerpo y sus
	  animaciones; la cabeza y lo que lleva en ella se ocultan solo en tu pantalla. Fuerza
	  el Shift Lock (cuerpo hacia la cámara, ratón al centro, punto de mira).
	  SetFirstPerson(bool) · IsFirstPerson() · evento FirstPersonChanged
]]

local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local GuiService = game:GetService("GuiService")
local ContextActionService = game:GetService("ContextActionService")

local Modules = script.Parent
local Util = require(Modules:WaitForChild("Util"))

local CameraController = {}

local TAU = 2 * math.pi
local rad = math.rad
local clamp = math.clamp
local expAlpha = Util.ExpAlpha
local lerp = Util.Lerp
local E = math.exp(1)

local config
local shiftLock
local camera: Camera? = nil
local started = false
local saved = nil
local suspendTokens: { [string]: boolean? } = {}
local connections = Util.Maid.new()
local characterMaid = Util.Maid.new()
local context = nil
local hasOrientation = false

local yaw, pitch = 0, 0
local targetYaw, targetPitch = 0, 0
local zoom, targetZoom = 10, 10
local collisionDistance = 10
local recovering = false
local focus: Vector3? = nil
local fieldOfView = 70
local fieldOfViewImpulse = 0
local dipOffset, dipVelocity = 0, 0

-- Vuelo de entrada (BlendFrom)
local blendFrom: CFrame? = nil
local blendFov = 70
local blendStart = 0
local blendDuration = 1
local blendTop: number? = nil -- altura que debe superar el vuelo (se mide al empezar)
local flightParams = RaycastParams.new()
flightParams.FilterType = Enum.RaycastFilterType.Exclude
flightParams.RespectCanCollide = false -- las hojas de los árboles no colisionan pero se ven
flightParams.IgnoreWater = true

local mouseDelta = Vector2.zero
local touchDelta = Vector2.zero
local gamepadStick = Vector2.zero
local rightMouseHeld = false
local cameraTouches: { [InputObject]: boolean } = {}
-- Si el joystick de Roblox aún no existe, la zona de movimiento es la parte izquierda
-- de la pantalla (fracción del ancho)
local MOVE_ZONE_FALLBACK = 0.4
local pinchDistance: number? = nil

local characterParts: { [BasePart]: boolean } = {}
local fadeApplied = 0
local iconHidden = false

local raycastParams = RaycastParams.new()
raycastParams.FilterType = Enum.RaycastFilterType.Exclude
raycastParams.RespectCanCollide = true
raycastParams.IgnoreWater = true

-- Margen para no dejar la esfera tocando la pared: un Spherecast ignora lo que ya toca al salir.
local COLLISION_SKIN = 0.08
local FOV_IMPULSE_DECAY = 5 -- 1/s

-- Primera persona
local firstPerson = false
-- Ángulos en grados, como el script original (X = arriba/abajo, Y = giro)
local fpAngleX, fpTargetX = 0, 0
local fpAngleY, fpTargetY = 0, 0
-- Estado del script "Bobbing Camera"
local bob = { F1 = 0, F2 = 0, F3 = 0, F4 = 0, Val = 0, Val2 = 0, Int = 5, Int2 = 5 }
local FIRST_PERSON_ACTION = "CustomFirstPerson"

local userGameSettings = UserSettings():GetService("UserGameSettings")

-- -1 si el jugador activó "Invertir cámara" en el menú de Roblox (solo se lee, no se cambia).
local function userInvertY(): number
	local ok, value = pcall(function()
		return userGameSettings:GetCameraYInvertValue()
	end)
	return if ok and value == -1 then -1 else 1
end

--------------------------------------------------------------------------------
-- Utilidades internas
--------------------------------------------------------------------------------
local function applyScriptable()
	local current = workspace.CurrentCamera
	if current and current.CameraType ~= Enum.CameraType.Scriptable then
		current.CameraType = Enum.CameraType.Scriptable
	end
end

local function rebuildFilter()
	local list = {}
	if config.Camera.Collision.IgnoreCharacters then
		for _, otherPlayer in Players:GetPlayers() do
			if otherPlayer.Character then
				table.insert(list, otherPlayer.Character)
			end
		end
	elseif context then
		table.insert(list, context.Character)
	end
	raycastParams.FilterDescendantsInstances = list
end

local function shouldIgnore(instance: Instance): boolean
	local collision = config.Camera.Collision
	if collision.IgnoreAttribute and instance:GetAttribute(collision.IgnoreAttribute) == true then
		return true
	end
	return instance:IsA("BasePart") and instance.Transparency > collision.IgnoreTransparencyAbove
end

-- Spherecast que atraviesa partes transparentes o marcadas con el atributo de ignorar.
local function castSphere(origin: Vector3, radius: number, direction: Vector3): RaycastResult?
	local params = raycastParams
	local extended: RaycastParams? = nil
	for _ = 1, 4 do
		local result = workspace:Spherecast(origin, radius, direction, params)
		if not result then
			return nil
		end
		if not shouldIgnore(result.Instance) then
			return result
		end
		local retryParams = extended
		if not retryParams then
			retryParams = RaycastParams.new()
			retryParams.FilterType = Enum.RaycastFilterType.Exclude
			retryParams.RespectCanCollide = true
			retryParams.IgnoreWater = true
			retryParams.FilterDescendantsInstances = raycastParams.FilterDescendantsInstances
			extended = retryParams
			params = retryParams
		end
		retryParams:AddToFilter(result.Instance)
	end
	return nil
end

local function applyDeadzone(stick: Vector2, deadzone: number, exponent: number): Vector2
	local magnitude = stick.Magnitude
	if magnitude <= deadzone then
		return Vector2.zero
	end
	local scaled = math.min((magnitude - deadzone) / (1 - deadzone), 1) ^ exponent
	return stick.Unit * scaled
end

local function setFade(value: number)
	fadeApplied = value
	for part in characterParts do
		part.LocalTransparencyModifier = value
	end
end

-- Partes que en primera persona no se ven (taparían la vista): la cabeza y lo que va
-- soldado a ella (sombreros, pelo, caras de accesorios)
local function isHeadPart(part: BasePart): boolean
	if part.Name == "Head" then
		return true
	end
	local accessory = part:FindFirstAncestorWhichIsA("Accessory")
	if accessory then
		local weld = part:FindFirstChild("AccessoryWeld")
		if weld and weld:IsA("JointInstance") then
			local other = if weld.Part0 == part then weld.Part1 else weld.Part0
			return other ~= nil and other.Name == "Head"
		end
		return true
	end
	return false
end

-- Puerto del script "Bobbing Camera" (mismas fórmulas). deltaTime se escala x30 como
-- en el original. Devuelve el giro que se aplica encima de la cámara.
local function bobbingStep(dt: number, humanoid: Humanoid?, root: BasePart?, cameraCFrame: CFrame): CFrame
	local deltaTime = dt * 30
	local velocity = if root then root.AssemblyLinearVelocity else Vector3.zero
	local rootMagnitude = Vector3.new(velocity.X, 0, velocity.Z).Magnitude
	local calcRootMagnitude = math.min(rootMagnitude, 25)
	local now = os.clock()
	if deltaTime > 1.5 then
		bob.F1 = 0
		bob.F2 = 0
	else
		bob.F1 = lerp(bob.F1, math.cos(now * 0.5 * math.random(5, 7)) * (math.random(2, 10) / 100) * deltaTime, 0.05 * deltaTime)
		bob.F2 = lerp(bob.F2, math.cos(now * 0.5 * math.random(2, 5)) * (math.random(1, 5) / 100) * deltaTime, 0.05 * deltaTime)
	end
	local result = CFrame.fromEulerAnglesXYZ(0, 0, rad(bob.F3))
		* CFrame.fromEulerAnglesXYZ(rad(bob.F4 * deltaTime), rad(bob.Val * deltaTime), bob.Val2)
		* CFrame.Angles(0, 0, rad(bob.F4 * deltaTime * (calcRootMagnitude / 5)))
		* CFrame.fromEulerAnglesXYZ(rad(bob.F1), rad(bob.F2), rad(bob.F2 * 10))
	local walkSpeed = if humanoid then humanoid.WalkSpeed else 16
	bob.Val2 = clamp(lerp(bob.Val2, -cameraCFrame:VectorToObjectSpace(velocity / math.max(walkSpeed, 0.01)).X * 0.04, 0.1 * deltaTime), -0.12, 0.1)
	bob.F3 = lerp(bob.F3, clamp(UserInputService:GetMouseDelta().X, -2.5, 2.5), 0.25 * deltaTime)
	bob.F4 = lerp(bob.F4, math.sin(now * bob.Int) / 5 * math.min(1, bob.Int2 / 10), 0.25 * deltaTime)
	if rootMagnitude > 1 then
		bob.Val = lerp(bob.Val, math.cos(now * 0.5 * math.floor(bob.Int)) * (bob.Int / 200), 0.25 * deltaTime)
	else
		bob.Val = lerp(bob.Val, 0, 0.05 * deltaTime)
	end
	if rootMagnitude > 6 then
		bob.Int = 10
		bob.Int2 = 9
	elseif rootMagnitude > 0.1 then
		bob.Int = 6
		bob.Int2 = 7
	else
		bob.Int2 = 0
	end
	return result
end

local function applyFirstPersonVisibility()
	for part in characterParts do
		local hidden = if isHeadPart(part) then 1 else 0
		if part.LocalTransparencyModifier ~= hidden then
			part.LocalTransparencyModifier = hidden
		end
	end
	fadeApplied = -1 -- al salir, updateFade lo vuelve a calcular
end

local function updateFade(cameraPosition: Vector3)
	local fade = config.Camera.FadeCharacter
	if not fade.Enabled or not context then
		return
	end
	local reference = context.Head or context.Root
	if not reference or not reference.Parent then
		return
	end
	local distance = (cameraPosition - reference.Position).Magnitude
	local range = math.max(fade.StartDistance - fade.EndDistance, 1e-3)
	local target = 1 - clamp((distance - fade.EndDistance) / range, 0, 1)
	if math.abs(target - fadeApplied) >= 0.01 or (target == 0 and fadeApplied ~= 0) then
		setFade(target)
	end
end

local function setIconHidden(hidden: boolean)
	if iconHidden == hidden then
		return
	end
	iconHidden = hidden
	UserInputService.MouseIconEnabled = not hidden and (saved == nil or saved.MouseIconEnabled ~= false)
end

local function updateMouse(shiftEffective: boolean)
	local desired
	if GuiService.MenuIsOpen then
		desired = Enum.MouseBehavior.Default
	elseif shiftEffective then
		desired = Enum.MouseBehavior.LockCenter
	elseif rightMouseHeld then
		desired = Enum.MouseBehavior.LockCurrentPosition
	else
		desired = Enum.MouseBehavior.Default
	end
	-- Se reaplica cada frame porque el motor puede restablecerlo (menús, pérdida de foco…)
	if UserInputService.MouseBehavior ~= desired then
		UserInputService.MouseBehavior = desired
	end
	setIconHidden(desired == Enum.MouseBehavior.LockCenter and config.Camera.HideMouseIconWhenLocked)
end

--------------------------------------------------------------------------------
-- Entrada
--------------------------------------------------------------------------------
-- ¿Este toque es para mover al personaje o pulsar un botón (y no para la cámara)?
-- El joystick dinámico de Roblox no siempre marca sus toques como gameProcessed, así que
-- se comprueba dónde empieza: dentro de la zona del joystick o encima de un botón = no
-- es de cámara. Así el dedo que te mueve no gira la cámara.
local function isMovementOrGuiTouch(position: Vector3): boolean
	local point = Vector2.new(position.X, position.Y)
	local playerGui = Players.LocalPlayer:FindFirstChildOfClass("PlayerGui")
	local touchGui = playerGui and playerGui:FindFirstChild("TouchGui")
	local frame = touchGui and touchGui:FindFirstChild("TouchControlFrame")
	local inset = GuiService:GetGuiInset()
	local guiPoint = point - inset -- AbsolutePosition no incluye la barra superior
	local foundZone = false
	if frame then
		for _, name in { "DynamicThumbstickFrame", "ThumbstickFrame" } do
			local zone = frame:FindFirstChild(name)
			if zone and zone:IsA("GuiObject") and zone.Visible then
				foundZone = true
				local topLeft, size = zone.AbsolutePosition, zone.AbsoluteSize
				if guiPoint.X >= topLeft.X and guiPoint.X <= topLeft.X + size.X and guiPoint.Y >= topLeft.Y and guiPoint.Y <= topLeft.Y + size.Y then
					return true
				end
			end
		end
	end
	if not foundZone and camera and point.X < camera.ViewportSize.X * MOVE_ZONE_FALLBACK then
		return true
	end
	if playerGui then
		for _, gui in playerGui:GetGuiObjectsAtPosition(guiPoint.X, guiPoint.Y) do
			if gui:IsA("GuiButton") and gui.Active then
				return true
			end
		end
	end
	return false
end

-- Mando: pulsar R3 dos veces seguidas entra/sale de primera persona (el R3 suelto sigue
-- siendo el Shift Lock; las dos pulsaciones lo dejan como estaba)
local lastR3 = 0
local R3_DOUBLE_TAP = 0.35

local function onInputBegan(input: InputObject, gameProcessed: boolean)
	local inputType = input.UserInputType
	if input.KeyCode == Enum.KeyCode.ButtonR3 then
		local now = os.clock()
		if now - lastR3 <= R3_DOUBLE_TAP then
			lastR3 = 0
			local fp = config.Camera.FirstPerson
			if fp and fp.Enabled then
				CameraController.SetFirstPerson(not firstPerson)
			end
		else
			lastR3 = now
		end
	end
	if inputType == Enum.UserInputType.MouseButton2 then
		if not gameProcessed then
			rightMouseHeld = true
		end
	elseif inputType == Enum.UserInputType.Touch then
		-- Los toques sobre GUI (joystick, botón de salto) llegan con gameProcessed = true
		if not gameProcessed and not isMovementOrGuiTouch(input.Position) then
			cameraTouches[input] = true
			pinchDistance = nil
		end
	end
end

local function onInputEnded(input: InputObject)
	local inputType = input.UserInputType
	if inputType == Enum.UserInputType.MouseButton2 then
		rightMouseHeld = false
	elseif inputType == Enum.UserInputType.Touch then
		cameraTouches[input] = nil
		pinchDistance = nil
	elseif input.KeyCode == Enum.KeyCode.Thumbstick2 then
		gamepadStick = Vector2.zero
	end
end

local function onTouchChanged(input: InputObject)
	local touches = {}
	for touch in cameraTouches do
		table.insert(touches, touch)
	end
	if #touches == 1 then
		touchDelta += Vector2.new(input.Delta.X, input.Delta.Y)
	elseif #touches >= 2 then
		local a, b = touches[1].Position, touches[2].Position
		local distance = (Vector2.new(a.X, a.Y) - Vector2.new(b.X, b.Y)).Magnitude
		if pinchDistance then
			local cameraConfig = config.Camera
			-- Pellizco: abrir del todo entra en primera persona; cerrar sale
			local fp = cameraConfig.FirstPerson
			if fp and fp.Enabled and fp.ZoomToEnter then
				local change = distance - pinchDistance
				if firstPerson then
					if change < -25 then
						CameraController.SetFirstPerson(false)
					end
					pinchDistance = distance
					return
				elseif change > 0 and targetZoom <= cameraConfig.MinDistance + 1e-3 then
					CameraController.SetFirstPerson(true)
					pinchDistance = distance
					return
				end
			end
			targetZoom = clamp(
				targetZoom - (distance - pinchDistance) * cameraConfig.TouchZoomSpeed,
				cameraConfig.MinDistance,
				cameraConfig.MaxDistance
			)
		end
		pinchDistance = distance
	end
end

local function onInputChanged(input: InputObject, gameProcessed: boolean)
	local inputType = input.UserInputType
	if inputType == Enum.UserInputType.MouseMovement then
		-- Se acumula siempre; Update decide si rota (Shift Lock o botón derecho)
		mouseDelta += Vector2.new(input.Delta.X, input.Delta.Y)
	elseif inputType == Enum.UserInputType.MouseWheel then
		if not gameProcessed then
			local cameraConfig = config.Camera
			local fp = cameraConfig.FirstPerson
			local wheel = input.Position.Z
			-- Primera persona con la rueda: acercar del todo entra, alejar sale
			if fp and fp.Enabled and fp.ZoomToEnter then
				if firstPerson and wheel < 0 then
					CameraController.SetFirstPerson(false)
					return
				elseif not firstPerson and wheel > 0 and targetZoom <= cameraConfig.MinDistance + 1e-3 then
					CameraController.SetFirstPerson(true)
					return
				end
			end
			if firstPerson then
				return
			end
			targetZoom = clamp(
				targetZoom - wheel * cameraConfig.ZoomStep,
				cameraConfig.MinDistance,
				cameraConfig.MaxDistance
			)
		end
	elseif input.KeyCode == Enum.KeyCode.Thumbstick2 then
		gamepadStick = Vector2.new(input.Position.X, input.Position.Y)
	elseif inputType == Enum.UserInputType.Touch and cameraTouches[input] then
		onTouchChanged(input)
	end
end

--------------------------------------------------------------------------------
-- API pública
--------------------------------------------------------------------------------
function CameraController.Init(movementConfig, shiftLockController)
	config = movementConfig
	shiftLock = shiftLockController
	local cameraConfig = config.Camera
	zoom = clamp(cameraConfig.Distance, cameraConfig.MinDistance, cameraConfig.MaxDistance)
	targetZoom = zoom
	collisionDistance = zoom
	pitch = rad(cameraConfig.InitialPitch)
	targetPitch = pitch
	fieldOfView = cameraConfig.FieldOfView

	connections:Give(UserInputService.InputBegan:Connect(onInputBegan))
	connections:Give(UserInputService.InputChanged:Connect(onInputChanged))
	connections:Give(UserInputService.InputEnded:Connect(onInputEnded))
	connections:Give(UserInputService.WindowFocusReleased:Connect(function()
		rightMouseHeld = false
		table.clear(cameraTouches)
		gamepadStick = Vector2.zero
	end))
	connections:Give(workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(function()
		camera = workspace.CurrentCamera
		if started and next(suspendTokens) == nil then
			applyScriptable()
		end
	end))

	local function watchPlayer(otherPlayer: Player)
		connections:Give(otherPlayer.CharacterAdded:Connect(function()
			task.defer(rebuildFilter)
		end))
		connections:Give(otherPlayer.CharacterRemoving:Connect(function()
			task.defer(rebuildFilter)
		end))
	end
	for _, otherPlayer in Players:GetPlayers() do
		watchPlayer(otherPlayer)
	end
	connections:Give(Players.PlayerAdded:Connect(watchPlayer))
	connections:Give(Players.PlayerRemoving:Connect(function()
		task.defer(rebuildFilter)
	end))
	rebuildFilter()

	-- Tecla de primera persona
	local fp = config.Camera.FirstPerson
	if fp and fp.Enabled and fp.Keys and #fp.Keys > 0 then
		ContextActionService:BindActionAtPriority(FIRST_PERSON_ACTION, function(_, state)
			if state == Enum.UserInputState.Begin then
				CameraController.SetFirstPerson(not firstPerson)
			end
			return Enum.ContextActionResult.Pass
		end, false, Enum.ContextActionPriority.Medium.Value, table.unpack(fp.Keys))
	end
end

CameraController.FirstPersonChanged = Util.Signal.new()

-- Entra o sale de la primera persona
function CameraController.SetFirstPerson(value: boolean)
	local fp = config and config.Camera.FirstPerson
	value = value and fp ~= nil and fp.Enabled
	if firstPerson == value then
		return
	end
	firstPerson = value
	shiftLock.SetForced("FirstPerson", value)
	if value then
		-- Empieza mirando hacia donde miraba la cámara
		fpAngleY = math.deg(yaw) % 360
		fpTargetY = fpAngleY
		fpAngleX = clamp(math.deg(pitch), -fp.PitchLimit, fp.PitchLimit)
		fpTargetX = fpAngleX
		bob.F1, bob.F2, bob.F3, bob.F4, bob.Val, bob.Val2, bob.Int, bob.Int2 = 0, 0, 0, 0, 0, 0, 5, 5
	else
		-- Vuelve a tercera persona un poco alejado, mirando a donde mirabas
		pitch = clamp(pitch, rad(config.Camera.PitchMin), rad(config.Camera.PitchMax))
		targetPitch = pitch
		targetZoom = math.max(targetZoom, config.Camera.MinDistance + config.Camera.ZoomStep)
		zoom = config.Camera.MinDistance
		collisionDistance = zoom
		setFade(0)
		if context and context.Humanoid.Parent then
			context.Humanoid.AutoRotate = true
		end
	end
	Players.LocalPlayer:SetAttribute("FirstPerson", if value then true else nil)
	CameraController.FirstPersonChanged:Fire(value)
end

function CameraController.IsFirstPerson(): boolean
	return firstPerson
end

function CameraController.Start()
	if started then
		return
	end
	started = true
	camera = workspace.CurrentCamera
	if camera then
		saved = {
			CameraType = camera.CameraType,
			FieldOfView = camera.FieldOfView,
			MouseIconEnabled = UserInputService.MouseIconEnabled,
		}
		fieldOfView = config.Camera.FieldOfView
		local cameraCFrame = camera.CFrame
		focus = nil
		-- Hereda la orientación actual hasta que haya personaje
		local look = cameraCFrame.LookVector
		yaw = math.atan2(-look.X, -look.Z)
		targetYaw = yaw
	end
	applyScriptable()
end

function CameraController.Stop()
	if not started then
		return
	end
	started = false
	local current = workspace.CurrentCamera
	if current then
		local restoreType = if saved and saved.CameraType ~= Enum.CameraType.Scriptable
			then saved.CameraType
			else Enum.CameraType.Custom
		current.CameraType = restoreType
		if context and context.Humanoid.Parent then
			current.CameraSubject = context.Humanoid
		end
		if saved then
			current.FieldOfView = saved.FieldOfView
		end
	end
	UserInputService.MouseBehavior = Enum.MouseBehavior.Default
	setIconHidden(false)
	setFade(0)
end

-- Cede la cámara a otro sistema (cinemáticas, menús 3D…) mientras exista algún token.
-- El Shift Lock también se pausa: sin cámara propia no tiene sentido girar el personaje.
function CameraController.Suspend(token: string, suspended: boolean)
	suspendTokens[token] = if suspended then true else nil
	shiftLock.RequestMouseRelease("CameraSuspended", next(suspendTokens) ~= nil)
	if next(suspendTokens) ~= nil then
		UserInputService.MouseBehavior = Enum.MouseBehavior.Default
		setIconHidden(false)
	elseif started then
		applyScriptable()
	end
end

-- La cámara sale de "from" y llega volando en arco hasta donde debe estar
function CameraController.BlendFrom(from: CFrame, duration: number, fov: number?)
	blendFrom = from
	blendFov = fov or fieldOfView
	blendStart = os.clock()
	blendDuration = math.max(duration, 0.05)
	blendTop = nil
end

-- Punto más alto (árboles, tejados) en la línea entre dos puntos, para volar por encima
local FLIGHT_SAMPLES = 14
local FLIGHT_CLEARANCE = 14
local function flightTop(p0: Vector3, p3: Vector3): number
	local highest = math.max(p0.Y, p3.Y)
	local character = context and context.Character
	flightParams.FilterDescendantsInstances = if character then { character } else {}
	for index = 0, FLIGHT_SAMPLES do
		local point = p0:Lerp(p3, index / FLIGHT_SAMPLES)
		local origin = Vector3.new(point.X, highest + 300, point.Z)
		local hit = workspace:Raycast(origin, Vector3.new(0, -600, 0), flightParams)
		if hit then
			highest = math.max(highest, hit.Position.Y)
		end
	end
	return math.min(highest, math.max(p0.Y, p3.Y) + 150) + FLIGHT_CLEARANCE
end

function CameraController.IsBlending(): boolean
	return blendFrom ~= nil
end

function CameraController.IsSuspended(): boolean
	return next(suspendTokens) ~= nil
end

function CameraController.GetYaw(): number
	return yaw
end

-- Pone la cámara detrás del personaje mirando hacia look (p. ej. tras un teletransporte)
function CameraController.FaceDirection(look: Vector3)
	yaw = math.atan2(-look.X, -look.Z)
	targetYaw = yaw
end

-- Golpe de FOV temporal (p. ej. al hacer dash); se desvanece solo.
function CameraController.AddFieldOfViewImpulse(degrees: number)
	fieldOfViewImpulse = math.max(fieldOfViewImpulse, degrees)
end

function CameraController.OnLanded(intensity: number)
	local dip = config.Camera.LandingDip
	if not dip.Enabled then
		return
	end
	-- Muelle críticamente amortiguado: pico = v0 / (ω·e) → v0 = pico · ω · e
	dipVelocity -= dip.Amount * intensity * dip.Frequency * E
end

function CameraController.BindCharacter(characterContext)
	CameraController.UnbindCharacter()
	context = characterContext
	focus = nil

	local current = workspace.CurrentCamera
	if current then
		current.CameraSubject = characterContext.Humanoid
	end

	if not hasOrientation or config.Camera.ResetOrientationOnRespawn then
		hasOrientation = true
		local look = characterContext.Root.CFrame.LookVector
		yaw = math.atan2(-look.X, -look.Z)
		targetYaw = yaw
		pitch = rad(config.Camera.InitialPitch)
		targetPitch = pitch
	end

	table.clear(characterParts)
	for _, descendant in characterContext.Character:GetDescendants() do
		if descendant:IsA("BasePart") then
			characterParts[descendant] = true
		end
	end
	characterMaid:Give(characterContext.Character.DescendantAdded:Connect(function(descendant)
		if descendant:IsA("BasePart") then
			characterParts[descendant] = true
			descendant.LocalTransparencyModifier = math.max(fadeApplied, 0)
		end
	end))
	characterMaid:Give(characterContext.Character.DescendantRemoving:Connect(function(descendant)
		if descendant:IsA("BasePart") then
			characterParts[descendant] = nil
		end
	end))
	fadeApplied = 0

	rebuildFilter()
	task.defer(function()
		if started and next(suspendTokens) == nil then
			applyScriptable()
		end
	end)
end

function CameraController.UnbindCharacter()
	characterMaid:Clean()
	setFade(0)
	table.clear(characterParts)
	context = nil
end

function CameraController.Update(dt: number, snapshot)
	if not started or next(suspendTokens) ~= nil then
		return
	end
	local current = workspace.CurrentCamera
	if not current then
		return
	end
	camera = current
	local cameraConfig = config.Camera

	if current.CameraType ~= Enum.CameraType.Scriptable then
		if cameraConfig.EnforceScriptable then
			current.CameraType = Enum.CameraType.Scriptable
		else
			Util.WarnOnce(
				"CameraTypeExternal",
				"Otro script cambió CameraType; el controlador de cámara se pausa. Usa CameraController.Suspend."
			)
			return
		end
	end

	local shiftEffective = shiftLock.IsEffective()
	local menuOpen = GuiService.MenuIsOpen
	-- InvertY del config combinado con la opción "Invertir cámara" del menú de Roblox
	local invert = (if cameraConfig.InvertY then -1 else 1) * userInvertY()

	-- 1. Rotación (ratón, táctil, gamepad). Con el menú de Roblox abierto no rota nada.
	local delta = mouseDelta
	mouseDelta = Vector2.zero
	local touch = touchDelta
	touchDelta = Vector2.zero
	if not menuOpen then
		if shiftEffective or rightMouseHeld then
			targetYaw -= rad(delta.X * cameraConfig.MouseSensitivity.X)
			targetPitch -= rad(delta.Y * cameraConfig.MouseSensitivity.Y) * invert
		end
		targetYaw -= rad(touch.X * cameraConfig.TouchSensitivity.X)
		targetPitch -= rad(touch.Y * cameraConfig.TouchSensitivity.Y) * invert
		local stick = applyDeadzone(gamepadStick, cameraConfig.GamepadDeadzone, cameraConfig.GamepadExponent)
		targetYaw -= rad(stick.X * cameraConfig.GamepadSensitivity.X * dt)
		targetPitch += rad(stick.Y * cameraConfig.GamepadSensitivity.Y * dt) * invert
	end
	targetPitch = clamp(targetPitch, rad(cameraConfig.PitchMin), rad(cameraConfig.PitchMax))

	local rotationAlpha = expAlpha(cameraConfig.RotationResponsiveness, dt)
	yaw += (targetYaw - yaw) * rotationAlpha
	pitch += (targetPitch - pitch) * rotationAlpha
	if math.abs(targetYaw) > 1000 then
		local wrap = targetYaw - (targetYaw % TAU)
		targetYaw -= wrap
		yaw -= wrap
	end

	-- 1b. Primera persona (adaptación de "put in startergui" + "Bobbing Camera")
	if firstPerson then
		local fp = cameraConfig.FirstPerson
		-- Mismo giro que el original: grados = píxeles / Sensitivity * Smoothness
		if shiftEffective and not menuOpen then
			local factor = fp.Smoothness / fp.Sensitivity
			fpTargetX = clamp(fpTargetX - (delta.Y + touch.Y) * factor * invert, -fp.PitchLimit, fp.PitchLimit)
			fpTargetY = (fpTargetY - (delta.X + touch.X) * factor) % 360
			local stick = applyDeadzone(gamepadStick, cameraConfig.GamepadDeadzone, cameraConfig.GamepadExponent)
			fpTargetY = (fpTargetY - stick.X * cameraConfig.GamepadSensitivity.X * dt) % 360
			fpTargetX = clamp(fpTargetX + stick.Y * cameraConfig.GamepadSensitivity.Y * dt * invert, -fp.PitchLimit, fp.PitchLimit)
		end
		-- Suavizado del original (0.35 por frame), igual a cualquier FPS
		local alpha = 1 - (1 - fp.AngleSmoothing) ^ (dt * 60)
		fpAngleX += (fpTargetX - fpAngleX) * alpha
		local turn = fpTargetY - fpAngleY
		if math.abs(turn) > 180 then
			turn -= math.sign(turn) * 360
		end
		fpAngleY = (fpAngleY + turn * alpha) % 360
		-- La cámara en tercera persona y el Shift Lock usan estos ángulos
		yaw, targetYaw = rad(fpAngleY), rad(fpAngleY)
		pitch, targetPitch = rad(fpAngleX), rad(fpAngleX)

		local head = context and context.Head
		local root = context and context.Root
		local humanoid = context and context.Humanoid
		if head and head.Parent then
			local cameraCFrame = CFrame.new(head.Position)
				* CFrame.Angles(0, rad(fpAngleY), 0)
				* CFrame.Angles(rad(fpAngleX), 0, 0)
				* CFrame.new(fp.Offset)
			if fp.Bobbing then
				cameraCFrame *= bobbingStep(dt, humanoid, root, cameraCFrame)
			end
			current.CFrame = cameraCFrame
			current.Focus = CFrame.new(head.Position)
			focus = head.Position
		end
		-- El cuerpo mira hacia la cámara al instante (como el original)
		if root and root.Parent and humanoid and humanoid.Health > 0 and not root.Anchored
			and context.Character:GetAttribute("Ragdoll") ~= true
		then
			root.CFrame = CFrame.new(root.Position) * CFrame.Angles(0, rad(fpAngleY), 0)
			humanoid.AutoRotate = false
		end
		applyFirstPersonVisibility()
		blendFrom = nil
		if math.abs(current.FieldOfView - fp.FieldOfView) > 0.01 then
			current.FieldOfView = fp.FieldOfView
		end
		fieldOfView = fp.FieldOfView
		updateMouse(shiftEffective)
		return
	end

	-- 2. Zoom
	local blend = shiftLock.GetBlend()
	local desiredZoom = targetZoom
	if cameraConfig.ShiftLockDistance then
		desiredZoom = lerp(targetZoom, cameraConfig.ShiftLockDistance, blend)
	end
	zoom += (desiredZoom - zoom) * expAlpha(cameraConfig.ZoomResponsiveness, dt)

	-- 3. Foco (sigue al HumanoidRootPart; tras la muerte se queda en la última posición)
	local root = context and context.Root
	if root and root.Parent then
		local targetFocus = root.Position + Vector3.new(0, cameraConfig.Height, 0)
		if not focus or (targetFocus - focus).Magnitude > cameraConfig.SnapDistance then
			focus = targetFocus
			dipOffset, dipVelocity = 0, 0
		else
			local horizontalAlpha = expAlpha(cameraConfig.FollowResponsiveness, dt)
			local verticalAlpha = expAlpha(cameraConfig.VerticalFollowResponsiveness, dt)
			local previous = focus :: Vector3
			focus = Vector3.new(
				lerp(previous.X, targetFocus.X, horizontalAlpha),
				lerp(previous.Y, targetFocus.Y, verticalAlpha),
				lerp(previous.Z, targetFocus.Z, horizontalAlpha)
			)
		end
	end
	if not focus then
		updateMouse(shiftEffective)
		return
	end

	-- 4. Hundimiento al aterrizar (muelle críticamente amortiguado, subpasos estables)
	local frequency = cameraConfig.LandingDip.Frequency
	local remaining = dt
	while remaining > 0 do
		local step = math.min(remaining, 1 / 60)
		remaining -= step
		local acceleration = -frequency * frequency * dipOffset - 2 * frequency * dipVelocity
		dipVelocity += acceleration * step
		dipOffset += dipVelocity * step
	end

	-- 5. Posición: pivote → hombro (Shift Lock) → hacia atrás según el zoom
	local rotation = CFrame.fromEulerAnglesYXZ(pitch, yaw, 0)
	local pivot = (focus :: Vector3) + Vector3.new(0, dipOffset, 0)
	local offset = config.ShiftLock.ShoulderOffset * blend
	local shoulder = pivot + rotation.RightVector * offset.X + Vector3.yAxis * offset.Y - rotation.LookVector * offset.Z

	local distance = zoom
	local collision = cameraConfig.Collision
	if collision.Enabled then
		local toShoulder = shoulder - pivot
		if toShoulder.Magnitude > 1e-3 then
			local hit = castSphere(pivot, collision.Radius, toShoulder)
			if hit then
				shoulder = pivot + toShoulder.Unit * math.max(hit.Distance - COLLISION_SKIN, 0)
			end
		end
		local allowed = zoom
		local hit = castSphere(shoulder, collision.Radius, -rotation.LookVector * zoom)
		if hit then
			allowed = math.max(collision.MinDistance, hit.Distance - COLLISION_SKIN)
		end
		-- Se acerca al instante ante un obstáculo y se recupera suavemente
		if allowed < collisionDistance - 1e-3 then
			collisionDistance = allowed
			recovering = true
		elseif recovering then
			collisionDistance += (allowed - collisionDistance) * expAlpha(collision.RecoverResponsiveness, dt)
			if allowed - collisionDistance < 0.02 then
				collisionDistance = allowed
				recovering = false
			end
		else
			collisionDistance = allowed
		end
		distance = math.min(collisionDistance, zoom)
	end

	local position = shoulder - rotation.LookVector * distance
	local finalCFrame = CFrame.new(position) * rotation
	local from = blendFrom
	local blendAlpha = 1
	if from then
		local t = math.clamp((os.clock() - blendStart) / blendDuration, 0, 1)
		-- Suave al salir y al llegar (smootherstep). Bézier cúbica en forma de U invertida:
		-- sube en vertical desde el menú, cruza por arriba (sobre árboles y tejados) y baja
		-- en picado justo detrás del personaje; a mitad de vuelo mira al personaje.
		local a = t * t * t * (t * (t * 6 - 15) + 10)
		blendAlpha = a
		local p0, p3 = from.Position, finalCFrame.Position
		if not blendTop then
			blendTop = flightTop(p0, p3)
		end
		-- La curva llega a 3/4 de la altura de sus puntos de control: se suben para que la
		-- cima del vuelo pase por encima de blendTop
		local clear = math.max(blendTop :: number, math.max(p0.Y, p3.Y) + 12)
		local top = (clear - 0.125 * (p0.Y + p3.Y)) / 0.75
		local p1 = Vector3.new(p0.X, top, p0.Z)
		local p2 = Vector3.new(p3.X, top, p3.Z)
		local b = 1 - a
		local flyPosition = p0 * (b * b * b) + p1 * (3 * b * b * a) + p2 * (3 * b * a * a) + p3 * (a * a * a)
		local lookRotation = CFrame.lookAt(flyPosition, pivot).Rotation
		local flyRotation = if a < 0.5
			then from.Rotation:Lerp(lookRotation, a / 0.5)
			else lookRotation:Lerp(finalCFrame.Rotation, (a - 0.5) / 0.5)
		finalCFrame = CFrame.new(flyPosition) * flyRotation
		if t >= 1 then
			blendFrom = nil
		end
	end
	current.CFrame = finalCFrame
	current.Focus = CFrame.new(pivot)

	-- 6. FOV de sprint
	local sprinting = snapshot ~= nil and snapshot.Sprinting and snapshot.Speed > config.Movement.RunSpeed + 1
	fieldOfViewImpulse *= math.exp(-FOV_IMPULSE_DECAY * dt)
	if fieldOfViewImpulse < 0.01 then
		fieldOfViewImpulse = 0
	end
	local targetFieldOfView = cameraConfig.FieldOfView
		+ (if sprinting then cameraConfig.SprintFieldOfViewBoost else 0)
		+ fieldOfViewImpulse
	fieldOfView += (targetFieldOfView - fieldOfView) * expAlpha(cameraConfig.FieldOfViewResponsiveness, dt)
	-- Durante el vuelo de entrada el FOV va del del menú al normal (con un pico a mitad)
	local shownFieldOfView = if blendAlpha < 1 then lerp(blendFov, fieldOfView, blendAlpha) + math.sin(math.pi * blendAlpha) * 8 else fieldOfView
	if math.abs(current.FieldOfView - shownFieldOfView) > 0.01 then
		current.FieldOfView = shownFieldOfView
	end

	updateMouse(shiftEffective)
	updateFade(position)
end

return CameraController
