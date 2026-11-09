--[[
	build_emotes_v2.luau
	Se ejecuta en Studio (execute_luau, modo Edit). Le da a StarterGui > EmotesGui el
	estilo nuevo de la tienda (build_shop_v5): tarjetas de color con brillo diagonal,
	franjas de texto tenue que cruzan el fondo, marco dorado y cintas inclinadas.
	No cambia nombres ni la estructura que usa EmotesClient (Grid, Slots > SlotN,
	Templates > EmoteCard, Wheel > SegmentN...): solo colores, formas y decoración
	(las piezas nuevas se llaman Deco*). Se puede volver a ejecutar sin duplicar nada.
]]

local gui = game.StarterGui.EmotesGui
local panel = gui.Panel

local NAVY = Color3.fromRGB(22, 26, 58)
local GOLD = Color3.fromRGB(255, 205, 60)
local LUCKIEST = Font.new("rbxasset://fonts/families/LuckiestGuy.json")
local ORANGE = { Color3.fromRGB(255, 165, 60), Color3.fromRGB(215, 75, 30) }
local PURPLE = { Color3.fromRGB(150, 95, 245), Color3.fromRGB(70, 30, 150) }

local function new(className: string, props: { [string]: any }, children: { Instance }?): any
	local item = Instance.new(className)
	for key, value in props do
		if key ~= "Parent" then
			(item :: any)[key] = value
		end
	end
	for _, child in children or {} do
		child.Parent = item
	end
	item.Parent = props.Parent
	return item
end

local function clearDeco(root: Instance)
	for _, item in root:GetDescendants() do
		if item.Name:sub(1, 4) == "Deco" then
			item:Destroy()
		end
	end
end

-- Cambia (o crea) el degradado, el borde y la esquina de un elemento
local function skin(item: GuiObject, colors: { Color3 }, strokeColor: Color3?, thickness: number?, radius: number?)
	item.BackgroundColor3 = Color3.new(1, 1, 1)
	item.BackgroundTransparency = 0
	if item:IsA("ImageLabel") or item:IsA("ImageButton") then
		(item :: any).Image = ""
	end
	local gradient = item:FindFirstChildOfClass("UIGradient") or Instance.new("UIGradient")
	gradient.Color = ColorSequence.new(colors[1], colors[2])
	gradient.Rotation = 70
	gradient.Parent = item
	local stroke = item:FindFirstChildOfClass("UIStroke") or Instance.new("UIStroke")
	stroke.Color = strokeColor or NAVY
	stroke.StrokeSizingMode = Enum.StrokeSizingMode.ScaledSize
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Thickness = thickness or 0.03
	stroke.Parent = item
	local corner = item:FindFirstChildOfClass("UICorner") or Instance.new("UICorner")
	corner.CornerRadius = UDim.new(radius or 0.14, 0)
	corner.Parent = item
end

-- Brillo diagonal recortado dentro del elemento
local function sheen(item: GuiObject, radius: number?)
	local clip = new("Frame", {
		Name = "DecoSheen",
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		ClipsDescendants = true,
		ZIndex = item.ZIndex,
		Parent = item,
	}, { new("UICorner", { CornerRadius = UDim.new(radius or 0.14, 0) }) })
	new("Frame", {
		BackgroundColor3 = Color3.new(1, 1, 1),
		BackgroundTransparency = 0.86,
		BorderSizePixel = 0,
		Position = UDim2.fromScale(0.68, 0.5),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Size = UDim2.fromScale(0.22, 1.8),
		Rotation = 22,
		ZIndex = item.ZIndex,
		Parent = clip,
	})
end

-- Texto blanco con contorno oscuro
local function whiteText(label: Instance?)
	if not label or not label:IsA("TextLabel") then
		return
	end
	label.TextColor3 = Color3.new(1, 1, 1)
	local stroke = label:FindFirstChildOfClass("UIStroke") or Instance.new("UIStroke")
	stroke.Color = NAVY
	stroke.StrokeSizingMode = Enum.StrokeSizingMode.ScaledSize
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual
	stroke.Thickness = 0.1
	stroke.Parent = label
