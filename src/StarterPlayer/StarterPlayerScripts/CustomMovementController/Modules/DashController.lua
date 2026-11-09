--[[
	DashController
	Tipo: ModuleScript
	Ruta: StarterPlayer > StarterPlayerScripts > CustomMovementController > Modules > DashController

	Impulsos del personaje local en cualquier dirección (MovementConfig.Dash). Lo usan el
	dash del movimiento (tecla E) y las habilidades Supersalto y Embestida, todo desde
	AbilitiesClient.

	  · Dirección: la de la entrada de movimiento (Humanoid.MoveDirection, relativa a la
	    cámara). Sin entrada, hacia delante (la cámara con Shift Lock, el personaje sin él).
	  · Física: un LinearVelocity en modo plano (solo X/Z, la gravedad sigue actuando) con
	    fuerza limitada a masa * ForceFactor, así que no lanza a otros jugadores.
	  · Animación: clip de dash de la dirección (AnimatorModule.PlayLocalDash).

	Aquí NO hay cooldown, tecla, energía, red ni sonido: de eso se encarga AbilitiesClient,
	que valida con el servidor y reproduce los efectos.

	Un golpe con empujón (atributo HitStamp), un aturdimiento (StunnedUntil) o quedarse
	bloqueado (MovementLocked / Frozen) cortan el impulso en seco: si no, la fuerza del
	dash o del slide anulaba el empujón y el aturdimiento.

	Arma durante el impulso: si llevas un arma equipada se guarda al empezar y se vuelve a
	equipar al terminar (también si lo corta un golpe). Sacarla a mitad del impulso la deja
	guardada para el final. Mientras está guardada el personaje tiene el atributo local
	"WeaponStashed" (WeaponSlotClient no suena por ese cambio).
]]

local Players = game:GetService("Players")

local Modules = script.Parent
local Util = require(Modules:WaitForChild("Util"))

local DashController = {}
-- (direction: Vector3, directionName: string, options: DashOptions?)
DashController.Dashed = Util.Signal.new()

export type DashOptions = {
	Speed: number?, -- studs/s al empezar (por defecto MovementConfig.Dash.Speed)
	Duration: number?,
	EndSpeedFraction: number?,
	ForwardOnly: boolean?, -- ignora la entrada de movimiento: siempre hacia donde mira
	Vertical: number?, -- velocidad vertical inicial (saltos)
	Animation: boolean?, -- false = sin clip de dash
	FieldOfViewKick: number?,
}

local BLOCKED_STATES = {
	[Enum.HumanoidStateType.Dead] = true,
	[Enum.HumanoidStateType.Seated] = true,
	[Enum.HumanoidStateType.Climbing] = true,
	[Enum.HumanoidStateType.Swimming] = true,
	[Enum.HumanoidStateType.Physics] = true,
	[Enum.HumanoidStateType.Ragdoll] = true,
	[Enum.HumanoidStateType.FallingDown] = true,
	[Enum.HumanoidStateType.PlatformStanding] = true,
	[Enum.HumanoidStateType.GettingUp] = true,
}
local AIR_STATES = {
	[Enum.HumanoidStateType.Freefall] = true,
	[Enum.HumanoidStateType.Jumping] = true,
}

local config
local shiftLock
local animation
local context = nil
local active = nil -- { Constraint, Attachment, Direction, Elapsed, Speed, Duration, EndSpeedFraction }

local function flat(vector: Vector3): Vector3?
	local horizontal = Vector3.new(vector.X, 0, vector.Z)
	if horizontal.Magnitude < 1e-3 then
		return nil
	end
	return horizontal.Unit
end

-- "Forward" | "Back" | "Left" | "Right" relativo a hacia dónde mira el personaje
local function classify(rootCFrame: CFrame, direction: Vector3): string
	local localDirection = rootCFrame:VectorToObjectSpace(direction)
	local angle = math.deg(math.atan2(localDirection.X, -localDirection.Z))
	if math.abs(angle) <= 45 then
		return "Forward"
	elseif math.abs(angle) >= 135 then
		return "Back"
	elseif angle > 0 then
		return "Right"
	end
	return "Left"
