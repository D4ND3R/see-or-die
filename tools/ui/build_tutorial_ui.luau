--[[
	build_tutorial_ui.luau
	Se ejecuta en Studio (execute_luau, modo Edit). Rehace StarterGui > TutorialGui > Hud y
	añade las capas nuevas del tutorial (TutorialClient las anima). Prompt no se toca.
	  Hud       tarjeta de arriba: Badge > Icon (emoji del paso), Step ("STEP 3 OF 10"),
	            Title, Text (qué hacer), KeyChip > Key (tecla / botón / gesto según el
	            dispositivo), Dots > Dot1..DotN (progreso), Progress > Fill (barra fina),
	            Skip
	  Intro     presentación a pantalla completa (Title, Subtitle)
	  Celebrate texto grande que salta al completar un paso
	  Caught    aviso "THE BLIND HEARD YOU!" (Title, Reason)
	  Complete  panel final (Title, Reward, Continue > Label)
	Todo en Scale. Repetible: borra y vuelve a crear solo estas piezas.
]]

local gui = game.StarterGui.TutorialGui
local NAVY = Color3.fromRGB(22, 26, 58)
local GOLD = Color3.fromRGB(255, 200, 50)
local LUCKIEST = Font.new("rbxasset://fonts/families/LuckiestGuy.json")
local FREDOKA = Font.new("rbxasset://fonts/families/FredokaOne.json")
local STEP_COUNT = 10

for _, name in { "Hud", "Intro", "Celebrate", "Caught", "Complete" } do
	local old = gui:FindFirstChild(name)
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

local function corner(radius: number): UICorner
	return new("UICorner", { CornerRadius = UDim.new(radius, 0) })
end

local function stroke(thickness: number, color: Color3?, contextual: boolean?): UIStroke
	return new("UIStroke", {
		Thickness = thickness,
		Color = color or NAVY,
		StrokeSizingMode = Enum.StrokeSizingMode.ScaledSize,
		ApplyStrokeMode = if contextual then Enum.ApplyStrokeMode.Contextual else Enum.ApplyStrokeMode.Border,
	})
end

local function gradient(a: Color3, b: Color3, rotation: number?): UIGradient
	return new("UIGradient", { Color = ColorSequence.new(a, b), Rotation = rotation or 90 })
end

local function label(parent: Instance, name: string, text: string, font: Font, color: Color3, position: UDim2, size: UDim2, props: { [string]: any }?): TextLabel
	local item = new("TextLabel", {
		Name = name,
		BackgroundTransparency = 1,
		Position = position,
		Size = size,
		FontFace = font,
		Text = text,
		TextScaled = true,
		TextColor3 = color,
		ZIndex = 3,
		Parent = parent,
	}, { stroke(0.08, nil, true) })
	for key, value in props or {} do
		(item :: any)[key] = value
	end
	return item
end

local function button(parent: Instance, name: string, text: string, colors: { Color3 }, position: UDim2, size: UDim2, anchor: Vector2): ImageButton
	local item = new("ImageButton", {
		Name = name,
		Image = "",
		AutoButtonColor = false,
		BackgroundColor3 = Color3.new(1, 1, 1),
		Position = position,
		Size = size,
		AnchorPoint = anchor,
		ZIndex = 4,
		Parent = parent,
	}, { corner(0.3), stroke(0.06), gradient(colors[1], colors[2]) })
	label(item, "Label", text, LUCKIEST, Color3.new(1, 1, 1), UDim2.fromScale(0.5, 0.52), UDim2.fromScale(0.86, 0.66), { AnchorPoint = Vector2.new(0.5, 0.5), ZIndex = 5 })
	return item
end

local CRIMSON = { Color3.fromRGB(235, 70, 90), Color3.fromRGB(150, 15, 50) }
local GREEN = { Color3.fromRGB(196, 255, 90), Color3.fromRGB(48, 190, 70) }

-- Título con LuckiestGuy (necesita el ajuste vertical FontYFix)
local function heading(parent: Instance, name: string, text: string, color: Color3, position: UDim2, size: UDim2, props: { [string]: any }?): TextLabel
	local item = label(parent, name, text, LUCKIEST, color, position, size, props)
	item:SetAttribute("FontYFix", true)
	new("UIPadding", { Name = "FontYFix", PaddingTop = UDim.new(0.14, 0), Parent = item })
	return item
