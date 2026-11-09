--[[
	MovementController
	Tipo: ModuleScript
	Ruta: StarterPlayer > StarterPlayerScripts > CustomMovementController > Modules > MovementController

	Qué administra y qué NO:
	  · NO sustituye la física del Humanoid ni el ControlModule de PlayerModule. WASD,
	    joystick táctil, gamepad y salto siguen llegando por la vía estándar, y el
	    movimiento es relativo a la cámara porque CameraController escribe CurrentCamera.
	  · SÍ administra Humanoid.WalkSpeed cada frame (caminar / correr / sprint, nadar,
	    multiplicadores direccionales con Shift Lock, ralentización tras caídas fuertes).
	    Con Movement.Momentum, al arrancar se camina y tras moverse un poco se acelera
	    solo hasta correr.
	    Si otro sistema necesita alterar la velocidad, usa SetSpeedMultiplier o el
	    atributo "MovementSpeedMultiplier" del personaje (puede ponerlo el servidor).
	  · SÍ normaliza Humanoid.MoveDirection si su magnitud supera 1.
	  · Calcula el estado de movimiento y lo publica en un snapshot que leen la cámara,
	    el Shift Lock y las animaciones.

	Atributos opcionales del personaje (Model), p. ej. puestos por el servidor:
	  MovementConfig.SpeedAttributes (RoleSpeedMultiplier, MovementSpeedMultiplier,
	  SlowMultiplier: se multiplican) · MovementSprintDisabled (boolean)
	  StunnedUntil (hora del servidor) / MovementLocked (boolean): no te mueves ni saltas
	  InfiniteStamina (boolean): correr no gasta energía

	Energía (MovementConfig.Stamina): esprintar la gasta; al agotarse no se puede
	esprintar hasta recuperar MinToSprint, y solo se recupera estando quieto.
	  MovementController.GetStamina() -> (actual, máximo, agotada)
	  MovementController.SpendStamina(cantidad) -> boolean (el dash la usa)

	Estados: Idle, Walk, Run, Sprint, StrafeLeft, StrafeRight, BackwardWalk, BackwardRun,
	Jump, Fall, Land, Climb, Swim, SwimIdle, Seated, Dead.
]]

local ContextActionService = game:GetService("ContextActionService")
local UserInputService = game:GetService("UserInputService")

local Modules = script.Parent
local Util = require(Modules:WaitForChild("Util"))

local MovementController = {}
MovementController.StateChanged = Util.Signal.new() -- (newState, oldState)
MovementController.Landed = Util.Signal.new() -- (intensity 0–1)

local SPRINT_ACTION = "CustomMovementSprint"
local WALK_ACTION = "CustomMovementWalk"
local GROUND_RAY_LENGTH = 3.6
local GROUND_STATES = {
	Idle = true,
	Walk = true,
	Run = true,
	Sprint = true,
	BackwardWalk = true,
	BackwardRun = true,
	StrafeLeft = true,
	StrafeRight = true,
}
local DIRECTION_SECTORS = {
	Forward = { -45, 45 },
	Right = { 45, 135 },
	Left = { -135, -45 },
}
local SECTOR_ORDER = { "Forward", "Right", "Left" }

local config
local shiftLock
local context = nil
local characterMaid = Util.Maid.new()
local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Exclude
rayParams.RespectCanCollide = true
rayParams.IgnoreWater = true

local sprintHeld = false
local sprintToggled = false
local walkHeld = false
local speedMultipliers: { [string]: number? } = {}
local currentWalkSpeed: number? = nil
local airTime = 0
local minVerticalVelocity = 0
local wasAirborne = false
local jumpedThisAir = false
local landTimer = 0
local slowdownTimer = 0
local noInputTime = 0
local lastDirection = "Forward"
local wasSprinting = false
local momentumTime = 0
local stoppedTime = 0
local lastMoveDirection = Vector3.zero
local stamina = 100
local staminaExhausted = false
local stillTime = 0
local jumpBlocked = false

local snapshot = {
	State = "Idle",
	LocomotionState = "Idle", -- igual que State pero sin "Land" (para las animaciones)
	PreviousState = "Idle",
	Gait = "Run",
	Direction = "Forward",
	Speed = 0, -- horizontal, relativa al suelo
	Speed3D = 0,
	Velocity = Vector3.zero, -- relativa al suelo
	VerticalVelocity = 0,
	LocalDirection = Vector2.zero, -- (derecha, delante) unitario en el espacio del personaje
	MoveInput = Vector3.zero,
	Grounded = true,
	AirTime = 0,
	LandImpulse = nil, -- intensidad 0–1 solo en el frame del aterrizaje
	LandIntensity = 0,
	ShiftLocked = false,
	Sprinting = false,
	MomentumProgress = 0, -- 0–1: progreso del impulso hasta correr (útil para UI)
	Stamina = 100,
	StaminaMax = 100,
	Immobilized = false,
	HoldingTool = false,
	HumanoidState = Enum.HumanoidStateType.None,
}

