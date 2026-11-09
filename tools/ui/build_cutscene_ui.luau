--[[
	build_cutscene_ui.luau
	Se ejecuta en Studio (execute_luau, modo Edit). Añade a StarterGui > ResultsGui >
	Letterbox las piezas de la cinemática nueva (CutsceneClient las anima):
	  · Flash: destello blanco a pantalla completa (en los cambios de plano y fuegos).
	  · TitleBand: banda inclinada detrás del título del resultado.
	  · WinnerCard: tarjeta del ganador que sale en cada primer plano
	    (Place = "#1", Name = nombre, Crown = icono de la corona para el primero).
	  · ShineClip > Shine en TitleBand y WinnerCard: brillo que las cruza.
	  · Star1..Star4: estrellas alrededor del título · Badge > Rays: rayos que giran.
	Repetible: borra y vuelve a crear solo estas piezas.
]]

local letterbox = game.StarterGui.ResultsGui.Letterbox
local NAVY = Color3.fromRGB(22, 26, 58)
local GOLD = Color3.fromRGB(255, 200, 50)
local LUCKIEST = Font.new("rbxasset://fonts/families/LuckiestGuy.json")
local FREDOKA = Font.new("rbxasset://fonts/families/FredokaOne.json")

for _, name in { "Flash", "TitleBand", "WinnerCard", "Star1", "Star2", "Star3", "Star4" } do
	local old = letterbox:FindFirstChild(name)
	if old then
		old:Destroy()
	end
end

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

local function stroke(thickness: number, color: Color3?, contextual: boolean?): UIStroke
	return new("UIStroke", {
		Thickness = thickness,
		Color = color or NAVY,
		StrokeSizingMode = Enum.StrokeSizingMode.ScaledSize,
		ApplyStrokeMode = if contextual then Enum.ApplyStrokeMode.Contextual else Enum.ApplyStrokeMode.Border,
	})
end

new("Frame", {
	Name = "Flash",
	BackgroundColor3 = Color3.new(1, 1, 1),
	BackgroundTransparency = 1,
	BorderSizePixel = 0,
	Size = UDim2.fromScale(1, 1),
	ZIndex = 30,
	Parent = letterbox,
})

-- Banda detrás del título (Title está centrado en 0.5, 0.06)
new("Frame", {
	Name = "TitleBand",
	BackgroundColor3 = Color3.new(1, 1, 1),
	Position = UDim2.fromScale(0.5, 0.06),
	AnchorPoint = Vector2.new(0.5, 0.5),
	Size = UDim2.fromScale(0.62, 0.1),
	Rotation = -2,
	ZIndex = 10,
	Visible = false,
	Parent = letterbox,
}, {
	new("UICorner", { CornerRadius = UDim.new(0.3, 0) }),
	stroke(0.06, GOLD),
	new("UIGradient", { Color = ColorSequence.new(Color3.fromRGB(235, 70, 90), Color3.fromRGB(150, 15, 50)), Rotation = 90 }),
})

-- Tarjeta del ganador (abajo a la izquierda, entra deslizando)
local card = new("Frame", {
	Name = "WinnerCard",
	BackgroundColor3 = Color3.new(1, 1, 1),
	Position = UDim2.fromScale(0.06, 0.74),
	AnchorPoint = Vector2.new(0, 1),
	Size = UDim2.fromScale(0.34, 0.15),
	Rotation = -3,
	ZIndex = 20,
	Visible = false,
	Parent = letterbox,
}, {
	new("UICorner", { CornerRadius = UDim.new(0.2, 0) }),
	stroke(0.05, GOLD),
	new("UIGradient", { Color = ColorSequence.new(Color3.fromRGB(150, 95, 245), Color3.fromRGB(70, 30, 150)), Rotation = 70 }),
	new("UIAspectRatioConstraint", { AspectRatio = 4 }),
})
local badge = new("Frame", {
	Name = "Badge",
	BackgroundColor3 = Color3.new(1, 1, 1),
	Position = UDim2.fromScale(0.02, 0.5),
	AnchorPoint = Vector2.new(0, 0.5),
	Size = UDim2.fromScale(1.15, 1.15),
	SizeConstraint = Enum.SizeConstraint.RelativeYY,
	Rotation = 6,
	ZIndex = 21,
	Parent = card,
}, {
	new("UICorner", { CornerRadius = UDim.new(1, 0) }),
	stroke(0.07),
	new("UIGradient", { Color = ColorSequence.new(Color3.fromRGB(255, 240, 140), Color3.fromRGB(245, 160, 20)), Rotation = 90 }),
})
local place = new("TextLabel", {
	Name = "Place",
	BackgroundTransparency = 1,
	Position = UDim2.fromScale(0.5, 0.54),
	AnchorPoint = Vector2.new(0.5, 0.5),
	Size = UDim2.fromScale(0.8, 0.62),
	FontFace = LUCKIEST,
	Text = "#1",
	TextScaled = true,
	TextColor3 = Color3.new(1, 1, 1),
	ZIndex = 22,
	Parent = badge,
}, { stroke(0.1, nil, true) })
place:SetAttribute("FontYFix", true)
local crown = new("TextLabel", {
	Name = "Crown",
	BackgroundTransparency = 1,
	Position = UDim2.fromScale(0.5, -0.12),
	AnchorPoint = Vector2.new(0.5, 0.5),
	Size = UDim2.fromScale(0.7, 0.45),
	FontFace = FREDOKA,
	Text = "👑",
	TextScaled = true,
	Rotation = -10,
	ZIndex = 23,
	Parent = badge,
})
local _ = crown
local name = new("TextLabel", {
	Name = "Name",
	BackgroundTransparency = 1,
	Position = UDim2.fromScale(0.34, 0.12),
	Size = UDim2.fromScale(0.62, 0.52),
	FontFace = LUCKIEST,
	Text = "PLAYER",
	TextScaled = true,
	TextXAlignment = Enum.TextXAlignment.Left,
	TextColor3 = Color3.new(1, 1, 1),
	ZIndex = 21,
	Parent = card,
}, { stroke(0.08, nil, true) })
name:SetAttribute("FontYFix", true)
new("TextLabel", {
	Name = "Tagline",
	BackgroundTransparency = 1,
	Position = UDim2.fromScale(0.34, 0.6),
	Size = UDim2.fromScale(0.62, 0.28),
	FontFace = FREDOKA,
	Text = "CHAMPION",
	TextScaled = true,
	TextXAlignment = Enum.TextXAlignment.Left,
	TextColor3 = GOLD,
	ZIndex = 21,
	Parent = card,
}, { stroke(0.08, nil, true) })