end

-- Rayos de luz (decoración detrás de paneles)
local function rays(parent: Instance, name: string, position: UDim2, size: number, zIndex: number): Frame
	local holder = new("Frame", {
		Name = name,
		BackgroundTransparency = 1,
		Position = position,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Size = UDim2.fromScale(size, size),
		SizeConstraint = Enum.SizeConstraint.RelativeYY,
		ZIndex = zIndex,
		Parent = parent,
	})
	for index = 0, 7 do
		new("Frame", {
			Name = "Ray",
			BackgroundColor3 = Color3.fromRGB(255, 225, 130),
			BackgroundTransparency = 0.8,
			BorderSizePixel = 0,
			Position = UDim2.fromScale(0.5, 0.5),
			AnchorPoint = Vector2.new(0.5, 0.5),
			Size = UDim2.fromScale(0.08, 1),
			Rotation = index * 22.5,
			ZIndex = zIndex,
			Parent = holder,
		}, {
			new("UIGradient", {
				Rotation = 90,
				Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.5, 0), NumberSequenceKeypoint.new(1, 1) }),
			}),
		})
	end
	return holder
end

--------------------------------------------------------------------------------
-- Hud (tarjeta de arriba, debajo de la barra de monedas)
--------------------------------------------------------------------------------
local hud = new("Frame", {
	Name = "Hud",
	BackgroundColor3 = Color3.new(1, 1, 1),
	Position = UDim2.fromScale(0.5, 0.085),
	AnchorPoint = Vector2.new(0.5, 0),
	Size = UDim2.fromScale(0.46, 0.2),
	Visible = false,
	ZIndex = 2,
	Parent = gui,
}, {
	corner(0.2),
	stroke(0.014, GOLD),
	gradient(CRIMSON[1], CRIMSON[2]),
	new("UIAspectRatioConstraint", { AspectRatio = 4.2 }),
})
-- Brillo superior (franja clara)
new("Frame", {
	Name = "Gloss",
	BackgroundColor3 = Color3.new(1, 1, 1),
	BackgroundTransparency = 0.88,
	BorderSizePixel = 0,
	Position = UDim2.fromScale(0.5, 0.05),
	AnchorPoint = Vector2.new(0.5, 0),
	Size = UDim2.fromScale(0.96, 0.32),
	ZIndex = 2,
	Parent = hud,
}, { corner(0.5) })
local badge = new("Frame", {
	Name = "Badge",
	BackgroundColor3 = Color3.new(1, 1, 1),
	Position = UDim2.fromScale(-0.02, 0.5),
	AnchorPoint = Vector2.new(0, 0.5),
	Size = UDim2.fromScale(1.08, 1.08),
	SizeConstraint = Enum.SizeConstraint.RelativeYY,
	ZIndex = 4,
	Parent = hud,
}, { corner(1), stroke(0.07, GOLD), gradient(Color3.fromRGB(255, 240, 160), Color3.fromRGB(245, 160, 30)) })
label(badge, "Icon", "🏃", FREDOKA, Color3.new(1, 1, 1), UDim2.fromScale(0.5, 0.5), UDim2.fromScale(0.66, 0.66), { AnchorPoint = Vector2.new(0.5, 0.5), ZIndex = 5 })
-- "STEP 1 OF 10" en una píldora
local stepPill = new("Frame", {
	Name = "StepPill",
	BackgroundColor3 = NAVY,
	BackgroundTransparency = 0.15,
	Position = UDim2.fromScale(0.27, 0.1),
	Size = UDim2.fromScale(0.2, 0.2),
	ZIndex = 3,
	Parent = hud,
}, { corner(1) })
label(stepPill, "Step", "STEP 1 OF 10", FREDOKA, Color3.fromRGB(255, 225, 150), UDim2.fromScale(0.5, 0.5), UDim2.fromScale(0.86, 0.72), { AnchorPoint = Vector2.new(0.5, 0.5), ZIndex = 4 })
heading(hud, "Title", "MOVE", GOLD, UDim2.fromScale(0.27, 0.3), UDim2.fromScale(0.48, 0.28), { TextXAlignment = Enum.TextXAlignment.Left })
label(hud, "Text", "Use WASD to walk into the green ring.", FREDOKA, Color3.new(1, 1, 1), UDim2.fromScale(0.27, 0.58), UDim2.fromScale(0.5, 0.24), {
	TextXAlignment = Enum.TextXAlignment.Left,
	TextYAlignment = Enum.TextYAlignment.Top,
	TextWrapped = true,
	RichText = true,
})
-- Tecla / botón / gesto del paso (tecla de teclado con relieve)
local chip = new("Frame", {
	Name = "KeyChip",
	BackgroundColor3 = Color3.new(1, 1, 1),
	Position = UDim2.fromScale(0.97, 0.55),
	AnchorPoint = Vector2.new(1, 0.5),
	Size = UDim2.fromScale(0.19, 0.5),
	ZIndex = 4,
	Parent = hud,
}, { corner(0.28), stroke(0.05), gradient(Color3.fromRGB(255, 255, 255), Color3.fromRGB(205, 210, 235)) })
new("Frame", {
	Name = "Base",
	BackgroundColor3 = Color3.fromRGB(120, 125, 160),
	Position = UDim2.fromScale(0.5, 1),
	AnchorPoint = Vector2.new(0.5, 0.75),
	Size = UDim2.fromScale(1, 0.32),
	ZIndex = 3,
	Parent = chip,
}, { corner(0.5) })
label(chip, "Key", "WASD", LUCKIEST, NAVY, UDim2.fromScale(0.5, 0.52), UDim2.fromScale(0.82, 0.6), { AnchorPoint = Vector2.new(0.5, 0.5), ZIndex = 5 }):FindFirstChildOfClass("UIStroke"):Destroy()
label(hud, "KeyCaption", "PRESS", FREDOKA, Color3.fromRGB(255, 225, 150), UDim2.fromScale(0.875, 0.08), UDim2.fromScale(0.19, 0.17), { AnchorPoint = Vector2.new(0.5, 0), ZIndex = 4 })
-- Saltar: debajo de la tarjeta, a la derecha
local skip = button(hud, "Skip", "SKIP", { Color3.fromRGB(150, 155, 185), Color3.fromRGB(90, 95, 130) }, UDim2.fromScale(0.97, 1.08), UDim2.fromScale(0.12, 0.24), Vector2.new(1, 0))
skip.ZIndex = 4
-- Puntos de progreso
local dots = new("Frame", {
	Name = "Dots",
	BackgroundTransparency = 1,
	Position = UDim2.fromScale(0.27, 0.9),
	AnchorPoint = Vector2.new(0, 0.5),
	Size = UDim2.fromScale(0.5, 0.09),
	ZIndex = 3,
	Parent = hud,
}, {
	new("UIListLayout", {
		FillDirection = Enum.FillDirection.Horizontal,
		Padding = UDim.new(0.018, 0),
		VerticalAlignment = Enum.VerticalAlignment.Center,
		SortOrder = Enum.SortOrder.LayoutOrder,
	}),
})
for index = 1, STEP_COUNT do
	new("Frame", {
		Name = "Dot" .. index,
		LayoutOrder = index,
		BackgroundColor3 = Color3.fromRGB(80, 80, 120),
		Size = UDim2.fromScale(0.082, 1),
		ZIndex = 3,
		Parent = dots,
	}, { corner(1), stroke(0.15) })