local function isGamepad(inputObject: InputObject): boolean
	return string.sub(inputObject.UserInputType.Name, 1, 7) == "Gamepad"
end

local function onSprintAction(_, inputState: Enum.UserInputState, inputObject: InputObject)
	local movement = config.Movement
	local mode = movement.SprintMode
	if inputObject.UserInputType == Enum.UserInputType.Touch then
		mode = "Toggle"
	elseif isGamepad(inputObject) then
		mode = movement.GamepadSprintMode
	end
	if mode == "Toggle" then
		if inputState == Enum.UserInputState.Begin then
			sprintToggled = not sprintToggled
		end
	elseif inputState == Enum.UserInputState.Begin then
		sprintHeld = true
	elseif inputState == Enum.UserInputState.End or inputState == Enum.UserInputState.Cancel then
		sprintHeld = false
	end
	return Enum.ContextActionResult.Pass
end

local function onWalkAction(_, inputState: Enum.UserInputState)
	if inputState == Enum.UserInputState.Begin then
		walkHeld = true
	elseif inputState == Enum.UserInputState.End or inputState == Enum.UserInputState.Cancel then
		walkHeld = false
	end
	return Enum.ContextActionResult.Pass
end

local function classifyDirection(right: number, forward: number, previous: string, hysteresis: number): string
	local angle = math.deg(math.atan2(right, forward)) -- 0 = delante, +90 = derecha
	local function inside(name: string, pad: number): boolean
		if name == "Backward" then
			return math.abs(angle) >= 135 - pad
		end
		local sector = DIRECTION_SECTORS[name]
		return angle >= sector[1] - pad and angle <= sector[2] + pad
	end
	if inside(previous, hysteresis) then
		return previous
	end
	for _, name in SECTOR_ORDER do
		if inside(name, 0) then
			return name
		end
	end
	return "Backward"
end

local function directionalMultiplier(rootCFrame: CFrame, moveDirection: Vector3): number
	local movement = config.Movement
	local localMove = rootCFrame:VectorToObjectSpace(moveDirection)
	local forward = -localMove.Z
	local side = math.abs(localMove.X)
	local forwardWeight = math.max(forward, 0)
	local backwardWeight = math.max(-forward, 0)
	local total = forwardWeight + backwardWeight + side
	if total < 1e-3 then
		return 1
	end
	return (forwardWeight + backwardWeight * movement.BackwardSpeedMultiplier + side * movement.StrafeSpeedMultiplier)
		/ total
end

local function resetAirState()
	airTime = 0
	minVerticalVelocity = 0
	wasAirborne = false
	jumpedThisAir = false
	landTimer = 0
	slowdownTimer = 0
end

function MovementController.Init(movementConfig, shiftLockController)
	config = movementConfig
	shiftLock = shiftLockController
	local keys = config.Keys

	local sprintKeys = {}
	for _, keyCode in keys.Sprint do
		table.insert(sprintKeys, keyCode)
	end
	for _, keyCode in keys.SprintGamepad do
		table.insert(sprintKeys, keyCode)
	end
	if config.Movement.SprintEnabled and #sprintKeys > 0 then
		ContextActionService:BindAction(SPRINT_ACTION, onSprintAction, config.Movement.TouchSprintButton, table.unpack(sprintKeys))
		if config.Movement.TouchSprintButton then
			ContextActionService:SetTitle(SPRINT_ACTION, "Sprint")
		end
	end
	if #keys.Walk > 0 then
		ContextActionService:BindAction(WALK_ACTION, onWalkAction, false, table.unpack(keys.Walk))
	end

	-- Teclas soltadas mientras la ventana no tenía el foco
	UserInputService.WindowFocusReleased:Connect(function()
		sprintHeld = false
		walkHeld = false
	end)
end