end

-- true si algo debe cortar el impulso (golpe recibido después de empezar, aturdido...)
local function interrupted(dash): boolean
	local character = context and context.Character
	if not character then
		return true
	end
	if character:GetAttribute("HitStamp") ~= dash.HitStamp then
		return true
	end
	if character:GetAttribute("MovementLocked") == true or character:GetAttribute("Frozen") == true then
		return true
	end
	local stunnedUntil = character:GetAttribute(config.StunAttribute or "StunnedUntil")
	return type(stunnedUntil) == "number" and workspace:GetServerTimeNow() < stunnedUntil
end

local STASH_ATTRIBUTE = "WeaponStashed"

-- Guarda el arma equipada durante el impulso (la vuelve a sacar restoreWeapon)
local function stashWeapon(dash)
	local character = context and context.Character
	local humanoid: Humanoid? = context and context.Humanoid
	local tool = character and character:FindFirstChildOfClass("Tool")
	if not tool or not humanoid then
		return
	end
	dash.StashedTool = tool
	character:SetAttribute(STASH_ATTRIBUTE, true)
	humanoid:UnequipTools()
end

local function restoreWeapon(dash)
	if dash.StashConnection then
		dash.StashConnection:Disconnect()
	end
	local tool: Tool? = dash.StashedTool
	local character = context and context.Character
	local humanoid: Humanoid? = context and context.Humanoid
	if not tool or not character then
		return
	end
	local backpack = Players.LocalPlayer:FindFirstChildOfClass("Backpack")
	if humanoid and humanoid.Health > 0 and backpack and tool.Parent == backpack and not character:FindFirstChildOfClass("Tool") then
		humanoid:EquipTool(tool)
	end
	-- Un momento después, para que WeaponSlotClient vea el cambio aún marcado
	task.delay(0.1, function()
		if not active or active.StashedTool == nil then
			character:SetAttribute(STASH_ATTRIBUTE, nil)
		end
	end)
end

local function endDash()
	local dash = active
	if not dash then
		return
	end
	active = nil
	if dash.Constraint then
		dash.Constraint:Destroy()
	end
	if dash.Attachment then
		dash.Attachment:Destroy()
	end
	restoreWeapon(dash)
end

function DashController.Init(movementConfig, shiftLockController, animationController)
	config = movementConfig
	shiftLock = shiftLockController
	animation = animationController
end

function DashController.BindCharacter(characterContext)
	DashController.UnbindCharacter()
	context = characterContext
end

function DashController.UnbindCharacter()
	endDash()
	context = nil
end

function DashController.IsDashing(): boolean
	return active ~= nil
end

-- true si el personaje puede hacer un impulso ahora mismo (vivo, de pie o en el aire...).
function DashController.CanDash(): boolean
	local dash = config and config.Dash
	if not dash or not dash.Enabled or not context or active then
		return false
	end
	local humanoid: Humanoid = context.Humanoid
	local root: BasePart = context.Root
	if not humanoid.Parent or not root.Parent or humanoid.Health <= 0 or humanoid.PlatformStand then
		return false
	end
	local state = humanoid:GetState()
	if BLOCKED_STATES[state] or humanoid.Sit or root.Anchored then
		return false
	end
	if not dash.AllowInAir and AIR_STATES[state] then
		return false
	end
	return true
end

