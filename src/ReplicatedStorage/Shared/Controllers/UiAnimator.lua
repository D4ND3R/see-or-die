--!strict
--[[
	UiAnimator
	Tipo: ModuleScript (solo cliente)
	Ruta: ReplicatedStorage > Shared > Controllers > UiAnimator

	Animaciones de la interfaz que se configuran con ATRIBUTOS en Studio (no hace falta
	tocar ningún script para animar algo nuevo):

	  Anim = "Bob, Shine"     animaciones en bucle (se pueden juntar con comas):
	    Bob       sube y baja (no funciona dentro de un UIListLayout/UIGridLayout)
	    Float     como Bob pero más lento y con un leve giro
	    Wiggle    se menea cada pocos segundos (iconos)
	    Breathe   crece y encoge despacio
	    Spin      gira sin parar (rayos, brillos)
	    Shine     una franja de brillo cruza el elemento cada pocos segundos (botones)
	    Glow      su UIStroke parpadea
	  AnimSpeed = 1           multiplicador de velocidad
	  AnimAmount = 1          multiplicador de intensidad

	  Entrance = "Left" | "Right" | "Top" | "Bottom" | "Pop"
	    entra deslizándose (o con rebote) cada vez que su ScreenGui se enciende
	  EntranceDelay = 0       segundos de espera antes de entrar

	UiAnimClient llama a UiAnimator.Watch(PlayerGui). Respeta GuiService.ReducedMotionEnabled.

	  UiAnimator.Watch(root)
	  UiAnimator.Apply(gui)            aplica (o vuelve a aplicar) sus atributos
	  UiAnimator.Enter(gui, from?, delay?)
	  UiAnimator.CountTo(label, from, to, duration?, format?)
]]

local GuiService = game:GetService("GuiService")
local TweenService = game:GetService("TweenService")

local UiAnimator = {}

type Running = { Stop: () -> () }

local running: { [GuiObject]: { Running } } = setmetatable({}, { __mode = "k" }) :: any
local entranceItems: { [ScreenGui]: { GuiObject } } = setmetatable({}, { __mode = "k" }) :: any
local watchedScreens: { [ScreenGui]: boolean } = setmetatable({}, { __mode = "k" }) :: any
local random = Random.new()

local function number(gui: Instance, name: string, default: number): number
	local value = gui:GetAttribute(name)
	return if type(value) == "number" then value else default
end

local function inLayout(gui: GuiObject): boolean
	local parent = gui.Parent
	return parent ~= nil and parent:FindFirstChildWhichIsA("UIGridStyleLayout") ~= nil
end

-- Desplazamiento vertical en Scale, como fracción del alto del propio elemento (así se
-- mueve lo mismo en cualquier pantalla)
local function lift(gui: GuiObject, fraction: number): UDim2
	local parent = gui.Parent
	local parentHeight = if parent and parent:IsA("GuiBase2d") then parent.AbsoluteSize.Y else 0
	if parentHeight <= 0 then
		return UDim2.new()
	end
	return UDim2.fromScale(0, -fraction * gui.AbsoluteSize.Y / parentHeight)
end

-- Píxeles de pantalla -> Scale del padre
local function toParentScale(gui: GuiObject, pixels: Vector2): UDim2
	local parent = gui.Parent
	local size = if parent and parent:IsA("GuiBase2d") then parent.AbsoluteSize else Vector2.zero
	if size.X <= 0 or size.Y <= 0 then
		return UDim2.new()
	end
	return UDim2.fromScale(pixels.X / size.X, pixels.Y / size.Y)
end

local function loopTween(instance: Instance, info: TweenInfo, goal: { [string]: any }): Running
	local tween = TweenService:Create(instance, info, goal)
	tween:Play()
	return {
		Stop = function()
			tween:Cancel()
		end,
	}
end

-- Bucle con pausas (task) que se puede parar
local function loopTask(body: (alive: () -> boolean) -> ()): Running
	local alive = true
	task.spawn(function()
		body(function()
			return alive
		end)
	end)
	return {
		Stop = function()
			alive = false
		end,
	}
end

local function origin(gui: GuiObject): UDim2
	local saved = gui:GetAttribute("AnimOrigin")
	if typeof(saved) == "UDim2" then
		return saved
	end
	gui:SetAttribute("AnimOrigin", gui.Position)
	return gui.Position
end

local function baseSize(gui: GuiObject): UDim2
	local saved = gui:GetAttribute("AnimSize")
	if typeof(saved) == "UDim2" then
		return saved
	end
	gui:SetAttribute("AnimSize", gui.Size)
	return gui.Size
end

local makers: { [string]: (gui: GuiObject, speed: number, amount: number) -> Running? } = {}