-- context: { Character, Humanoid, Root, ... }
function MovementController.BindCharacter(characterContext)
	MovementController.UnbindCharacter()
	context = characterContext
	currentWalkSpeed = nil
	lastDirection = "Forward"
	wasSprinting = false
	momentumTime = 0
	stoppedTime = 0
	lastMoveDirection = Vector3.zero
	stamina = config.Stamina and config.Stamina.Max or 100
	staminaExhausted = false
	stillTime = 0
	jumpBlocked = false
	resetAirState()
	if not config.Movement.KeepSprintToggleOnRespawn then
		sprintToggled = false
	end
	rayParams.FilterDescendantsInstances = { characterContext.Character }
	characterMaid:Give(characterContext.Humanoid.StateChanged:Connect(function(_, newState)
		if newState == Enum.HumanoidStateType.Jumping then
			jumpedThisAir = true
		end
	end))
	snapshot.State = "Idle"
	snapshot.LocomotionState = "Idle"
	snapshot.PreviousState = "Idle"
	snapshot.LandImpulse = nil
end

function MovementController.UnbindCharacter()
	characterMaid:Clean()
	context = nil
end

-- Multiplicador de velocidad nombrado (ralentizaciones, buffs…). nil lo elimina.
function MovementController.SetSpeedMultiplier(key: string, multiplier: number?)
	speedMultipliers[key] = multiplier
end

function MovementController.GetSnapshot()
	return snapshot
end

function MovementController.IsSprinting(): boolean
	return snapshot.Sprinting
end

local function infiniteStamina(): boolean
	local settings = config.Stamina
	if not settings or not settings.Enabled then
		return true
	end
	local character = context and context.Character
	return character ~= nil and character:GetAttribute(settings.InfiniteAttribute) == true
end

function MovementController.GetStamina(): (number, number, boolean)
	local settings = config.Stamina
	local max = if settings then settings.Max else 100
	return stamina, max, staminaExhausted
end

-- Gasta energía si hay suficiente (el dash). Devuelve false si no alcanza.
function MovementController.SpendStamina(amount: number): boolean
	if infiniteStamina() then
		return true
	end
	if stamina < amount then
		return false
	end
	stamina -= amount
	stillTime = 0
	return true
end

-- true si un atributo del servidor impide moverse (aturdido o cargando una habilidad)
local function isImmobilized(character: Model): boolean
	if character:GetAttribute(config.LockAttribute or "MovementLocked") == true then
		return true
	end
	local stunnedUntil = character:GetAttribute(config.StunAttribute or "StunnedUntil")
	return type(stunnedUntil) == "number" and workspace:GetServerTimeNow() < stunnedUntil
end

