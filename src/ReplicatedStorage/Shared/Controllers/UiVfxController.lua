--!strict
--[[
	UiVfxController
	Tipo: ModuleScript (solo cliente)
	Ruta: ReplicatedStorage > Shared > Controllers > UiVfxController

	Efectos de la interfaz:
	  · Partículas en pantalla (presets de UiEffectData, pack ECHO) dibujadas con
	    ImageLabels (los ParticleEmitter no se ven en un ScreenGui). Si salen de un elemento,
	    se dibujan dentro de su mismo ScreenGui, encima de todo lo demás: así caen justo
	    sobre él y se ocultan con él. Si ese elemento no se ve (oculto, GUI apagado, fuera
	    de la pantalla o de su zona con recorte, o en un SurfaceGui/BillboardGui), no sale
	    nada. Las que salen de un punto en píxeles usan StarterGui > UiEffectsGui > Overlay.
	  · Al tocar CUALQUIER botón: se aplasta y rebota, sale un anillo que se expande desde
	    su borde y destellos alrededor (Ring), y siempre suena algo: si el script del botón
	    no pone su propio sonido en ese momento, suena UIPress.
	  · Abrir un panel: entra con rebote y sus tarjetas y mosaicos aparecen uno tras otro
	    (Stagger). Cerrar: se encoge. Sin partículas en mitad de la pantalla.
	  · Animaciones con tweens: rebote, sacudida, latido.

	  UiVfxController.Burst(id, at, options?)   at: GuiObject (su centro) | Vector2 (píxeles)
	  UiVfxController.Ring(gui, color?)         anillo + destellos alrededor de un elemento
	  UiVfxController.Pop(gui, strength?)       rebote de escala
	  UiVfxController.Shake(gui)                sacudida horizontal (acción denegada)
	  UiVfxController.Pulse(gui)                latido continuo; devuelve función para parar
	  UiVfxController.Stagger(container)        sus hijos aparecen uno tras otro
	  UiVfxController.OpenPanel(panel) / ClosePanel(panel)
	  UiVfxController.BindButton(button, options?)  options: { Sound = false, Hover = false }
	                                    Sound = false: el script pone su sonido (si no lo
	                                    pone al momento, suena UIPress igualmente)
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
local burstsEnabled = true -- Ajustes > Efectos de la interfaz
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

-- Píxeles dentro de holder (un marco que llena su ScreenGui) -> Scale
local function inHolder(holder: GuiObject, x: number, y: number): UDim2
	local area = holder.AbsoluteSize
	if area.X <= 0 or area.Y <= 0 then
		return UDim2.new()
	end
	return UDim2.fromScale(x / area.X, y / area.Y)
end

-- Píxeles -> Scale del padre de gui (para desplazar un elemento)
local function shiftOf(gui: GuiObject, x: number, y: number): UDim2
	local parent = gui.Parent
	local area = if parent and parent:IsA("GuiBase2d") then parent.AbsoluteSize else Vector2.zero
	if area.X <= 0 or area.Y <= 0 then
		return UDim2.new()
	end
	return UDim2.fromScale(x / area.X, y / area.Y)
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

local function inside(point: Vector2, position: Vector2, size: Vector2): boolean
	return point.X >= position.X and point.Y >= position.Y and point.X <= position.X + size.X and point.Y <= position.Y + size.Y
end

-- ScreenGui en el que se dibujan las partículas de un elemento y su centro en las
-- coordenadas de ese ScreenGui; nil si el elemento no se ve ahora mismo.
-- Ojo: AbsolutePosition es global y los ScreenGui que ignoran la barra de arriba
-- (IgnoreGuiInset) empiezan más arriba que los demás: se resta el origen del ScreenGui
local function placeOn(gui: GuiObject): (ScreenGui?, Vector2)
	local center = gui.AbsolutePosition + gui.AbsoluteSize / 2
	if gui.AbsoluteSize.X <= 0 or gui.AbsoluteSize.Y <= 0 then
		return nil, center
	end
	local screen: ScreenGui? = nil
	local current: Instance? = gui
	while current do
		if current:IsA("GuiObject") then
			if not current.Visible then
				return nil, center
			end
			if current ~= gui and current.ClipsDescendants and not inside(center, current.AbsolutePosition, current.AbsoluteSize) then
				return nil, center
			end
		elseif current:IsA("LayerCollector") then
			-- SurfaceGui / BillboardGui: sus coordenadas no son las de la pantalla
			if not current:IsA("ScreenGui") or not current.Enabled then
				return nil, center
			end
			screen = current
			break
		end
		current = current.Parent
	end
	if not screen or not screen:IsDescendantOf(player) or not inside(center, screen.AbsolutePosition, screen.AbsoluteSize) then
		return nil, center
	end
	return screen, center - screen.AbsolutePosition
end

-- Punto de un ScreenGui -> el mismo punto en el overlay de efectos
local function toOverlay(screen: ScreenGui, point: Vector2): Vector2
	return point + screen.AbsolutePosition - getOverlay().AbsolutePosition
end

-- Un UIScale o un layout directamente en el ScreenGui movería las partículas: entonces se
-- usa el overlay (que ignora el inset superior)
local function canHost(screen: ScreenGui): boolean
	for _, child in screen:GetChildren() do
		if child:IsA("UIScale") or child:IsA("UIGridStyleLayout") then
			return false
		end
	end
	return true
end

-- Ajustes: con los efectos de interfaz apagados no salen partículas (los botones siguen
-- haciendo su pequeña animación)
function UiVfxController.SetEnabled(value: boolean)
	burstsEnabled = value
end

function UiVfxController.Burst(effectId: string, at: GuiObject | Vector2, options: BurstOptions?): (() -> ())?
	if not burstsEnabled then
		return nil
	end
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
	local parent: Instance
	local origin: Vector2
	local zIndex = opts.ZIndex or 10
	if typeof(at) == "Vector2" then
		parent, origin = getOverlay(), at
	else
		local screen, center = placeOn(at)
		if not screen then
			return nil
		end
		if canHost(screen) then
			parent, origin = screen, center
			zIndex = opts.ZIndex or 1000
		else
			parent = getOverlay()
			origin = toOverlay(screen, center)
		end
	end
	local scale = opts.Scale or preset.Scale or 22
	local limit = math.clamp(opts.MaxParticles or 32, 1, 48)
	local primary = Color3.fromHex(preset.Primary)
	local secondary = Color3.fromHex(preset.Secondary)

	local holder = Instance.new("Frame")
	holder.Name = "Burst_" .. effectId
	holder.Size = UDim2.fromScale(1, 1)
	holder.BackgroundTransparency = 1
	holder.Active = false
	holder.ZIndex = zIndex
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
				image.Position = inHolder(holder, origin.X + x, origin.Y + y)
				image.Size = inHolder(holder, size, size)
				image.ImageTransparency = sample(layer.Transparency, t)
				image.Rotation = particle.Rotation + particle.Spin * age
			end
		end
	end)
	return cancel
end

--------------------------------------------------------------------------------
-- Anillo y destellos alrededor de un elemento (al tocar un botón)
--------------------------------------------------------------------------------
local RING_TIME = 0.42
local SPARKLE_COUNT = 9

-- Color de acento de un botón: el de arriba de su degradado, o su color de fondo
local function accentOf(gui: GuiObject): Color3
	local gradient = gui:FindFirstChildOfClass("UIGradient")
	if gradient then
		return gradient.Color.Keypoints[1].Value:Lerp(Color3.new(1, 1, 1), 0.35)
	end
	if gui.BackgroundTransparency < 0.9 and gui.BackgroundColor3 ~= Color3.new(1, 1, 1) then
		return gui.BackgroundColor3:Lerp(Color3.new(1, 1, 1), 0.35)
	end
	return Color3.fromRGB(255, 226, 92)
end

-- Punto al azar del borde de un rectángulo (centrado en 0) y su dirección hacia fuera
local function perimeterPoint(size: Vector2): (Vector2, Vector2)
	local half = size / 2
	local d = random:NextNumber(0, 2 * (size.X + size.Y))
	if d < size.X then
		return Vector2.new(-half.X + d, -half.Y), Vector2.new(0, -1)
	end
	d -= size.X
	if d < size.Y then
		return Vector2.new(half.X, -half.Y + d), Vector2.new(1, 0)
	end
	d -= size.Y
	if d < size.X then
		return Vector2.new(half.X - d, half.Y), Vector2.new(0, 1)
	end
	d -= size.X
	return Vector2.new(-half.X, half.Y - d), Vector2.new(-1, 0)
end

function UiVfxController.Ring(gui: GuiObject, color: Color3?)
	if not burstsEnabled then
		return
	end
	local screen, center = placeOn(gui)
	if not screen then
		return
	end
	local parent: Instance = screen
	if not canHost(screen) then
		parent = getOverlay()
		center = toOverlay(screen, center)
	end
	local zIndex = 1000
	local accent = color or accentOf(gui)
	local size = gui.AbsoluteSize
	local holder = Instance.new("Frame")
	holder.Name = "Ring"
	holder.Size = UDim2.fromScale(1, 1)
	holder.BackgroundTransparency = 1
	holder.Active = false
	holder.ZIndex = zIndex
	holder.Parent = parent
	task.delay(RING_TIME + 0.3, function()
		holder:Destroy()
	end)

	-- Contorno con la forma del botón que se agranda y se desvanece
	local outline = Instance.new("Frame")
	outline.AnchorPoint = Vector2.new(0.5, 0.5)
	outline.Position = inHolder(holder, center.X, center.Y)
	outline.Size = inHolder(holder, size.X, size.Y)
	outline.BackgroundTransparency = 1
	outline.ZIndex = zIndex
	local ownCorner = gui:FindFirstChildOfClass("UICorner")
	local corner = Instance.new("UICorner")
	corner.CornerRadius = if ownCorner then ownCorner.CornerRadius else UDim.new(0.22, 0)
	corner.Parent = outline
	local stroke = Instance.new("UIStroke")
	stroke.Color = accent
	stroke.Thickness = 5
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Parent = outline
	outline.Parent = holder
	local grow = math.clamp(math.min(size.X, size.Y) * 0.35, 14, 40)
	local info = TweenInfo.new(RING_TIME, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	TweenService:Create(outline, info, { Size = inHolder(holder, size.X + grow * 2, size.Y + grow * 2) }):Play()
	TweenService:Create(stroke, info, { Transparency = 1, Thickness = 1 }):Play()

	-- Destellos que salen del borde hacia fuera
	local texture = AssetIds.VfxTextures.sparkle or AssetIds.VfxTextures.star
	if not texture or GuiService.ReducedMotionEnabled then
		return
	end
	local colors = { Color3.new(1, 1, 1), accent, Color3.fromRGB(255, 226, 92) }
	for index = 1, SPARKLE_COUNT do
		local point, normal = perimeterPoint(size)
		local start = center + point
		local sparkleSize = random:NextNumber(10, 18)
		local sparkle = Instance.new("ImageLabel")
		sparkle.AnchorPoint = Vector2.new(0.5, 0.5)
		sparkle.BackgroundTransparency = 1
		sparkle.Image = texture
		sparkle.ImageColor3 = colors[(index - 1) % #colors + 1]
		sparkle.ZIndex = zIndex + 1
		sparkle.Position = inHolder(holder, start.X, start.Y)
		sparkle.Size = inHolder(holder, sparkleSize * 0.4, sparkleSize * 0.4)
		sparkle.Rotation = random:NextNumber(0, 90)
		sparkle.Parent = holder
		local sideways = Vector2.new(-normal.Y, normal.X) * random:NextNumber(-10, 10)
		local finish = start + normal * random:NextNumber(16, 34) + sideways
		local life = random:NextNumber(0.32, 0.5)
		TweenService:Create(sparkle, TweenInfo.new(life, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			Position = inHolder(holder, finish.X, finish.Y),
			Rotation = sparkle.Rotation + random:NextNumber(90, 220),
		}):Play()
		TweenService:Create(sparkle, TweenInfo.new(life * 0.35, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
			Size = inHolder(holder, sparkleSize, sparkleSize),
		}):Play()
		task.delay(life * 0.45, function()
			if sparkle.Parent then
				TweenService:Create(sparkle, TweenInfo.new(life * 0.55), {
					ImageTransparency = 1,
					Size = inHolder(holder, sparkleSize * 0.3, sparkleSize * 0.3),
				}):Play()
			end
		end)
	end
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

-- Dónde está colocado: en una cuadrícula (crece desde el centro de su celda sin mover a
-- nadie), en una lista (crecer empujaría a los vecinos y crecería hacia abajo-derecha) o
-- libre (crece desde su AnchorPoint: hay que compensar la posición)
local function placement(gui: GuiObject): string
	local parent = gui.Parent
	if parent and parent:FindFirstChildWhichIsA("UIGridLayout") then
		return "grid"
	end
	if parent and parent:FindFirstChildWhichIsA("UIGridStyleLayout") then
		return "list"
	end
	return "free"
end

-- Desplazamiento (en Scale del padre) que mantiene el centro quieto al escalar hasta target.
-- El tamaño del elemento y el de su padre ya llevan los UIScale de los antepasados, así
-- que la proporción entre los dos no depende de ellos
local function centerShift(gui: GuiObject, scale: UIScale, target: number): UDim2
	local anchor = gui.AnchorPoint
	if anchor.X == 0.5 and anchor.Y == 0.5 then
		return UDim2.new()
	end
	local size = gui.AbsoluteSize / math.max(scale.Scale, 0.01)
	local factor = 1 - target
	return shiftOf(gui, (0.5 - anchor.X) * size.X * factor, (0.5 - anchor.Y) * size.Y * factor)
end

-- Posición sin escalar (se toma cuando está en reposo, con escala 1)
local function restPosition(gui: GuiObject, scale: UIScale): UDim2
	local saved = gui:GetAttribute("UiVfxBase")
	if scale.Scale == 1 or typeof(saved) ~= "UDim2" then
		gui:SetAttribute("UiVfxBase", gui.Position)
		return gui.Position
	end
	return saved
end

-- Escala un elemento SIEMPRE desde su centro. Devuelve el tween de la escala; en una
-- lista no se escala (devuelve nil)
local function scaleTo(gui: GuiObject, target: number, info: TweenInfo, from: number?): Tween?
	local where = placement(gui)
	if where == "list" then
		return nil
	end
	local scale = getScale(gui)
	if where == "free" and (gui.AnchorPoint.X ~= 0.5 or gui.AnchorPoint.Y ~= 0.5) then
		local base = restPosition(gui, scale)
		if from then
			scale.Scale = from
			gui.Position = base + centerShift(gui, scale, from)
		end
		TweenService:Create(gui, info, { Position = base + centerShift(gui, scale, target) }):Play()
	elseif from then
		scale.Scale = from
	end
	local tween = TweenService:Create(scale, info, { Scale = target })
	tween:Play()
	return tween
end
UiVfxController.ScaleTo = scaleTo

-- En las listas, en vez de crecer, se ladea un poco (Rotation no mueve a los vecinos)
local function tilt(gui: GuiObject, angle: number)
	TweenService:Create(gui, TweenInfo.new(0.14, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Rotation = angle }):Play()
end

function UiVfxController.Pop(gui: GuiObject, strength: number?)
	if GuiService.ReducedMotionEnabled then
		return
	end
	scaleTo(gui, 1, TweenInfo.new(0.35, Enum.EasingStyle.Back, Enum.EasingDirection.Out), 1 + (strength or 0.12))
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
	-- Cuánto se mueve: fracción del ancho del propio elemento
	local width = gui.AbsoluteSize.X
	task.spawn(function()
		for _, amount in { 0.07, -0.06, 0.045, -0.025, 0 } do
			gui.Position = base + shiftOf(gui, amount * width, 0)
			task.wait(0.04)
		end
		gui.Position = base
	end)
end

-- Latido continuo (p. ej. aviso de silbido). Devuelve la función que lo detiene.
function UiVfxController.Pulse(gui: GuiObject): () -> ()
	if GuiService.ReducedMotionEnabled or placement(gui) == "list" then
		return function() end
	end
	local scale = getScale(gui)
	local alive = true
	task.spawn(function()
		while alive and gui.Parent do
			scaleTo(gui, 1.1, TweenInfo.new(0.35, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut))
			task.wait(0.35)
			if not alive then
				break
			end
			scaleTo(gui, 1, TweenInfo.new(0.35, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut))
			task.wait(0.35)
		end
	end)
	return function()
		alive = false
		scaleTo(gui, 1, TweenInfo.new(0.1))
		scale.Scale = 1
	end
end

-- Hijos que aparecen uno tras otro (tarjetas de una cuadrícula, mosaicos del MENÚ...)
local STAGGER_STEP = 0.028
local STAGGER_MAX = 28
function UiVfxController.Stagger(container: Instance, delay: number?)
	if GuiService.ReducedMotionEnabled then
		return
	end
	local items: { GuiObject } = {}
	for _, child in container:GetChildren() do
		if child:IsA("GuiObject") and child.Visible then
			table.insert(items, child)
		end
	end
	table.sort(items, function(a, b)
		if a.LayoutOrder ~= b.LayoutOrder then
			return a.LayoutOrder < b.LayoutOrder
		end
		if a.AbsolutePosition.Y ~= b.AbsolutePosition.Y then
			return a.AbsolutePosition.Y < b.AbsolutePosition.Y
		end
		return a.AbsolutePosition.X < b.AbsolutePosition.X
	end)
	for index, item in items do
		if index > STAGGER_MAX or placement(item) == "list" then
			break
		end
		local scale = getScale(item)
		local base = if placement(item) == "free" then restPosition(item, scale) else nil
		scale.Scale = 0.4
		if base then
			item.Position = base + centerShift(item, scale, 0.4)
		end
		task.delay((delay or 0) + (index - 1) * STAGGER_STEP, function()
			if item.Parent then
				scaleTo(item, 1, TweenInfo.new(0.32, Enum.EasingStyle.Back, Enum.EasingDirection.Out))
			end
		end)
	end
end

-- Contenedores de un panel cuyos hijos entran escalonados: los que tienen una
-- cuadrícula y la carpeta de mosaicos del MENÚ
local function staggerPanel(panel: GuiObject)
	local count = 0
	for _, descendant in panel:GetDescendants() do
		if count >= 6 then
			break
		end
		if descendant:IsA("UIGridLayout") then
			local container = descendant.Parent
			if container and container:IsA("GuiObject") and container.Visible then
				count += 1
				UiVfxController.Stagger(container, 0.08)
			end
		elseif descendant.Name == "Tiles" and descendant:IsA("GuiObject") then
			count += 1
			UiVfxController.Stagger(descendant, 0.06)
		end
	end
end

function UiVfxController.OpenPanel(panel: GuiObject)
	panel.Visible = true
	SfxController.Play("UIPanelOpen", { Group = "Ui" })
	if GuiService.ReducedMotionEnabled then
		getScale(panel).Scale = 1
		return
	end
	scaleTo(panel, 1, TweenInfo.new(0.34, Enum.EasingStyle.Back, Enum.EasingDirection.Out), 0.7)
	staggerPanel(panel)
end

function UiVfxController.ClosePanel(panel: GuiObject)
	local scale = getScale(panel)
	SfxController.Play("UIPanelClose", { Group = "Ui", Pitch = 1.25, Volume = 0.7 })
	if GuiService.ReducedMotionEnabled then
		panel.Visible = false
		return
	end
	local tween = scaleTo(panel, 0.6, TweenInfo.new(0.16, Enum.EasingStyle.Back, Enum.EasingDirection.In))
	if not tween then
		panel.Visible = false
		return
	end
	-- Se oculta al terminar de encogerse (si se vuelve a abrir antes, el tween se cancela)
	tween.Completed:Connect(function(state)
		if state == Enum.PlaybackState.Completed then
			panel.Visible = false
			local base = panel:GetAttribute("UiVfxBase")
			if typeof(base) == "UDim2" then
				panel.Position = base
			end
			scale.Scale = 1
		end
	end)
end

-- Foco y pulsación de un botón: crece desde su centro, anillo con destellos y sonido.
-- Devuelve las conexiones. Cada botón se enlaza una sola vez (las copias de una plantilla
-- no cuentan como enlazadas).
local PRESS_SOUND_WINDOW = 0.12 -- s que se espera al sonido propio de un botón con Sound = false
local bound: { [GuiButton]: boolean } = setmetatable({}, { __mode = "k" }) :: any
function UiVfxController.BindButton(button: GuiButton, options: ButtonOptions?): { RBXScriptConnection }
	if bound[button] then
		return {}
	end
	bound[button] = true
	local opts: ButtonOptions = options or {}
	local connections = {}
	local restRotation = button.Rotation
	table.insert(connections, button.MouseEnter:Connect(function()
		if opts.Hover == false or not button.Active then
			return
		end
		if not scaleTo(button, 1.07, TweenInfo.new(0.14, Enum.EasingStyle.Back, Enum.EasingDirection.Out)) then
			tilt(button, restRotation - 2.5)
		end
		local now = os.clock()
		if (hoverCooldowns[button] or 0) <= now then
			hoverCooldowns[button] = now + 0.4
			SfxController.Play("UIHover", { Group = "Ui" })
		end
	end))
	table.insert(connections, button.MouseLeave:Connect(function()
		if not scaleTo(button, 1, TweenInfo.new(0.14)) then
			tilt(button, restRotation)
		end
	end))
	table.insert(connections, button.Activated:Connect(function()
		scaleTo(button, 1, TweenInfo.new(0.34, Enum.EasingStyle.Back, Enum.EasingDirection.Out), 0.88)
		UiVfxController.Ring(button)
		if opts.PressEffect then
			UiVfxController.Burst(opts.PressEffect, button, { Scale = 18 })
		end
		if opts.Sound ~= false then
			SfxController.Play("UIPress", { Group = "Ui" })
		else
			-- El script del botón pone su sonido; si no lo hace enseguida, suena el clic
			local pressedAt = os.clock()
			task.delay(PRESS_SOUND_WINDOW, function()
				if SfxController.LastPlayed("Ui") < pressedAt then
					SfxController.Play("UIPress", { Group = "Ui" })
				end
			end)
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