end

-- Franja diagonal con texto tenue
local function ribbon(parent: Instance, text: string, color: Color3, y: number, rotation: number)
	local strip = new("Frame", {
		Name = "DecoRibbon",
		BackgroundColor3 = color,
		BackgroundTransparency = 0.55,
		BorderSizePixel = 0,
		Position = UDim2.fromScale(0.5, y),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Size = UDim2.fromScale(1.7, 0.12),
		Rotation = rotation,
		ZIndex = 1,
		Parent = parent,
	})
	new("TextLabel", {
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 0.8),
		Position = UDim2.fromScale(0.5, 0.5),
		AnchorPoint = Vector2.new(0.5, 0.5),
		FontFace = LUCKIEST,
		Text = string.rep(text .. "  •  ", 12),
		TextColor3 = Color3.new(1, 1, 1),
		TextTransparency = 0.5,
		TextScaled = true,
		ZIndex = 1,
		Parent = strip,
	})
end

-- Cinta inclinada
local function tag(parent: Instance, text: string, color: Color3, position: UDim2, size: UDim2, rotation: number, z: number)
	local frame = new("Frame", {
		Name = "DecoTag",
		BackgroundColor3 = Color3.new(1, 1, 1),
		Position = position,
		Size = size,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Rotation = rotation,
		ZIndex = z,
		Parent = parent,
	}, {
		new("UICorner", { CornerRadius = UDim.new(0.3, 0) }),
		new("UIStroke", { Color = NAVY, Thickness = 0.08, StrokeSizingMode = Enum.StrokeSizingMode.ScaledSize }),
		new("UIGradient", { Color = ColorSequence.new(color:Lerp(Color3.new(1, 1, 1), 0.3), color), Rotation = 90 }),
	})
	local label = new("TextLabel", {
		BackgroundTransparency = 1,
		Position = UDim2.fromScale(0.5, 0.5),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Size = UDim2.fromScale(0.9, 0.75),
		FontFace = LUCKIEST,
		Text = text,
		TextScaled = true,
		ZIndex = z + 1,
		Parent = frame,
	})
	whiteText(label)
end

-- Tarjeta de emote (plantilla, huecos y casillas de la rueda)
local function emoteCard(card: GuiObject)
	clearDeco(card)
	skin(card, ORANGE, nil, 0.035, 0.14)
	card:SetAttribute("Styled", true) -- RarityConfig.StyleCard pinta el borde con la rareza
	sheen(card)
	whiteText(card:FindFirstChild("Name"))
	whiteText(card:FindFirstChild("Tag"))
	local bar = card:FindFirstChild("RarityBar")
	if bar and bar:IsA("GuiObject") then
		bar.Position = UDim2.fromScale(0.5, 0.97)
		bar.AnchorPoint = Vector2.new(0.5, 1)
		bar.Size = UDim2.fromScale(0.7, 0.05)
		bar.BackgroundTransparency = 0
	end
end

clearDeco(gui)

--------------------------------------------------------------------------------
-- Panel
--------------------------------------------------------------------------------
-- Fondo de la lista: franjas que se cruzan
local gridBack = panel:FindFirstChild("GridBack")
if gridBack and gridBack:IsA("GuiObject") then
	gridBack.ClipsDescendants = true
	ribbon(gridBack, "EMOTES  •  DANCE  •  FLEX", Color3.fromRGB(255, 150, 60), 0.3, -9)
	ribbon(gridBack, "EMOTES  •  DANCE  •  FLEX", Color3.fromRGB(150, 110, 255), 0.78, 7)
end
local grid = panel:FindFirstChild("Grid")
if grid and grid:IsA("GuiObject") then
	grid.ZIndex = 2
end