makers.Bob = function(gui, speed, amount)
	if inLayout(gui) then
		return nil
	end
	local base = origin(gui)
	gui.Position = base
	return loopTween(
		gui,
		TweenInfo.new(1.1 / speed, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true, random:NextNumber(0, 0.6)),
		{ Position = base + lift(gui, 0.08 * amount) }
	)
end

makers.Float = function(gui, speed, amount)
	if inLayout(gui) then
		return nil
	end
	local base = origin(gui)
	gui.Position = base
	local move = loopTween(
		gui,
		TweenInfo.new(2.2 / speed, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true, random:NextNumber(0, 1)),
		{ Position = base + lift(gui, 0.14 * amount) }
	)
	gui.Rotation = -1.5 * amount
	local turn = loopTween(gui, TweenInfo.new(3 / speed, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true), { Rotation = 1.5 * amount })
	return {
		Stop = function()
			move.Stop()
			turn.Stop()
		end,
	}
end

makers.Wiggle = function(gui, speed, amount)
	local rest = gui.Rotation
	return loopTask(function(alive)
		task.wait(random:NextNumber(0.5, 2.5) / speed)
		while alive() and gui.Parent do
			for _, angle in { -9, 8, -6, 4, 0 } do
				if not alive() then
					break
				end
				TweenService:Create(gui, TweenInfo.new(0.08 / speed, Enum.EasingStyle.Sine), { Rotation = rest + angle * amount }):Play()
				task.wait(0.08 / speed)
			end
			gui.Rotation = rest
			task.wait(random:NextNumber(2.5, 4) / speed)
		end
		gui.Rotation = rest
	end)
end

makers.Breathe = function(gui, speed, amount)
	if inLayout(gui) then
		return nil
	end
	local size = baseSize(gui)
	local factor = 1 + 0.05 * amount
	return loopTween(
		gui,
		TweenInfo.new(1.4 / speed, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true, random:NextNumber(0, 0.8)),
		{ Size = UDim2.new(size.X.Scale * factor, size.X.Offset * factor, size.Y.Scale * factor, size.Y.Offset * factor) }
	)
end

makers.Spin = function(gui, speed, _amount)
	gui.Rotation = 0
	return loopTween(gui, TweenInfo.new(8 / speed, Enum.EasingStyle.Linear, Enum.EasingDirection.InOut, -1), { Rotation = 360 })
end

makers.Shine = function(gui, speed, amount)
	local shine = gui:FindFirstChild("AnimShine")
	if not shine then
		local frame = Instance.new("Frame")
		frame.Name = "AnimShine"
		frame.Size = UDim2.fromScale(1, 1)
		frame.BackgroundColor3 = Color3.new(1, 1, 1)
		frame.BorderSizePixel = 0
		frame.ZIndex = gui.ZIndex + 1
		frame.Active = false
		local ownCorner = gui:FindFirstChildOfClass("UICorner")
		if ownCorner then
			ownCorner:Clone().Parent = frame
		end
		local gradient = Instance.new("UIGradient")
		gradient.Name = "Sweep"
		gradient.Rotation = 20
		local peak = math.clamp(1 - 0.45 * amount, 0, 1)
		gradient.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(0.4, 1),
			NumberSequenceKeypoint.new(0.5, peak),
			NumberSequenceKeypoint.new(0.6, 1),
			NumberSequenceKeypoint.new(1, 1),
		})
		gradient.Offset = Vector2.new(-1, 0)
		gradient.Parent = frame
		frame.Parent = gui
		shine = frame
	end
	local gradient = (shine :: Instance):FindFirstChild("Sweep")
	if not gradient or not gradient:IsA("UIGradient") then
		return nil
	end
	local sweep = gradient :: UIGradient
	return loopTask(function(alive)
		task.wait(random:NextNumber(0.3, 2) / speed)
		while alive() and gui.Parent do
			sweep.Offset = Vector2.new(-1, 0)
			local tween = TweenService:Create(sweep, TweenInfo.new(0.75 / speed, Enum.EasingStyle.Quad, Enum.EasingDirection.InOut), { Offset = Vector2.new(1, 0) })
			tween:Play()
			task.wait(random:NextNumber(2.8, 4.2) / speed)
		end
	end)
end

makers.Glow = function(gui, speed, amount)
	local stroke = gui:FindFirstChildOfClass("UIStroke")
	if not stroke then
		return nil
	end
	local base = stroke.Transparency
	return loopTween(
		stroke,
		TweenInfo.new(0.7 / speed, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true),
		{ Transparency = math.clamp(base + 0.6 * amount, 0, 1) }
	)
end

local function stopAll(gui: GuiObject)
	local list = running[gui]
	if list then
		for _, item in list do
			item.Stop()
		end
		running[gui] = nil
	end
end

