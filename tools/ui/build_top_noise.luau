-- build_top_noise.luau
-- 1) Barra de arriba: estado de la ronda arriba del todo, monedas a su izquierda y
--    victorias a su derecha; el tiempo (sin reloj, más grande) debajo del estado.
-- 2) Sound-o-meter: HudGui > NoiseMeter (lo maneja NoiseMeterClient).
-- Todo en Scale. Se ejecuta en Edit (MCP execute_luau).

local StarterGui = game:GetService("StarterGui")
local hud = StarterGui:WaitForChild("HudGui")
local round = StarterGui:WaitForChild("RoundGui")
local top = round:WaitForChild("Top")
local status = top:WaitForChild("Status")
local currency = hud:WaitForChild("Currency")

local NAVY = Color3.fromRGB(22, 26, 58)
local GOLD = Color3.fromRGB(255, 205, 60)
local WHITE = Color3.new(1, 1, 1)

local function new(class: string, props: { [string]: any }, parent: Instance?): any
	local item = Instance.new(class)
	for key, value in props do
		(item :: any)[key] = value
	end
	item.Parent = parent
	return item
end

local function corner(parent: Instance, scale: number)
	return new("UICorner", { CornerRadius = UDim.new(scale, 0) }, parent)
end

local function stroke(parent: Instance, color: Color3, thickness: number, contextual: boolean?)
	return new("UIStroke", {
		Color = color,
		Thickness = thickness,
		StrokeSizingMode = Enum.StrokeSizingMode.ScaledSize,
		ApplyStrokeMode = if contextual then Enum.ApplyStrokeMode.Contextual else Enum.ApplyStrokeMode.Border,
		LineJoinMode = Enum.LineJoinMode.Round,
	}, parent)
end

local function fontFix(label: TextLabel)
	new("UIPadding", { Name = "FontYFix", PaddingTop = UDim.new(0.14, 0) }, label)
	label:SetAttribute("FontYFix", 0.14)
end

--------------------------------------------------------------------------------
-- 1) Barra de arriba
--------------------------------------------------------------------------------
-- Estado: arriba del todo (donde estaban las monedas). Top empieza en 0.075 y mide 0.2833
local STATUS_TOP = 0.012
status.Position = UDim2.new(0.5, 0, (STATUS_TOP - top.Position.Y.Scale) / top.Size.Y.Scale, 0)

-- Monedas y victorias a los lados. Currency mide lo mismo de alto que el estado
-- (los dos van por el ancho de la pantalla: estado 0.26 de ancho con proporción 7)
local STATUS_WIDTH = 0.26
local STATUS_HEIGHT = STATUS_WIDTH / 7 -- en fracción del ANCHO de pantalla
local BAR_WIDTH = 0.64
local GAP = 0.012 -- hueco entre el estado y cada lado (fracción del ancho de pantalla)
local list = currency:FindFirstChildOfClass("UIListLayout")
if list then
	list:Destroy()
end
currency.AnchorPoint = Vector2.new(0.5, 0)
currency.Position = UDim2.new(0.5, 0, STATUS_TOP, 0)
currency.Size = UDim2.new(BAR_WIDTH, 0, 0.2, 0)
local ratio = currency:FindFirstChildOfClass("UIAspectRatioConstraint")
	or new("UIAspectRatioConstraint", {}, currency)
ratio.AspectRatio = BAR_WIDTH / STATUS_HEIGHT
ratio.DominantAxis = Enum.DominantAxis.Width

local statusHalf = (STATUS_WIDTH / 2) / BAR_WIDTH -- media anchura del estado en la barra
local gap = GAP / BAR_WIDTH
local coins = currency:WaitForChild("Coins")
local wins = currency:WaitForChild("Wins")
-- Mismo tamaño en píxeles que antes: monedas 216x41, victorias 133x41 con estado de 392x56
coins.AnchorPoint = Vector2.new(1, 0.5)
coins.Position = UDim2.new(0.5 - statusHalf - gap, 0, 0.5, 0)
coins.Size = UDim2.new(0.551 * STATUS_WIDTH / BAR_WIDTH, 0, 0.74, 0)
wins.AnchorPoint = Vector2.new(0, 0.5)
-- El icono de las victorias sobresale por la izquierda: un poco más de hueco
wins.Position = UDim2.new(0.5 + statusHalf + gap * 1.8, 0, 0.5, 0)
wins.Size = UDim2.new(0.34 * STATUS_WIDTH / BAR_WIDTH, 0, 0.74, 0)