-- Caja de la rueda: tarjeta morada con marco dorado y cinta
local wheelBox = panel:FindFirstChild("WheelBox")
if wheelBox and wheelBox:IsA("GuiObject") then
	skin(wheelBox, PURPLE, GOLD, 0.018, 0.06)
	sheen(wheelBox, 0.06)
	local title = wheelBox:FindFirstChild("Title")
	if title and title:IsA("TextLabel") then
		title.TextColor3 = GOLD
	end
	whiteText(wheelBox:FindFirstChild("Hint"))
	whiteText(wheelBox:FindFirstChild("Page1"))
	whiteText(wheelBox:FindFirstChild("Page2"))
	tag(wheelBox, "PRESS G", Color3.fromRGB(255, 150, 30), UDim2.fromScale(0.86, 0.02), UDim2.fromScale(0.32, 0.06), 7, 6)
end

-- Huecos y plantilla
local slots = panel:FindFirstChild("Slots")
if slots then
	for _, slot in slots:GetChildren() do
		if slot:IsA("GuiObject") and slot.Name:match("^Slot%d+$") then
			emoteCard(slot)
			slot.ZIndex = 3
		end
	end
	if slots:IsA("GuiObject") then
		slots.ZIndex = 3
	end
end
emoteCard(gui.Templates.EmoteCard)

-- Aviso: píldora oscura
local notice = panel:FindFirstChild("Notice")
if notice and notice:IsA("GuiObject") then
	notice.BackgroundColor3 = NAVY
	notice.BackgroundTransparency = 0.15
	local corner = notice:FindFirstChildOfClass("UICorner") or Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0.5, 0)
	corner.Parent = notice
	whiteText(notice:FindFirstChild("Text"))
end

--------------------------------------------------------------------------------
-- Rueda (G)
--------------------------------------------------------------------------------
local wheel = gui.Wheel
skin(wheel, PURPLE, GOLD, 0.02, 1)
wheel.BackgroundTransparency = 0.1
-- Anillo interior y rayos
new("Frame", {
	Name = "DecoRing",
	BackgroundTransparency = 1,
	Position = UDim2.fromScale(0.5, 0.5),
	AnchorPoint = Vector2.new(0.5, 0.5),
	Size = UDim2.fromScale(0.62, 0.62),
	ZIndex = 1,
	Parent = wheel,
}, {
	new("UICorner", { CornerRadius = UDim.new(1, 0) }),
	new("UIStroke", { Color = Color3.fromRGB(255, 235, 160), Transparency = 0.55, Thickness = 0.012, StrokeSizingMode = Enum.StrokeSizingMode.ScaledSize }),
})
for index = 0, 3 do
	new("Frame", {
		Name = "DecoRay",
		BackgroundColor3 = Color3.fromRGB(255, 230, 150),
		BackgroundTransparency = 0.85,
		BorderSizePixel = 0,
		Position = UDim2.fromScale(0.5, 0.5),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Size = UDim2.fromScale(0.035, 0.92),
		Rotation = 45 + index * 90,
		ZIndex = 1,
		Parent = wheel,
	}, {
		new("UIGradient", {
			Rotation = 90,
			Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.5, 0.2), NumberSequenceKeypoint.new(1, 1) }),
		}),
	})
end
local center = wheel:FindFirstChild("Center")
if center and center:IsA("TextLabel") then
	center.TextColor3 = GOLD
end
whiteText(wheel:FindFirstChild("Hint"))
whiteText(wheel:FindFirstChild("Page"))
for index = 1, 4 do
	local segment = wheel:FindFirstChild("Segment" .. index)
	if segment and segment:IsA("GuiObject") then
		emoteCard(segment)
		local number = segment:FindFirstChild("Number")
		if number and number:IsA("TextLabel") then
			number.BackgroundColor3 = GOLD
			number.TextColor3 = NAVY
			number.ZIndex = 8
		end
	end
end
for _, name in { "Prev", "Next" } do
	local button = wheel:FindFirstChild(name)
	if button and button:IsA("GuiObject") then
		skin(button, ORANGE, NAVY, 0.07, 0.3)
	end
end

gui:SetAttribute("LayoutVersion", 6)
return "ok"
