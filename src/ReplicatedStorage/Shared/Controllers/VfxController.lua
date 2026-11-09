--!strict
--[[
	VfxController
	Tipo: ModuleScript (solo cliente)
	Ruta: ReplicatedStorage > Shared > Controllers > VfxController

	Efectos de partículas del juego (dash, silbido, eco, golpes, eliminación...).

	Las plantillas son instancias editables en Studio:
	  ReplicatedStorage > Assets > VFX > Gameplay > <Efecto> (Part invisible)
	    Layer1, Layer2... (Attachment)
	      <ParticleEmitter> con los atributos EmitCount y EmitDelay

	Cada reproducción clona la plantilla en el cliente, emite cada capa con su retardo y
	la borra al terminar (atributo CleanupAfter de la Part). Las crea tools/ui/build_ui.luau
	a partir del pack ECHO; puedes retocar colores, tamaños o cantidades en Studio.

	  VfxController.Play(id, at, options?)  at: CFrame | Vector3 | BasePart
	  options: { Follow = true (sigue a la BasePart), Scale = número, Direction = Vector3 }
	  Devuelve una función para cancelar el efecto (o nil si no existe).
]]

local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

export type Options = {
	Follow: boolean?,
	Scale: number?,
	Direction: Vector3?,
}

local VfxController = {}

local MAX_ACTIVE = 24
local active = 0
local enabled = true -- Ajustes > Efectos visuales
local library: Instance? = nil
local container: Folder? = nil
local warned: { [string]: boolean } = {}

local function getLibrary(): Instance?
	if library and library.Parent then
		return library
	end
	local assets = ReplicatedStorage:FindFirstChild("Assets")
	local vfx = assets and assets:FindFirstChild("VFX")
	library = vfx and vfx:FindFirstChild("Gameplay")
	return library
end

local function getContainer(): Folder
	if container and container.Parent then
		return container
	end
	local folder = Instance.new("Folder")
	folder.Name = "LocalVfx"
	folder.Parent = workspace
	container = folder
	return folder
end

local function scaleSequence(sequence: NumberSequence, factor: number): NumberSequence
	local keypoints = {}
	for _, keypoint in sequence.Keypoints do
		table.insert(keypoints, NumberSequenceKeypoint.new(keypoint.Time, keypoint.Value * factor, keypoint.Envelope * factor))
	end
	return NumberSequence.new(keypoints)
end

-- CFrame de colocación: con Direction, el eje Y de la plantilla (EmissionDirection Top)
-- apunta hacia esa dirección.
local function placement(at: CFrame | Vector3 | BasePart, direction: Vector3?): CFrame
	local base: CFrame
	if typeof(at) == "CFrame" then
		base = at
	elseif typeof(at) == "Vector3" then
		base = CFrame.new(at)
	else
		base = at.CFrame
	end
	if direction and direction.Magnitude > 1e-3 then
		local up = direction.Unit
		local reference = if math.abs(up.Y) > 0.95 then Vector3.xAxis else Vector3.yAxis
		local right = reference:Cross(up).Unit
		return CFrame.fromMatrix(base.Position, right, up)
	end
	return base
end

-- Ajustes: con los efectos visuales apagados, Play no hace nada
function VfxController.IsEnabled(): boolean
	return enabled
end

function VfxController.SetEnabled(value: boolean)
	enabled = value
end

function VfxController.Play(effectId: string, at: CFrame | Vector3 | BasePart, options: Options?): (() -> ())?
	if not enabled then
		return nil
	end
	local source = getLibrary()
	local template = source and source:FindFirstChild(effectId, true)
	if not template or not template:IsA("BasePart") then
		if not warned[effectId] then
			warned[effectId] = true
			warn(("[VfxController] No existe el efecto %s en ReplicatedStorage.Assets.VFX.Gameplay"):format(effectId))
		end
		return nil
	end
	if active >= MAX_ACTIVE then
		return nil
	end
	local opts: Options = options or {}
	local clone = template:Clone()
	clone.Anchored = true
	clone.CanCollide = false
	clone.CanQuery = false
	clone.CanTouch = false
	clone.Transparency = 1
	clone.CFrame = placement(at, opts.Direction)
	local scale = opts.Scale or 1

	local duration = 0
	local cancelled = false
	local emitters: { ParticleEmitter } = {}
	for _, descendant in clone:GetDescendants() do
		if descendant:IsA("ParticleEmitter") then
			descendant.Enabled = false
			if scale ~= 1 then
				descendant.Size = scaleSequence(descendant.Size, scale)
				descendant.Speed = NumberRange.new(descendant.Speed.Min * scale, descendant.Speed.Max * scale)
			end
			table.insert(emitters, descendant)
			local delay = descendant:GetAttribute("EmitDelay")
			duration = math.max(duration, (if type(delay) == "number" then delay else 0) + descendant.Lifetime.Max)
		end
	end
	local cleanupAfter = clone:GetAttribute("CleanupAfter")
	if type(cleanupAfter) == "number" then
		duration = math.max(duration, cleanupAfter)
	end
	clone.Parent = getContainer()
	active += 1

	for _, emitter in emitters do
		local count = emitter:GetAttribute("EmitCount")
		local delay = emitter:GetAttribute("EmitDelay")
		local amount = if type(count) == "number" then count else 1
		local wait = if type(delay) == "number" then delay else 0
		if wait <= 0 then
			emitter:Emit(amount)
		else
			task.delay(wait, function()
				if not cancelled and emitter.Parent then
					emitter:Emit(amount)
				end
			end)
		end
	end

	local follow: RBXScriptConnection? = nil
	if opts.Follow and typeof(at) == "Instance" then
		local target = at
		follow = RunService.RenderStepped:Connect(function()
			if target.Parent then
				clone.CFrame = placement(target, opts.Direction)
			end
		end)
	end

	local function cancel()
		if cancelled then
			return
		end
		cancelled = true
		active -= 1
		if follow then
			follow:Disconnect()
		end
		clone:Destroy()
	end
	task.delay(duration + 0.2, cancel)
	return cancel
end

-- true si existe la plantilla de ese efecto.
function VfxController.Has(effectId: string): boolean
	local source = getLibrary()
	local template = source and source:FindFirstChild(effectId, true)
	return template ~= nil and template:IsA("BasePart")
end

return VfxController
