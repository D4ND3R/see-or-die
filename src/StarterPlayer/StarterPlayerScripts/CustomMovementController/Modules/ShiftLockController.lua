--[[
	ShiftLockController
	Tipo: ModuleScript
	Ruta: StarterPlayer > StarterPlayerScripts > CustomMovementController > Modules > ShiftLockController

	Shift Lock propio, independiente del MouseLockController de PlayerModule.

	Responsabilidades:
	  · Estado del Shift Lock (activo / efectivo / transición 0–1 para la cámara).
	  · Tecla configurable mediante ContextActionService con prioridad High y Sink,
	    para que el Shift Lock predeterminado nunca reciba la tecla.
	  · Orientar el personaje hacia el yaw de la cámara con un AlignOrientation
	    (Humanoid.AutoRotate = false mientras está activo). No se escribe
	    HumanoidRootPart.CFrame, así que la física del personaje no se altera.
	  · Peticiones de liberación del ratón para interfaces (RequestMouseRelease).

	NO escribe en la cámara ni en UserInputService.MouseBehavior: de eso se encarga
	únicamente CameraController, que consulta IsEffective() / GetBlend().
]]

local Players = game:GetService("Players")
local ContextActionService = game:GetService("ContextActionService")
local GuiService = game:GetService("GuiService")

local Modules = script.Parent
local Util = require(Modules:WaitForChild("Util"))

local ShiftLockController = {}
ShiftLockController.Changed = Util.Signal.new() -- (active: boolean)

local ACTION_NAME = "CustomShiftLockToggle"

local player = Players.LocalPlayer
local config
local active = false
local effective = false
local blend = 0
local releaseTokens: { [string]: boolean? } = {}
-- Otros sistemas que necesitan el Shift Lock aunque el jugador no lo haya activado
-- (primera persona): el cuerpo gira con la cámara y el ratón va al centro
local forceTokens: { [string]: boolean? } = {}
local context = nil
local characterMaid = Util.Maid.new()
local align: AlignOrientation? = nil
local rotating = false

-- Estados en los que la física manda (ragdoll, empujones...): el AlignOrientation con
-- torque infinito mantendría al personaje de pie y peleando contra ellos.
local PHYSICS_STATES = {
	[Enum.HumanoidStateType.Physics] = true,
	[Enum.HumanoidStateType.Ragdoll] = true,
	[Enum.HumanoidStateType.FallingDown] = true,
	[Enum.HumanoidStateType.GettingUp] = true,
	[Enum.HumanoidStateType.PlatformStanding] = true,
}

local function stateAllowsRotation(snapshot): boolean
	if not context or context.Humanoid.Health <= 0 or context.Humanoid.PlatformStand then
		return false
	end
	if PHYSICS_STATES[context.Humanoid:GetState()] then
		return false
	end
	local shiftLock = config.ShiftLock
	local state = snapshot and snapshot.State
	if state == "Dead" then
		return false
	elseif state == "Seated" then
		return shiftLock.AllowWhileSeated
	elseif state == "Climb" then
		return shiftLock.AllowWhileClimbing
	elseif state == "Swim" or state == "SwimIdle" then
		return shiftLock.AllowWhileSwimming
	end
	return true
end

local function stopRotating()
	if not rotating then
		return
	end
	rotating = false
	if align then
		align.Enabled = false
	end
	if context and context.Humanoid.Parent then
		context.Humanoid.AutoRotate = true
	end
end

function ShiftLockController.Init(movementConfig)
	config = movementConfig
	local shiftLock = config.ShiftLock
	active = shiftLock.Enabled and shiftLock.StartActive

	-- Si StarterPlayer.EnableMouseLockOption ya está desactivado no hay nada que hacer
	-- (un LocalScript no siempre puede cambiar DevEnableMouseLock).
	if shiftLock.DisableDefaultMouseLock and player.DevEnableMouseLock then
		local ok, err = pcall(function()
			player.DevEnableMouseLock = false
		end)
		if not ok then
			Util.Warn(
				"No se pudo desactivar Player.DevEnableMouseLock (" .. tostring(err) .. "). "
					.. "Desactiva StarterPlayer.EnableMouseLockOption en Studio."
			)
		end
	end

	if not shiftLock.Enabled then
		return
	end
	local keys = {}
	for _, keyCode in config.Keys.ShiftLock do
		table.insert(keys, keyCode)
	end
	for _, keyCode in config.Keys.ShiftLockGamepad do
		table.insert(keys, keyCode)
	end
	if #keys == 0 then
		Util.Warn("No hay teclas configuradas para el Shift Lock.")
		return
	end
	ContextActionService:BindActionAtPriority(ACTION_NAME, function(_, inputState)
		if inputState == Enum.UserInputState.Begin then
			ShiftLockController.Toggle()
		end
		return Enum.ContextActionResult.Sink
	end, shiftLock.TouchButton, Enum.ContextActionPriority.High.Value, table.unpack(keys))
	if shiftLock.TouchButton then
		ContextActionService:SetTitle(ACTION_NAME, "Lock")
	end