-- Tiempo: debajo del estado (hijo de Status, así siempre queda justo debajo), sin reloj
local timer = top:FindFirstChild("Timer") or status:FindFirstChild("Timer")
if timer then
	for _, name in { "Clock", "Fill", "Frame" } do
		local item = timer:FindFirstChild(name)
		if item then
			item:Destroy()
		end
	end
	timer.Parent = status
	timer.AnchorPoint = Vector2.new(0.5, 0)
	timer.Position = UDim2.new(0.5, 0, 1.1, 0)
	timer.Size = UDim2.new(0.34, 0, 0.82, 0)
	local timerRatio = timer:FindFirstChildOfClass("UIAspectRatioConstraint")
	if timerRatio then
		timerRatio.AspectRatio = (0.34 * 7) / 0.82
	end
	local label = timer:WaitForChild("TimeLabel")
	label.AnchorPoint = Vector2.new(0.5, 0.5)
	label.Position = UDim2.new(0.5, 0, 0.5, 0)
	label.Size = UDim2.new(1, 0, 1, 0)
	label.TextScaled = true
	label.TextXAlignment = Enum.TextXAlignment.Center
	local labelStroke = label:FindFirstChildOfClass("UIStroke")
	if labelStroke then
		labelStroke.Color = NAVY
	end
end

--------------------------------------------------------------------------------
-- 2) Sound-o-meter: dial de colores (verde → rojo) con aguja, como un velocímetro.
--    Imágenes: assets/ui/noise_dial.png (1080x560, centro de giro en 0.5, 0.9286) y
--    assets/ui/noise_needle.png (512x512, gira sobre su centro).
--------------------------------------------------------------------------------
local DIAL_IMAGE = "rbxassetid://129419393193544"
local NEEDLE_IMAGE = "rbxassetid://74739793077143"

local old = hud:FindFirstChild("NoiseMeter")
if old then
	old:Destroy()
end
local meter = new("Frame", {
	Name = "NoiseMeter",
	AnchorPoint = Vector2.new(0.5, 1),
	-- Encima de la barra de vida, centrado
	Position = UDim2.new(0.5, 0, 0.905, 0),
	Size = UDim2.new(0.07, 0, 0.2, 0),
	BackgroundTransparency = 1,
	Visible = false,
}, hud)
new("UIAspectRatioConstraint", { AspectRatio = 1080 / 560 }, meter)
new("UIScale", { Name = "Pop", Scale = 1 }, meter)

local dial = new("ImageLabel", {
	Name = "Dial",
	AnchorPoint = Vector2.new(0.5, 0),
	Position = UDim2.new(0.5, 0, 0, 0),
	Size = UDim2.new(1, 0, 1, 0),
	BackgroundTransparency = 1,
	Image = DIAL_IMAGE,
	ScaleType = Enum.ScaleType.Fit,
	ZIndex = 2,
}, meter)
new("UIAspectRatioConstraint", { AspectRatio = 1080 / 560 }, dial)

-- La aguja gira alrededor del buje (centro de la imagen): -90 = silencio, 90 = máximo
new("ImageLabel", {
	Name = "Needle",
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.new(0.5, 0, 520 / 560, 0),
	Size = UDim2.new(0.8, 0, 0.8, 0),
	SizeConstraint = Enum.SizeConstraint.RelativeXX,
	BackgroundTransparency = 1,
	Image = NEEDLE_IMAGE,
	Rotation = -90,
	ZIndex = 3,
}, dial)

meter:SetAttribute("LayoutVersion", 3)

--------------------------------------------------------------------------------
-- 3) Aviso del silbido: texto pequeño debajo del tiempo (antes era un cartel abajo a
--    la derecha). Lo actualiza AbilitiesClient (Status > ForcedWhistle > Text).
--    Barra de estado (STUNNED!...) un poco más arriba para no tocar el medidor.
--------------------------------------------------------------------------------
local oldWhistle = hud:FindFirstChild("ForcedWhistle") or status:FindFirstChild("ForcedWhistle")
if oldWhistle then
	oldWhistle:Destroy()
end
local whistle = new("Frame", {
	Name = "ForcedWhistle",
	AnchorPoint = Vector2.new(0.5, 0),
	-- Debajo del tiempo (Timer: de 1.1 a 1.92 del alto del estado)
	Position = UDim2.new(0.5, 0, 1.96, 0),
	Size = UDim2.new(0.6, 0, 0.42, 0),
	BackgroundTransparency = 1,
	Visible = false,
}, status)
local whistleText = new("TextLabel", {
	Name = "Text",
	Size = UDim2.new(1, 0, 1, 0),
	BackgroundTransparency = 1,
	Text = "WHISTLE IN 30s",
	TextScaled = true,
	Font = Enum.Font.LuckiestGuy,
	TextColor3 = Color3.fromRGB(255, 220, 110),
}, whistle)
fontFix(whistleText)
stroke(whistleText, NAVY, 0.12, true)

local statusBar = hud:FindFirstChild("StatusBar")
if statusBar then
	statusBar.Position = UDim2.new(0.5, 0, 0.79, 0)
end
return "ok"