end
-- Barra fina (compatibilidad: Progress > Fill)
new("Frame", {
	Name = "Progress",
	BackgroundColor3 = Color3.fromRGB(40, 35, 90),
	Position = UDim2.fromScale(0.5, 1),
	AnchorPoint = Vector2.new(0.5, 1),
	Size = UDim2.fromScale(0.9, 0.035),
	ZIndex = 3,
	Visible = false,
	Parent = hud,
}, {
	corner(1),
	new("Frame", { Name = "Fill", BackgroundColor3 = GOLD, Size = UDim2.fromScale(0, 1), ZIndex = 4 }, { corner(1) }),
})

--------------------------------------------------------------------------------
-- Intro
--------------------------------------------------------------------------------
local intro = new("Frame", {
	Name = "Intro",
	BackgroundTransparency = 1,
	Size = UDim2.fromScale(1, 1),
	Visible = false,
	ZIndex = 20,
	Parent = gui,
})
rays(intro, "Rays", UDim2.fromScale(0.5, 0.42), 1.1, 19)
local introBand = new("Frame", {
	Name = "Band",
	BackgroundColor3 = Color3.new(1, 1, 1),
	Position = UDim2.fromScale(0.5, 0.42),
	AnchorPoint = Vector2.new(0.5, 0.5),
	Size = UDim2.fromScale(0.62, 0.15),
	Rotation = -3,
	ZIndex = 20,
	Parent = intro,
}, { corner(0.3), stroke(0.05, GOLD), gradient(CRIMSON[1], CRIMSON[2]) })
heading(introBand, "Title", "WELCOME TO SEE OR DIE!", GOLD, UDim2.fromScale(0.5, 0.52), UDim2.fromScale(0.92, 0.74), { AnchorPoint = Vector2.new(0.5, 0.5), ZIndex = 21 })
local subtitlePill = new("Frame", {
	Name = "SubtitlePill",
	BackgroundColor3 = NAVY,
	BackgroundTransparency = 0.1,
	Position = UDim2.fromScale(0.5, 0.56),
	AnchorPoint = Vector2.new(0.5, 0.5),
	Size = UDim2.fromScale(0.44, 0.065),
	ZIndex = 20,
	Parent = intro,
}, { corner(1), stroke(0.06, GOLD) })
label(subtitlePill, "Subtitle", "Learn to survive the Blind in 10 quick steps", FREDOKA, Color3.new(1, 1, 1), UDim2.fromScale(0.5, 0.5), UDim2.fromScale(0.92, 0.7), { AnchorPoint = Vector2.new(0.5, 0.5), ZIndex = 21 })