-- Hace el impulso. Devuelve (true, nombreDeDirección) o false si no se pudo.
function DashController.TryDash(options: DashOptions?): (boolean, string?)
	if not DashController.CanDash() then
		return false, nil
	end
	local dash = config.Dash
	local settings: DashOptions = options or {}
	local humanoid: Humanoid = context.Humanoid
	local root: BasePart = context.Root

	-- Dirección: entrada de movimiento o, sin ella, hacia delante
	local shiftLocked = shiftLock.IsEffective()
	local camera = workspace.CurrentCamera
	local direction = if settings.ForwardOnly then nil else flat(humanoid.MoveDirection)
	if not direction then
		if shiftLocked and camera then
			direction = flat(camera.CFrame.LookVector)
		end
		direction = direction or flat(root.CFrame.LookVector) or Vector3.new(0, 0, -1)
	end
	local dashDirection: Vector3 = direction :: Vector3

	local directionName
	if not shiftLocked and dash.FaceDirectionWithoutShiftLock then
		-- Sin Shift Lock el personaje se gira hacia el dash
		root.CFrame = CFrame.lookAt(root.Position, root.Position + dashDirection)
		directionName = "Forward"
	else
		directionName = classify(root.CFrame, dashDirection)
	end

	local speed = settings.Speed or dash.Speed
	local attachment = Instance.new("Attachment")
	attachment.Name = "CustomDashAttachment"
	attachment.Parent = root
	local constraint = Instance.new("LinearVelocity")
	constraint.Name = "CustomDashVelocity"
	constraint.Attachment0 = attachment
	constraint.RelativeTo = Enum.ActuatorRelativeTo.World
	constraint.VelocityConstraintMode = Enum.VelocityConstraintMode.Plane
	constraint.PrimaryTangentAxis = Vector3.xAxis
	constraint.SecondaryTangentAxis = Vector3.zAxis
	constraint.ForceLimitMode = Enum.ForceLimitMode.Magnitude
	constraint.MaxForce = root.AssemblyMass * (dash.ForceFactor or 1500)
	constraint.PlaneVelocity = Vector2.new(dashDirection.X, dashDirection.Z) * speed
	constraint.Parent = root

	if settings.Vertical then
		humanoid:ChangeState(Enum.HumanoidStateType.Jumping)
		local velocity = root.AssemblyLinearVelocity
		root.AssemblyLinearVelocity = Vector3.new(velocity.X, settings.Vertical, velocity.Z)
	end

	active = {
		Constraint = constraint,
		Attachment = attachment,
		Direction = dashDirection,
		Elapsed = 0,
		Speed = speed,
		Duration = settings.Duration or dash.Duration,
		EndSpeedFraction = settings.EndSpeedFraction or dash.EndSpeedFraction,
		HitStamp = context.Character and context.Character:GetAttribute("HitStamp"),
		StashedTool = nil,
		StashConnection = nil,
	}
	local newDash = active
	stashWeapon(newDash)
	-- Sacar el arma a mitad del impulso: se guarda otra vez y sale al terminar
	local character = context.Character
	if character then
		newDash.StashConnection = character.ChildAdded:Connect(function(child)
			if child:IsA("Tool") and active == newDash then
				newDash.StashedTool = child
				character:SetAttribute(STASH_ATTRIBUTE, true)
				task.defer(function()
					if active == newDash and child.Parent == character then
						humanoid:UnequipTools()
					end
				end)
			end
		end)
	end

	if settings.Animation ~= false then
		animation.PlayLocalDash(directionName)
	end
	DashController.Dashed:Fire(dashDirection, directionName, options)
	return true, directionName
end

-- PreSimulation: curva de velocidad (empieza en Speed y termina en Speed * EndSpeedFraction).
function DashController.Update(dt: number)
	local dash = active
	if not dash then
		return
	end
	local root = context and context.Root
	local humanoid = context and context.Humanoid
	if not root or not root.Parent or not humanoid or humanoid.Health <= 0 or not dash.Constraint.Parent then
		endDash()
		return
	end
	dash.Elapsed += dt
	local progress = dash.Elapsed / math.max(dash.Duration, 0.01)
	if progress >= 1 or BLOCKED_STATES[humanoid:GetState()] or interrupted(dash) then
		endDash()
		return
	end
	local speed = dash.Speed * Util.Lerp(1, dash.EndSpeedFraction, progress * progress)
	dash.Constraint.PlaneVelocity = Vector2.new(dash.Direction.X, dash.Direction.Z) * speed
end

return DashController