function MovementController.Update(dt: number)
	snapshot.LandImpulse = nil
	if not context then
		return nil
	end
	local humanoid: Humanoid = context.Humanoid
	local root: BasePart = context.Root
	local character: Model = context.Character
	if not root.Parent or not humanoid.Parent then
		return snapshot
	end

	local movement = config.Movement
	local landing = movement.Landing
	local humanoidState = humanoid:GetState()
	local dead = humanoid.Health <= 0 or humanoidState == Enum.HumanoidStateType.Dead
	local swimming = humanoidState == Enum.HumanoidStateType.Swimming
	local climbing = humanoidState == Enum.HumanoidStateType.Climbing
	local seated = humanoid.Sit or humanoidState == Enum.HumanoidStateType.Seated
	local airborne = humanoidState == Enum.HumanoidStateType.Freefall or humanoidState == Enum.HumanoidStateType.Jumping
	local grounded = humanoid.FloorMaterial ~= Enum.Material.Air

	-- Velocidad relativa al suelo (plataformas móviles no cuentan como caminar)
	local velocity = root.AssemblyLinearVelocity
	if grounded and not seated then
		local result = workspace:Raycast(root.Position, Vector3.new(0, -GROUND_RAY_LENGTH, 0), rayParams)
		if result and result.Instance:IsA("BasePart") then
			velocity -= result.Instance:GetVelocityAtPosition(result.Position)
		end
	end
	local horizontal = Vector3.new(velocity.X, 0, velocity.Z)
	local speed = horizontal.Magnitude
	local rootCFrame = root.CFrame
	local localVelocity = rootCFrame:VectorToObjectSpace(horizontal)
	local rightSpeed, forwardSpeed = localVelocity.X, -localVelocity.Z

	-- Entrada (ControlModule → Humanoid.MoveDirection). Normaliza diagonales/analógicos > 1.
	local moveDirection = humanoid.MoveDirection
	local inputMagnitude = moveDirection.Magnitude
	if inputMagnitude > 1.001 then
		moveDirection = moveDirection.Unit
		inputMagnitude = 1
		humanoid:Move(moveDirection, false)
	end
	local hasInput = inputMagnitude > 0.05
	noInputTime = if hasInput then 0 else noInputTime + dt
	if sprintToggled and movement.ToggleSprintCancelOnStop and noInputTime > 0.35 then
		sprintToggled = false
	end

	-- Aire y aterrizaje
	if airborne then
		airTime += dt
		minVerticalVelocity = math.min(minVerticalVelocity, velocity.Y)
	else
		if wasAirborne and not dead and not swimming and airTime >= landing.MinAirTime then
			local intensity = Util.LandingIntensity(-minVerticalVelocity, landing)
			snapshot.LandImpulse = intensity
			snapshot.LandIntensity = intensity
			landTimer = landing.StateDuration
			if intensity >= landing.HardLandingIntensity then
				slowdownTimer = landing.HardLandingSlowdownTime
			end
			MovementController.Landed:Fire(intensity)
		end
		airTime = 0
		minVerticalVelocity = 0
		jumpedThisAir = false
	end
	wasAirborne = airborne
	landTimer = math.max(0, landTimer - dt)
	slowdownTimer = math.max(0, slowdownTimer - dt)

	-- Impulso: solo suma mientras te mueves de verdad; en el aire se conserva
	local momentum = movement.Momentum
	if hasInput and speed > movement.IdleSpeedThreshold then
		stoppedTime = 0
		local resetAngle = momentum.ResetTurnAngle
		if resetAngle and lastMoveDirection.Magnitude > 0.05
			and lastMoveDirection.Unit:Dot(moveDirection.Unit) < math.cos(math.rad(resetAngle))
		then
			momentumTime = 0
		end
		momentumTime += dt
	elseif not airborne then
		stoppedTime += dt
		if stoppedTime > momentum.ResetAfterStopTime then
			momentumTime = 0
		end
	end
	if hasInput then
		lastMoveDirection = moveDirection
	end
	local momentumWalk = momentum.Enabled and momentumTime < momentum.RunAfterTime

	-- Dirección relativa al personaje (solo tiene sentido con Shift Lock: sin él, el
	-- personaje gira hacia donde se mueve y siempre va "hacia delante")
	local shiftLocked = shiftLock.IsEffective()
	local direction = "Forward"
	if shiftLocked and speed > movement.IdleSpeedThreshold then
		direction = classifyDirection(rightSpeed, forwardSpeed, lastDirection, movement.DirectionHysteresis)
	end
	lastDirection = direction

	-- Marcha
	local wantsWalk = walkHeld or (hasInput and inputMagnitude < movement.AnalogWalkThreshold)
	local wantsSprint = movement.SprintEnabled
		and (sprintHeld or sprintToggled)
		and character:GetAttribute("MovementSprintDisabled") ~= true
		and hasInput
		and not wantsWalk
		and (momentum.SprintSkipsMomentum or not momentumWalk)
		and not swimming
		and not climbing
		and not seated
		and not dead
	if wantsSprint and shiftLocked then
		local look = rootCFrame.LookVector
		local flatLook = Vector3.new(look.X, 0, look.Z)
		if flatLook.Magnitude > 1e-3 and flatLook.Unit:Dot(moveDirection.Unit) < math.cos(math.rad(movement.SprintMaxAngle)) then
			wantsSprint = false
		end
	end
	if wantsSprint and movement.SprintRequiresGround and airborne and not wasSprinting then
		wantsSprint = false
	end
	local immobilized = isImmobilized(character)
	if wantsSprint and (staminaExhausted or immobilized) and not infiniteStamina() then
		wantsSprint = false
	end
	local gait = if wantsSprint then "Sprint" elseif wantsWalk or momentumWalk then "Walk" else "Run"
	wasSprinting = wantsSprint

	-- WalkSpeed
	if movement.ManageWalkSpeed and not dead then
		local base = if swimming
			then movement.SwimSpeed
			elseif gait == "Sprint" then movement.SprintSpeed
			elseif gait == "Walk" then movement.WalkSpeed
			else movement.RunSpeed
		local multiplier = 1
		if shiftLocked and hasInput then
			multiplier *= directionalMultiplier(rootCFrame, moveDirection.Unit)
		end
		for _, value in speedMultipliers do
			multiplier *= value :: number
		end
		for _, attribute in config.SpeedAttributes or { "MovementSpeedMultiplier" } do
			local attributeMultiplier = character:GetAttribute(attribute)
			if type(attributeMultiplier) == "number" and attributeMultiplier >= 0 then
				multiplier *= attributeMultiplier
			end
		end
		if immobilized then
			multiplier = 0
		end
		if slowdownTimer > 0 then
			multiplier *= landing.HardLandingSpeedMultiplier
		end
		local target = base * multiplier
		local previousSpeed = currentWalkSpeed
		local newSpeed = target -- arrancar desde parado es inmediato
		if previousSpeed ~= nil and hasInput then
			local rate = movement.Deceleration
			if target > previousSpeed then
				-- Walk → Run usa la rampa (más lenta) del impulso; el sprint, la general
				rate = if gait == "Run" and momentum.Enabled then momentum.Acceleration else movement.Acceleration
			end
			newSpeed = Util.Approach(previousSpeed, target, rate * dt)
		end
		currentWalkSpeed = newSpeed
		if math.abs(humanoid.WalkSpeed - newSpeed) > 1e-3 then
			humanoid.WalkSpeed = newSpeed
		end
	end

	-- Saltar tampoco mientras estás inmovilizado
	if immobilized ~= jumpBlocked then
		jumpBlocked = immobilized
		humanoid:SetStateEnabled(Enum.HumanoidStateType.Jumping, not immobilized)
	end

	-- Energía: esprintar la gasta; solo se recupera quieto en el suelo
	local staminaSettings = config.Stamina
	if staminaSettings and staminaSettings.Enabled then
		if infiniteStamina() then
			stamina = math.min(staminaSettings.Max, stamina + staminaSettings.Regen * dt)
			staminaExhausted = false
		elseif gait == "Sprint" and hasInput and speed > movement.IdleSpeedThreshold then
			stillTime = 0
			stamina = math.max(0, stamina - staminaSettings.SprintDrain * dt)
			if stamina <= 0 then
				staminaExhausted = true
			end
		elseif not hasInput and speed < movement.IdleSpeedThreshold and grounded then
			stillTime += dt
			if stillTime >= staminaSettings.RegenDelay then
				stamina = math.min(staminaSettings.Max, stamina + staminaSettings.Regen * dt)
			end
		else
			stillTime = 0
		end
		if staminaExhausted and stamina >= staminaSettings.MinToSprint then
			staminaExhausted = false
		end
		snapshot.StaminaMax = staminaSettings.Max
	end
	snapshot.Stamina = stamina
	snapshot.Immobilized = immobilized

	-- Estado
	local locomotion
	if dead then
		locomotion = "Dead"
	elseif seated then
		locomotion = "Seated"
	elseif swimming then
		locomotion = if velocity.Magnitude > 1 then "Swim" else "SwimIdle"
	elseif climbing then
		locomotion = "Climb"
	elseif airborne then
		locomotion = if velocity.Y > 0 and jumpedThisAir then "Jump" else "Fall"
	elseif speed < movement.IdleSpeedThreshold then
		locomotion = "Idle"
	elseif direction == "Backward" then
		locomotion = if gait == "Walk" then "BackwardWalk" else "BackwardRun"
	elseif direction == "Left" then
		locomotion = "StrafeLeft"
	elseif direction == "Right" then
		locomotion = "StrafeRight"
	else
		locomotion = gait
	end
	local state = if landTimer > 0 and GROUND_STATES[locomotion] then "Land" else locomotion

	if state ~= snapshot.State then
		local previous = snapshot.State
		snapshot.PreviousState = previous
		snapshot.State = state
		MovementController.StateChanged:Fire(state, previous)
		if config.Debug.PrintStateChanges then
			Util.Print(("Estado: %s → %s"):format(previous, state))
		end
	end
	snapshot.LocomotionState = locomotion
	snapshot.Gait = gait
	snapshot.Direction = direction
	snapshot.Speed = speed
	snapshot.Speed3D = velocity.Magnitude
	snapshot.Velocity = velocity
	snapshot.VerticalVelocity = velocity.Y
	snapshot.LocalDirection = if speed > 1e-3 then Vector2.new(rightSpeed / speed, forwardSpeed / speed) else Vector2.zero
	snapshot.MoveInput = moveDirection
	snapshot.Grounded = grounded
	snapshot.AirTime = airTime
	snapshot.ShiftLocked = shiftLocked
	snapshot.Sprinting = gait == "Sprint"
	snapshot.MomentumProgress = if momentum.Enabled
		then math.clamp(momentumTime / math.max(momentum.RunAfterTime, 1e-3), 0, 1)
		else 1
	snapshot.HoldingTool = character:FindFirstChildOfClass("Tool") ~= nil
	snapshot.HumanoidState = humanoidState
	return snapshot
end

return MovementController