end

function ShiftLockController.SetActive(value: boolean)
	local newValue = value and config.ShiftLock.Enabled
	if active == newValue then
		return
	end
	active = newValue
	ShiftLockController.Changed:Fire(active)
end

function ShiftLockController.Toggle()
	ShiftLockController.SetActive(not active)
end

-- Estado elegido por el jugador.
function ShiftLockController.IsActive(): boolean
	return active
end

-- Fuerza el Shift Lock mientras exista algún token (p. ej. "FirstPerson").
function ShiftLockController.SetForced(token: string, forced: boolean)
	forceTokens[token] = if forced then true else nil
end

-- Activo (o forzado) y sin interfaces/menú que necesiten el ratón libre.
function ShiftLockController.IsEffective(): boolean
	return effective
end

-- Transición suave 0–1 (desplazamiento lateral de la cámara).
function ShiftLockController.GetBlend(): number
	return blend
end

-- Para interfaces: mientras exista algún token, el ratón queda libre y el Shift Lock en pausa.
-- Ej.: ShiftLockController.RequestMouseRelease("Inventario", true)
function ShiftLockController.RequestMouseRelease(token: string, released: boolean)
	releaseTokens[token] = if released then true else nil
end

function ShiftLockController.IsMouseReleased(): boolean
	return next(releaseTokens) ~= nil or GuiService.MenuIsOpen
end

function ShiftLockController.BindCharacter(characterContext)
	ShiftLockController.UnbindCharacter()
	context = characterContext

	local attachment = Instance.new("Attachment")
	attachment.Name = "CustomShiftLockAttachment"
	attachment.Parent = characterContext.Root

	local newAlign = Instance.new("AlignOrientation")
	newAlign.Name = "CustomShiftLockAlign"
	newAlign.Mode = Enum.OrientationAlignmentMode.OneAttachment
	newAlign.Attachment0 = attachment
	newAlign.RigidityEnabled = false
	newAlign.Responsiveness = config.ShiftLock.RotationResponsiveness
	newAlign.MaxTorque = config.ShiftLock.MaxTorque
	newAlign.MaxAngularVelocity = math.huge
	newAlign.Enabled = false
	newAlign.Parent = characterContext.Root

	characterMaid:Give(attachment)
	characterMaid:Give(newAlign)
	align = newAlign
	rotating = false

	if not config.ShiftLock.KeepStateOnRespawn then
		ShiftLockController.SetActive(config.ShiftLock.StartActive)
	end
end

function ShiftLockController.UnbindCharacter()
	stopRotating()
	characterMaid:Clean()
	align = nil
	context = nil
end

-- 1.ª fase del frame (antes de la cámara): estado efectivo y transición.
function ShiftLockController.Update(dt: number)
	effective = (active or next(forceTokens) ~= nil) and not ShiftLockController.IsMouseReleased()
	local target = if effective then 1 else 0
	blend += (target - blend) * Util.ExpAlpha(config.ShiftLock.TransitionResponsiveness, dt)
	if math.abs(target - blend) < 1e-3 then
		blend = target
	end
end

-- 2.ª fase del frame (después de la cámara): orienta el personaje con el yaw final.
function ShiftLockController.ApplyOrientation(cameraYaw: number, snapshot)
	if effective and align and stateAllowsRotation(snapshot) then
		align.CFrame = CFrame.Angles(0, cameraYaw, 0)
		if not rotating then
			rotating = true
			context.Humanoid.AutoRotate = false
			align.Enabled = true
		end
	else
		stopRotating()
	end
end

return ShiftLockController
