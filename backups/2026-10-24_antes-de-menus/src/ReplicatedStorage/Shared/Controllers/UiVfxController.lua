--!strict
--[[
	UiVfxController
	Tipo: ModuleScript (solo cliente)
	Ruta: ReplicatedStorage > Shared > Controllers > UiVfxController

	Efectos de la interfaz:
	  · Partículas en pantalla (presets de UiEffectData, pack ECHO) dibujadas con
	    ImageLabels sobre StarterGui > UiEffectsGui > Overlay (los ParticleEmitter no se
	    ven en un ScreenGui).
	  · Animaciones con tweens: rebote, sacudida, latido, abrir/cerrar paneles.
	  · BindButton: foco y pulsación de un botón con su efecto y su sonido.

	  UiVfxController.Burst(id, at, options?)   at: GuiObject (su centro) | Vector2 (píxeles)
	  UiVfxController.Pop(gui, strength?)       rebote de escala
	  UiVfxController.Shake(gui)                sacudida horizontal (acción denegada)
	  UiVfxController.Pulse(gui)                latido continuo; devuelve función para parar
	  UiVfxController.OpenPanel(panel) / ClosePanel(panel)
	  UiVfxController.BindButton(button, options?)  options: { Sound = false, Hover = false }
	  UiVfxController.AutoBind(root)    todos los botones de root (y los que aparezcan)
	                                    reciben efecto al tocarlos; un botón con el
	                                    atributo UiFx = false se salta

	Respeta GuiService.ReducedMotionEnabled (menos partículas y sin movimiento).
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local GuiService = game:GetService("GuiService")
local TweenService = game:GetService("TweenService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Modules = ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Modules")
local UiEffectData = require(Modules:WaitForChild("UiEffectData")) :: any
local AssetIds = require(Modules:WaitForChild("AssetIds"))
local SfxController = require(script.Parent:WaitForChild("SfxController"))

export type BurstOptions = {
	Scale: number?,
	ZIndex: number?,
	MaxParticles: number?,
}

export type ButtonOptions = {
	Sound: boolean?,
	Hover: boolean?,
	PressEffect: string?,
}

type Particle = {
	Image: ImageLabel,
	Layer: any,
	Life: number,
	Velocity: Vector2,
	Rotation: number,
	Spin: number,
}

local UiVfxController = {}

local player = Players.LocalPlayer
local MAX_ACTIVE_BURSTS = 6
local activeBursts = 0
local overlay: GuiObject? = nil
local random = Random.new()
local hoverCooldowns: { [Instance]: number } = {}

local function getOverlay(): GuiObject
	if overlay and overlay.Parent then
		return overlay
	end
	local playerGui = player:WaitForChild("PlayerGui")
	local gui = playerGui:FindFirstChild("UiEffectsGui")
	local found = gui and gui:FindFirstChild("Overlay")
	if found and found:IsA("GuiObject") then
		overlay = found
		return found
	end
	-- Reserva por si se borró el GUI de StarterGui
	local screen = Instance.new("ScreenGui")
	screen.Name = "UiEffectsGui"
	screen.IgnoreGuiInset = true
	screen.ResetOnSpawn = false
	screen.DisplayOrder = 50
	local frame = Instance.new("Frame")
	frame.Name = "Overlay"
	frame.Size = UDim2.fromScale(1, 1)
	frame.BackgroundTransparency = 1
	frame.Parent = screen
	screen.Parent = playerGui
	overlay = frame
	return frame
end

local function sample(points: { { number } }, t: number): number
	for index = 2, #points do
		if t <= points[index][1] then
			local a, b = points[index - 1], points[index]
			local span = b[1] - a[1]
			local f = if span > 0 then math.clamp((t - a[1]) / span, 0, 1) else 1
			return a[2] + (b[2] - a[2]) * f
		end
	end
	return points[#points][2]
end

-- Centro de un GuiObject en las coordenadas del overlay (que ignora el inset superior).
local function centerOf(gui: GuiObject): Vector2
	local center = gui.AbsolutePosition + gui.AbsoluteSize / 2
	local screen = gui:FindFirstAncestorOfClass("ScreenGui")
	if screen and not screen.IgnoreGuiInset then
		center += GuiService:GetGuiInset()
	end
	return center
end

function UiVfxController.Burst(effectId: string, at: GuiObject | Vector2, options: BurstOptions?): (() -> ())?
	local preset = UiEffectData[effectId]
	if not preset then
		warn(("[UiVfxController] Efecto de UI desconocido: %s"):format(effectId))
		return nil
	end
	if activeBursts >= MAX_ACTIVE_BURSTS then
		return nil
	end
	local opts: BurstOptions = options or {}
	local reducedMotion = GuiService.ReducedMotionEnabled
	local parent = getOverlay()
	local origin = if typeof(at) == "Vector2" then at else centerOf(at)
	local scale = opts.Scale or preset.Scale or 22
	local limit = math.clamp(opts.MaxParticles or 32, 1, 48)
	local primary = Color3.fromHex(preset.Primary)
	local secondary = Color3.fromHex(preset.Secondary)

	local holder = Instance.new("Frame")
	holder.Name = "Burst_" .. effectId
	holder.Size = UDim2.fromScale(1, 1)
	holder.BackgroundTransparency = 1
	holder.Active = false
	holder.ZIndex = opts.ZIndex or 10
	holder.Parent = parent

	local particles: { Particle } = {}
	local duration = 0
	for _, layer in preset.Layers do
		local texture = AssetIds.VfxTextures[layer.Texture]
		if not texture then
			continue
		end
		local count = if reducedMotion then math.min(layer.Count, 2) else layer.Count
		for _ = 1, count do
			if #particles >= limit then
				break
			end
			local image = Instance.new("ImageLabel")
			image.AnchorPoint = Vector2.new(0.5, 0.5)
			image.BackgroundTransparency = 1
			image.Image = texture
			image.ImageColor3 = if layer.BakedColor then Color3.new(1, 1, 1) elseif layer.Color == "secondary" then secondary else primary
			image.ZIndex = holder.ZIndex
			image.Visible = false
			image.Parent = holder
			-- Hacia arriba por defecto; los trazos de pestaña y banner van en horizontal
			local base = if effectId == "TabSwitch" or effectId == "RoundBanner" then 0 else -math.pi / 2
			local angle = base + math.rad(random:NextNumber(-layer.Spread, layer.Spread))
			local speed = if reducedMotion then 0 else random:NextNumber(layer.Speed[1], layer.Speed[2]) * scale
			local life = random:NextNumber(layer.Life[1], layer.Life[2])
			if reducedMotion then
				life = math.min(life, 0.4)
			end
			table.insert(particles, {
				Image = image,
				Layer = layer,
				Life = life,
				Velocity = Vector2.new(math.cos(angle), math.sin(angle)) * speed,
				Rotation = random:NextNumber(layer.Rotation[1], layer.Rotation[2]),
				Spin = random:NextNumber(layer.RotSpeed[1], layer.RotSpeed[2]),
			})
			duration = math.max(duration, layer.Delay + life)
		end
	end

	local start = os.clock()
	local cancelled = false
	local connection: RBXScriptConnection? = nil
	activeBursts += 1
	local function cancel()
		if cancelled then
			return
		end
		cancelled = true
		activeBursts -= 1
		if connection then
			connection:Disconnect()
		end
		holder:Destroy()
	end
	connection = RunService.RenderStepped:Connect(function()
		local elapsed = os.clock() - start
		if not holder.Parent or elapsed > duration then
			cancel()
			return
		end
		for _, particle in particles do
			local layer = particle.Layer
			local image = particle.Image
			local age = elapsed - layer.Delay
			local t = age / particle.Life
			local visible = t >= 0 and t < 1
			image.Visible = visible
			if visible then
				local size = sample(layer.Size, t) * scale
				local displacement = particle.Velocity * age / (1 + layer.Drag * age * 0.5)
				local x = layer.Offset[1] * scale + displacement.X + 0.5 * layer.Acceleration[1] * scale * age * age
				local y = -layer.Offset[2] * scale + displacement.Y - 0.5 * layer.Acceleration[2] * scale * age * age
				image.Position = UDim2.fromOffset(origin.X + x, origin.Y + y)
				image.Size = UDim2.fromOffset(size, size)
				image.ImageTransparency = sample(layer.Transparency, t)
				image.Rotation = particle.Rotation + particle.Spin * age
			end
		end
	end)
	return cancel
end

--------------------------------------------------------------------------------
-- Animaciones
--------------------------------------------------------------------------------
local function getScale(gui: GuiObject): UIScale
	local existing = gui:FindFirstChild("UiVfxScale")
	if existing and existing:IsA("UIScale") then
		return existing
	end
	local scale = Instance.new("UIScale")
	scale.Name = "UiVfxScale"
	scale.Parent = gui
	return scale
end

function UiVfxController.Pop(gui: GuiObject, strength: number?)
	if GuiService.ReducedMotionEnabled then
		return
	end
	local scale = getScale(gui)
	scale.Scale = 1 + (strength or 0.12)
	TweenService:Create(scale, TweenInfo.new(0.35, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
end

function UiVfxController.Shake(gui: GuiObject)
	if GuiService.ReducedMotionEnabled then
		return
	end
	local origin = gui:GetAttribute("UiVfxOrigin")
	if typeof(origin) ~= "UDim2" then
		origin = gui.Position
		gui:SetAttribute("UiVfxOrigin", origin)
	end
	local base = origin :: UDim2
	task.spawn(function()
		for _, offset in { 8, -7, 5, -3, 0 } do
			gui.Position = base + UDim2.fromOffset(offset, 0)
			task.wait(0.04)
		end
		gui.Position = base
	end)
end

-- Latido continuo (p. ej. aviso de silbido). Devuelve la función que lo detiene.
function UiVfxController.Pulse(gui: GuiObject): () -> ()
	local scale = getScale(gui)
	if GuiService.ReducedMotionEnabled then
		return function() end
	end
	local tween = TweenService:Create(
		scale,
		TweenInfo.new(0.35, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true),
		{ Scale = 1.1 }
	)
	tween:Play()
	return function()
		tween:Cancel()
		scale.Scale = 1
	end
end

function UiVfxController.OpenPanel(panel: GuiObject)
	local scale = getScale(panel)
	panel.Visible = true
	SfxController.Play("UIPanelOpen", { Group = "Ui" })
	if GuiService.ReducedMotionEnabled then
		scale.Scale = 1
	else
		scale.Scale = 0.85
		TweenService:Create(scale, TweenInfo.new(0.28, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
	end
	task.defer(function()
		UiVfxController.Burst("PanelOpen", panel, { Scale = 34 })
	end)
end

function UiVfxController.ClosePanel(panel: GuiObject)
	local scale = getScale(panel)
	SfxController.Play("UIPanelClose", { Group = "Ui" })
	UiVfxController.Burst("PanelClose", panel, { Scale = 30 })
	if GuiService.ReducedMotionEnabled then
		panel.Visible = false
		return
	end
	local tween = TweenService:Create(scale, TweenInfo.new(0.16, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Scale = 0.85 })
	tween.Completed:Connect(function(state)
		if state == Enum.PlaybackState.Completed then
			panel.Visible = false
			scale.Scale = 1
		end
	end)
	tween:Play()
end

-- Foco y pulsación de un botón: escala, partículas y sonido. Devuelve las conexiones.
-- Cada botón se enlaza una sola vez (las copias de una plantilla no cuentan como enlazadas).
local bound: { [GuiButton]: boolean } = setmetatable({}, { __mode = "k" }) :: any
function UiVfxController.BindButton(button: GuiButton, options: ButtonOptions?): { RBXScriptConnection }
	if bound[button] then
		return {}
	end
	bound[button] = true
	local opts: ButtonOptions = options or {}
	local scale = getScale(button)
	local connections = {}
	table.insert(connections, button.MouseEnter:Connect(function()
		if opts.Hover == false or not button.Active then
			return
		end
		TweenService:Create(scale, TweenInfo.new(0.12), { Scale = 1.06 }):Play()
		local now = os.clock()
		if (hoverCooldowns[button] or 0) <= now then
			hoverCooldowns[button] = now + 0.4
			UiVfxController.Burst("ButtonHover", button, { Scale = 16 })
			if opts.Sound ~= false then
				SfxController.Play("UIHover", { Group = "Ui" })
			end
		end
	end))
	table.insert(connections, button.MouseLeave:Connect(function()
		TweenService:Create(scale, TweenInfo.new(0.12), { Scale = 1 }):Play()
	end))
	table.insert(connections, button.Activated:Connect(function()
		scale.Scale = 0.92
		TweenService:Create(scale, TweenInfo.new(0.3, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
		UiVfxController.Burst(opts.PressEffect or "ButtonPress", button, { Scale = 18 })
		if opts.Sound ~= false then
			SfxController.Play("UIPress", { Group = "Ui" })
		end
	end))
	table.insert(connections, button.Destroying:Connect(function()
		hoverCooldowns[button] = nil
	end))
	return connections
end

-- Efecto al tocar cualquier botón de la interfaz. Se espera un momento antes de enlazar
-- para que los scripts que enlazan sus botones con opciones propias lleguen antes.
local AUTO_BIND_DELAY = 0.75
function UiVfxController.AutoBind(root: Instance): RBXScriptConnection
	local function consider(item: Instance)
		if not item:IsA("GuiButton") then
			return
		end
		task.delay(AUTO_BIND_DELAY, function()
			if item.Parent and item:GetAttribute("UiFx") ~= false and not bound[item :: GuiButton] then
				UiVfxController.BindButton(item)
			end
		end)
	end
	for _, item in root:GetDescendants() do
		consider(item)
	end
	return root.DescendantAdded:Connect(consider)
end

return UiVfxController