-- Brillo que cruza la banda del título y la tarjeta (CutsceneClient lo mueve: Shine)
local function shineClip(parent: GuiObject, radius: number, z: number)
	local clip = new("Frame", {
		Name = "ShineClip",
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		ClipsDescendants = true,
		ZIndex = z,
		Parent = parent,
	}, { new("UICorner", { CornerRadius = UDim.new(radius, 0) }) })
	new("Frame", {
		Name = "Shine",
		BackgroundColor3 = Color3.new(1, 1, 1),
		BackgroundTransparency = 0.45,
		BorderSizePixel = 0,
		Position = UDim2.fromScale(-0.3, 0.5),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Size = UDim2.fromScale(0.08, 2.2),
		Rotation = 20,
		ZIndex = z,
		Parent = clip,
	}, {
		new("UIGradient", {
			Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.5, 0), NumberSequenceKeypoint.new(1, 1) }),
		}),
	})
end
shineClip(letterbox.TitleBand, 0.3, 10)
shineClip(card, 0.2, 20)

-- Estrellas alrededor del título (giran y laten durante la cinemática)
for index, info in { { 0.17, 0.06, 0.06, -15 }, { 0.83, 0.06, 0.06, 15 }, { 0.22, 0.12, 0.035, 10 }, { 0.78, 0.12, 0.035, -10 } } do
	local starLabel = new("TextLabel", {
		Name = "Star" .. index,
		BackgroundTransparency = 1,
		Position = UDim2.fromScale(info[1], info[2]),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Size = UDim2.fromScale(info[3], info[3]),
		SizeConstraint = Enum.SizeConstraint.RelativeYY,
		FontFace = LUCKIEST,
		Text = "★",
		TextScaled = true,
		TextColor3 = GOLD,
		Rotation = info[4],
		ZIndex = 12,
		Visible = false,
		Parent = letterbox,
	}, { stroke(0.12, nil, true) })
	starLabel:SetAttribute("CutsceneStar", true)
end

-- Rayos detrás de la insignia de la tarjeta (giran)
local rays = new("Frame", {
	Name = "Rays",
	BackgroundTransparency = 1,
	Position = UDim2.fromScale(0.5, 0.5),
	AnchorPoint = Vector2.new(0.5, 0.5),
	Size = UDim2.fromScale(1.9, 1.9),
	ZIndex = 20,
	Parent = badge,
})
for index = 0, 5 do
	new("Frame", {
		BackgroundColor3 = Color3.fromRGB(255, 235, 140),
		BackgroundTransparency = 0.35,
		BorderSizePixel = 0,
		Position = UDim2.fromScale(0.5, 0.5),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Size = UDim2.fromScale(0.12, 1),
		Rotation = index * 30,
		ZIndex = 20,
		Parent = rays,
	}, {
		new("UIGradient", {
			Rotation = 90,
			Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.5, 0.1), NumberSequenceKeypoint.new(1, 1) }),
		}),
	})
end
-- La tarjeta y su insignia entran con un rebote (UIScale)
new("UIScale", { Name = "PopScale", Parent = card })
return "ok"