function UiAnimator.Apply(gui: GuiObject)
	stopAll(gui)
	if GuiService.ReducedMotionEnabled then
		return
	end
	local spec = gui:GetAttribute("Anim")
	if type(spec) ~= "string" or spec == "" then
		return
	end
	local speed = math.max(number(gui, "AnimSpeed", 1), 0.05)
	local amount = number(gui, "AnimAmount", 1)
	local list: { Running } = {}
	for name in spec:gmatch("[^,%s]+") do
		local maker = makers[name]
		if maker then
			local item = maker(gui, speed, amount)
			if item then
				table.insert(list, item)
			end
		end
	end
	running[gui] = list
end

-- Entrada deslizándose desde un lado (o con rebote si está dentro de un layout)
function UiAnimator.Enter(gui: GuiObject, from: string?, delay: number?)
	if GuiService.ReducedMotionEnabled then
		return
	end
	local side = from or "Pop"
	local wait = delay or 0
	if side == "Pop" or inLayout(gui) then
		local scale = gui:FindFirstChild("UiVfxScale") or gui:FindFirstChildOfClass("UIScale")
		if not scale then
			local created = Instance.new("UIScale")
			created.Name = "UiVfxScale"
			created.Parent = gui
			scale = created
		end
		local uiScale = scale :: UIScale
		uiScale.Scale = 0
		task.delay(wait, function()
			TweenService:Create(uiScale, TweenInfo.new(0.42, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
		end)
		return
	end
	local saved = gui:GetAttribute("EntranceOrigin")
	local goal: UDim2 = if typeof(saved) == "UDim2" then saved else gui.Position
	gui:SetAttribute("EntranceOrigin", goal)
	local size = gui.AbsoluteSize
	local offset = Vector2.zero
	if side == "Left" then
		offset = Vector2.new(-(size.X + gui.AbsolutePosition.X + 30), 0)
	elseif side == "Right" then
		offset = Vector2.new(size.X + 60, 0)
	elseif side == "Top" then
		offset = Vector2.new(0, -(size.Y + gui.AbsolutePosition.Y + 30))
	elseif side == "Bottom" then
		offset = Vector2.new(0, size.Y + 80)
	end
	gui.Position = goal + toParentScale(gui, offset)
	task.delay(wait, function()
		TweenService:Create(gui, TweenInfo.new(0.55, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Position = goal }):Play()
	end)
end

-- Número que sube (o baja) de un valor a otro
function UiAnimator.CountTo(label: TextLabel, from: number, to: number, duration: number?, format: ((value: number) -> string)?)
	local value = Instance.new("NumberValue")
	value.Value = from
	local render = format or function(n: number): string
		return tostring(math.floor(n + 0.5))
	end
	value.Changed:Connect(function(current)
		label.Text = render(current)
	end)
	label.Text = render(from)
	local tween = TweenService:Create(value, TweenInfo.new(duration or 0.8, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Value = to })
	tween.Completed:Connect(function()
		label.Text = render(to)
		value:Destroy()
	end)
	tween:Play()
end

local function playEntrances(screen: ScreenGui)
	local items = entranceItems[screen]
	if not items then
		return
	end
	for _, gui in items do
		if gui.Parent and gui:IsDescendantOf(screen) then
			local side = gui:GetAttribute("Entrance")
			UiAnimator.Enter(gui, if type(side) == "string" then side else "Pop", number(gui, "EntranceDelay", 0))
		end
	end
end

local function screenOf(gui: Instance): ScreenGui?
	local found = gui:FindFirstAncestorWhichIsA("ScreenGui")
	return found
end

local function watchScreen(screen: ScreenGui)
	if watchedScreens[screen] then
		return
	end
	watchedScreens[screen] = true
	local wasEnabled = screen.Enabled
	screen:GetPropertyChangedSignal("Enabled"):Connect(function()
		if screen.Enabled and not wasEnabled then
			playEntrances(screen)
		end
		wasEnabled = screen.Enabled
	end)
end

local function consider(item: Instance)
	if not item:IsA("GuiObject") then
		return
	end
	if item:GetAttribute("Anim") ~= nil then
		UiAnimator.Apply(item)
		item:GetAttributeChangedSignal("Anim"):Connect(function()
			UiAnimator.Apply(item)
		end)
	end
	if item:GetAttribute("Entrance") ~= nil then
		local screen = screenOf(item)
		if screen then
			watchScreen(screen)
			local list = entranceItems[screen] or {}
			entranceItems[screen] = list
			if not table.find(list, item) then
				table.insert(list, item)
			end
		end
	end
end

function UiAnimator.Watch(root: Instance)
	for _, item in root:GetDescendants() do
		consider(item)
	end
	root.DescendantAdded:Connect(consider)
	root.DescendantRemoving:Connect(function(item)
		if item:IsA("GuiObject") then
			stopAll(item)
		end
	end)
	-- Primera vez: lo que ya está encendido entra con su animación
	for screen in entranceItems do
		if screen.Enabled then
			playEntrances(screen)
		end
	end
end

return UiAnimator