--------------------------------------------------------------------------------
-- Celebrate
--------------------------------------------------------------------------------
local celebrate = heading(gui, "Celebrate", "NICE!", Color3.new(1, 1, 1), UDim2.fromScale(0.5, 0.4), UDim2.fromScale(0.4, 0.13), {
	AnchorPoint = Vector2.new(0.5, 0.5),
	Visible = false,
	ZIndex = 15,
	Rotation = -6,
})
celebrate:FindFirstChildOfClass("UIStroke").Thickness = 0.1
new("UIScale", { Name = "Pop", Parent = celebrate })
gradient(Color3.fromRGB(255, 250, 190), Color3.fromRGB(255, 170, 30)).Parent = celebrate

--------------------------------------------------------------------------------
-- Caught
--------------------------------------------------------------------------------
local caughtFrame = new("Frame", {
	Name = "Caught",
	BackgroundColor3 = Color3.new(1, 1, 1),
	Position = UDim2.fromScale(0.5, 0.42),
	AnchorPoint = Vector2.new(0.5, 0.5),
	Size = UDim2.fromScale(0.44, 0.17),
	Visible = false,
	ZIndex = 16,
	Parent = gui,
}, {
	corner(0.25),
	stroke(0.03, Color3.fromRGB(255, 230, 230)),
	gradient(Color3.fromRGB(255, 80, 80), Color3.fromRGB(150, 15, 30)),
	new("UIAspectRatioConstraint", { AspectRatio = 4.2 }),
	new("UIScale", { Name = "Pop" }),
})
local eye = new("Frame", {
	Name = "Badge",
	BackgroundColor3 = Color3.new(1, 1, 1),
	Position = UDim2.fromScale(-0.03, 0.5),
	AnchorPoint = Vector2.new(0, 0.5),
	Size = UDim2.fromScale(1.15, 1.15),
	SizeConstraint = Enum.SizeConstraint.RelativeYY,
	ZIndex = 17,
	Parent = caughtFrame,
}, { corner(1), stroke(0.07, Color3.fromRGB(255, 230, 230)), gradient(Color3.fromRGB(60, 50, 90), NAVY) })
label(eye, "Icon", "👂", FREDOKA, Color3.new(1, 1, 1), UDim2.fromScale(0.5, 0.5), UDim2.fromScale(0.64, 0.64), { AnchorPoint = Vector2.new(0.5, 0.5), ZIndex = 18 })
heading(caughtFrame, "Title", "THE BLIND HEARD YOU!", Color3.new(1, 1, 1), UDim2.fromScale(0.62, 0.34), UDim2.fromScale(0.68, 0.42), { AnchorPoint = Vector2.new(0.5, 0.5), ZIndex = 17 })
label(caughtFrame, "Reason", "Don't sprint near it. Try again!", FREDOKA, Color3.fromRGB(255, 230, 230), UDim2.fromScale(0.62, 0.74), UDim2.fromScale(0.68, 0.3), { AnchorPoint = Vector2.new(0.5, 0.5), ZIndex = 17, TextWrapped = true })

