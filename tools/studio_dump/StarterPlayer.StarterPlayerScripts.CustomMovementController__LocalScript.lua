--[[
	CustomMovementController
	Tipo: LocalScript
	Ruta: StarterPlayer > StarterPlayerScripts > CustomMovementController
	Hijos: Folder "Modules" con los ModuleScripts del sistema.

	Punto de entrada del cliente. Se ejecuta UNA vez por sesión (StarterPlayerScripts no
	se reinicia al reaparecer), inicializa los módulos, gestiona el ciclo de vida del
	personaje y fija el orden de actualización de cada frame:

	  RenderStep (prioridad Camera + 1)
	    1. ShiftLockController.Update       estado efectivo + transición
	    2. CameraController.Update          ÚNICO escritor de CurrentCamera y MouseBehavior
	    3. ShiftLockController.ApplyOrientation   AlignOrientation hacia el yaw final
	    4. CrosshairController.Update       visibilidad del punto
	  PreSimulation (después del Animator, antes de la física)
	    5. DashController.Update            curva de velocidad del dash
	    6. MovementController.Update        WalkSpeed + estado → snapshot
	    7. AnimationController.Step         poses/tracks locales y remotos

	Otros LocalScripts pueden usar la API de los módulos con require, p. ej.:
	  local Modules = Players.LocalPlayer.PlayerScripts.CustomMovementController.Modules
	  require(Modules.ShiftLockController).RequestMouseRelease("MiMenu", true)
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local SettingsFolder = game:GetService("ReplicatedStorage"):WaitForChild("Settings")

local player = Players.LocalPlayer
local Modules = script:WaitForChild("Modules")
local MovementConfig = require(SettingsFolder:WaitForChild("MovementConfig"))

local Util = require(Modules:WaitForChild("Util"))
local R6Rig = require(Modules:WaitForChild("R6Rig"))
local ShiftLockController = require(Modules:WaitForChild("ShiftLockController"))
local CameraController = require(Modules:WaitForChild("CameraController"))
local CrosshairController = require(Modules:WaitForChild("CrosshairController"))
local MovementController = require(Modules:WaitForChild("MovementController"))
local AnimationController = require(Modules:WaitForChild("AnimationController"))
local DashController = require(Modules:WaitForChild("DashController"))

local RENDER_STEP_NAME = "CustomMovementCamera"

-- Evita dos controladores a la vez (p. ej. una copia duplicada del LocalScript)
if player:GetAttribute("CustomMovementControllerRunning") then
	Util.Warn("Ya hay un CustomMovementController en ejecución; esta copia no se inicia.")
	return
end
player:SetAttribute("CustomMovementControllerRunning", true)

ShiftLockController.Init(MovementConfig)
CameraController.Init(MovementConfig, ShiftLockController)
CrosshairController.Init(MovementConfig)
MovementController.Init(MovementConfig, ShiftLockController)
AnimationController.Init(MovementConfig)
DashController.Init(MovementConfig, ShiftLockController, AnimationController)

MovementController.Landed:Connect(function(intensity: number)
	CameraController.OnLanded(intensity)
end)
DashController.Dashed:Connect(function(_direction, _directionName, options)
	-- Ajustes > Efectos de cámara apagado: sin golpe de FOV
	if MovementConfig.Camera.Effects == false then
		return
	end
	local kick = options and options.FieldOfViewKick or MovementConfig.Dash.FieldOfViewKick or 0
	CameraController.AddFieldOfViewImpulse(kick)
end)

--------------------------------------------------------------------------------
-- Ciclo de vida del personaje
--------------------------------------------------------------------------------
local bindGeneration = 0
local boundCharacter: Model? = nil

local function unbindCharacter()
	bindGeneration += 1
	boundCharacter = nil
	AnimationController.UnbindLocalCharacter()
	DashController.UnbindCharacter()
	MovementController.UnbindCharacter()
	ShiftLockController.UnbindCharacter()
	CameraController.UnbindCharacter()
end

local function bindCharacter(character: Model)
	unbindCharacter()
	boundCharacter = character
	local generation = bindGeneration
	local function stale(): boolean
		return generation ~= bindGeneration or player.Character ~= character
	end

	local humanoid = character:WaitForChild("Humanoid", 10)
	local root = character:WaitForChild("HumanoidRootPart", 10)
	if stale() then
		return
	end
	if not (humanoid and humanoid:IsA("Humanoid") and root and root:IsA("BasePart")) then
		Util.Warn("El personaje no tiene Humanoid/HumanoidRootPart válidos; el controlador no se enlaza.")
		return
	end

	local rig, rigError = R6Rig.WaitForRig(character, 10)
	if stale() then
		return
	end
	if not rig then
		Util.Warn(
			"Rig R6 no válido (" .. tostring(rigError) .. "). Las animaciones quedan desactivadas para este personaje. "
				.. "Comprueba Configuración del juego > Avatar > R6."
		)
	end

	local animator = humanoid:FindFirstChildOfClass("Animator") or humanoid:WaitForChild("Animator", 5)
	if stale() then
		return
	end

	local context = {
		Character = character,
		Humanoid = humanoid,
		Root = root,
		Head = character:FindFirstChild("Head"),
		Rig = rig,
		Animator = if animator and animator:IsA("Animator") then animator else nil,
	}
	CameraController.BindCharacter(context)
	ShiftLockController.BindCharacter(context)
	MovementController.BindCharacter(context)
	AnimationController.BindLocalCharacter(context)
	DashController.BindCharacter(context)
end

player.CharacterAdded:Connect(bindCharacter)
player.CharacterRemoving:Connect(function(character)
	if character == boundCharacter then
		unbindCharacter()
	end
end)

--------------------------------------------------------------------------------
-- Bucle por frame. Cada fase va protegida: un error se avisa una sola vez en lugar
-- de inundar la consola cada frame.
--------------------------------------------------------------------------------
local snapshot = nil

local function protected(label: string, callback: (...any) -> ...any, ...)
	local ok, result = pcall(callback, ...)
	if not ok then
		Util.WarnOnce(label .. tostring(result), ("Error en %s: %s"):format(label, tostring(result)))
		return nil
	end
	return result
end

CameraController.Start()

RunService:BindToRenderStep(RENDER_STEP_NAME, Enum.RenderPriority.Camera.Value + 1, function(dt: number)
	protected("ShiftLockController.Update", ShiftLockController.Update, dt)
	protected("CameraController.Update", CameraController.Update, dt, snapshot)
	protected("ShiftLockController.ApplyOrientation", ShiftLockController.ApplyOrientation, CameraController.GetYaw(), snapshot)
	protected("CrosshairController.Update", CrosshairController.Update, ShiftLockController.IsEffective())
end)

local simulationConnection = RunService.PreSimulation:Connect(function(dt: number)
	protected("DashController.Update", DashController.Update, dt)
	snapshot = protected("MovementController.Update", MovementController.Update, dt)
	protected("AnimationController.Step", AnimationController.Step, dt, snapshot)
end)

if player.Character then
	task.spawn(bindCharacter, player.Character)
end

-- Limpieza completa si el script se destruye (no ocurre en uso normal)
script.Destroying:Connect(function()
	RunService:UnbindFromRenderStep(RENDER_STEP_NAME)
	simulationConnection:Disconnect()
	unbindCharacter()
	CameraController.Stop()
	CrosshairController.Destroy()
	player:SetAttribute("CustomMovementControllerRunning", nil)
end)