--------------------------------------------------------------------------------
-- Complete (mismo estilo que el "YOU GOT IT!" de los rolls)
--------------------------------------------------------------------------------
local complete = new("Frame", {
	Name = "Complete",
	BackgroundColor3 = Color3.new(1, 1, 1),
	Position = UDim2.fromScale(0.5, 0.5),
	AnchorPoint = Vector2.new(0.5, 0.5),
	Size = UDim2.fromScale(0.5, 0.5),
	Visible = false,
	ZIndex = 18,
	Parent = gui,
}, {
	corner(0.08),
	stroke(0.02, GOLD),
	gradient(CRIMSON[1], CRIMSON[2]),
	new("UIAspectRatioConstraint", { AspectRatio = 1.15 }),
	new("UIScale", { Name = "Pop" }),
})
rays(complete, "Rays", UDim2.fromScale(0.5, 0.36), 0.9, 18)
local banner = new("Frame", {
	Name = "Banner",
	BackgroundColor3 = Color3.new(1, 1, 1),
	Position = UDim2.fromScale(0.5, 0.02),
	AnchorPoint = Vector2.new(0.5, 0.5),
	Size = UDim2.fromScale(0.92, 0.15),
	Rotation = -2,
	ZIndex = 20,
	Parent = complete,
}, { corner(0.3), stroke(0.05, GOLD), gradient(Color3.fromRGB(150, 95, 245), Color3.fromRGB(60, 25, 140)) })
heading(banner, "Title", "TUTORIAL COMPLETE!", GOLD, UDim2.fromScale(0.5, 0.52), UDim2.fromScale(0.9, 0.76), { AnchorPoint = Vector2.new(0.5, 0.5), ZIndex = 21 })
local circle = new("Frame", {
	Name = "Circle",
	BackgroundColor3 = Color3.new(1, 1, 1),
	Position = UDim2.fromScale(0.5, 0.38),
	AnchorPoint = Vector2.new(0.5, 0.5),
	Size = UDim2.fromScale(0.38, 0.38),
	SizeConstraint = Enum.SizeConstraint.RelativeYY,
	ZIndex = 19,
	Parent = complete,
}, { corner(1), stroke(0.05, GOLD), gradient(Color3.fromRGB(255, 240, 160), Color3.fromRGB(245, 160, 30)) })
label(circle, "Trophy", "🏆", FREDOKA, Color3.new(1, 1, 1), UDim2.fromScale(0.5, 0.5), UDim2.fromScale(0.66, 0.66), { AnchorPoint = Vector2.new(0.5, 0.5), ZIndex = 20 })
heading(complete, "Subtitle", "YOU'RE READY TO SURVIVE!", Color3.new(1, 1, 1), UDim2.fromScale(0.5, 0.62), UDim2.fromScale(0.86, 0.09), { AnchorPoint = Vector2.new(0.5, 0.5), ZIndex = 20 })
local rewardPill = new("Frame", {
	Name = "RewardPill",
	BackgroundColor3 = NAVY,
	BackgroundTransparency = 0.1,
	Position = UDim2.fromScale(0.5, 0.74),
	AnchorPoint = Vector2.new(0.5, 0.5),
	Size = UDim2.fromScale(0.78, 0.1),
	ZIndex = 19,
	Parent = complete,
}, { corner(1), stroke(0.06, GOLD) })
label(rewardPill, "Reward", "Reward: +500 coins", FREDOKA, GOLD, UDim2.fromScale(0.5, 0.5), UDim2.fromScale(0.9, 0.7), { AnchorPoint = Vector2.new(0.5, 0.5), ZIndex = 20 })
local continue = button(complete, "Continue", "LET'S PLAY!", GREEN, UDim2.fromScale(0.5, 0.96), UDim2.fromScale(0.5, 0.12), Vector2.new(0.5, 1))
continue.ZIndex = 20
continue:FindFirstChild("Label").ZIndex = 21
return "ok"
