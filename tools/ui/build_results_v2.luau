--[[
	build_results_v2.luau
	Se ejecuta en Studio (execute_luau, modo Edit). Rehace StarterGui > ResultsGui > Summary
	(el panel de resultados al acabar una ronda) y sus plantillas (Templates > StatRow,
	RewardRow) con el mismo estilo que el "YOU GOT IT!" de los rolls (build_shop_v5):
	panel carmesí con borde dorado, cinta "RESULTS", rayos detrás, tarjetas oscuras para
	las estadísticas y los premios, píldora del total y botón verde.
	Contrato con CutsceneClient (no cambia): Result, Mode, Stats, Rewards (hijos directos
	de Summary, con UIListLayout), Total > Icon / Amount / Multiplier, Continue > Label.
	Todo en Scale. Repetible.
]]

local AssetIds = require(game.ReplicatedStorage.Shared.Modules.AssetIds:Clone())

local gui = game.StarterGui.ResultsGui
local summary = gui.Summary
local templates = gui.Templates

local NAVY = Color3.fromRGB(22, 26, 58)
local GOLD = Color3.fromRGB(255, 205, 60)
local LUCKIEST = Font.new("rbxasset://fonts/families/LuckiestGuy.json")
local FREDOKA = Font.new("rbxasset://fonts/families/FredokaOne.json")
local CRIMSON = { Color3.fromRGB(235, 70, 90), Color3.fromRGB(150, 15, 50) }
local PURPLE = { Color3.fromRGB(150, 95, 245), Color3.fromRGB(60, 25, 140) }
local GREEN = { Color3.fromRGB(196, 255, 90), Color3.fromRGB(48, 190, 70) }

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

local function gradient(colors: { Color3 }, rotation: number?): UIGradient
	return new("UIGradient", { Color = ColorSequence.new(colors[1], colors[2]), Rotation = rotation or 90 })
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
		ZIndex = 4,
		Parent = parent,
	}, { stroke(0.08, nil, true) })
	for key, value in props or {} do
		(item :: any)[key] = value
	end
	if font == LUCKIEST then
		item:SetAttribute("FontYFix", true)
		new("UIPadding", { Name = "FontYFix", PaddingTop = UDim.new(0.14, 0), Parent = item })
	end
	return item
end

-- Tarjeta oscura con cabecera (STATS / REWARDS)
local function card(name: string, title: string, x: number)
	local frame = new("Frame", {
		Name = name,
		BackgroundColor3 = NAVY,
		BackgroundTransparency = 0.35,
		Position = UDim2.fromScale(x, 0.4),
		Size = UDim2.fromScale(0.43, 0.39),
		ZIndex = 2,
		Parent = summary,
	}, { corner(0.08), stroke(0.012, Color3.fromRGB(255, 160, 170)) })
	local header = new("Frame", {
		Name = "Header",
		BackgroundColor3 = Color3.new(1, 1, 1),
		Position = UDim2.fromScale(0.5, 0),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Size = UDim2.fromScale(0.5, 0.17),
		ZIndex = 3,
		Parent = frame,
	}, { corner(1), stroke(0.06, GOLD), gradient(PURPLE) })
	label(header, "Label", title, LUCKIEST, Color3.new(1, 1, 1), UDim2.fromScale(0.5, 0.52), UDim2.fromScale(0.86, 0.78), { AnchorPoint = Vector2.new(0.5, 0.5) })
	return frame
end

-- Lista (hijo directo de Summary: CutsceneClient la busca así)
local function list(name: string, x: number): Frame
	return new("Frame", {
		Name = name,
		BackgroundTransparency = 1,
		Position = UDim2.fromScale(x, 0.465),
		Size = UDim2.fromScale(0.39, 0.3),
		ZIndex = 3,
		Parent = summary,
	}, {
		new("UIListLayout", {
			Padding = UDim.new(0.03, 0),
			SortOrder = Enum.SortOrder.LayoutOrder,
			VerticalAlignment = Enum.VerticalAlignment.Top,
		}),
	})
end

--------------------------------------------------------------------------------
-- Panel
--------------------------------------------------------------------------------
for _, child in summary:GetChildren() do
	child:Destroy()
end
summary.Image = ""
summary.BackgroundTransparency = 0
summary.BackgroundColor3 = Color3.new(1, 1, 1)
summary.AnchorPoint = Vector2.new(0.5, 0.5)
summary.Position = UDim2.fromScale(0.5, 0.53)
summary.Size = UDim2.fromScale(0.62, 0.72)
new("UIAspectRatioConstraint", { AspectRatio = 1.45, Parent = summary })
corner(0.06).Parent = summary
stroke(0.016, GOLD).Parent = summary
gradient(CRIMSON).Parent = summary

-- Rayos de luz detrás del resultado (CutsceneClient los hace girar)
local rays = new("Frame", {
	Name = "Rays",
	BackgroundTransparency = 1,
	Position = UDim2.fromScale(0.5, 0.22),
	AnchorPoint = Vector2.new(0.5, 0.5),
	Size = UDim2.fromScale(0.75, 0.75),
	SizeConstraint = Enum.SizeConstraint.RelativeYY,
	ZIndex = 1,
	Parent = summary,
})
for index = 0, 7 do
	new("Frame", {
		Name = "Ray",
		BackgroundColor3 = Color3.fromRGB(255, 225, 130),
		BackgroundTransparency = 0.82,
		BorderSizePixel = 0,
		Position = UDim2.fromScale(0.5, 0.5),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Size = UDim2.fromScale(0.08, 1),
		Rotation = index * 22.5,
		ZIndex = 1,
		Parent = rays,
	}, {
		new("UIGradient", {
			Rotation = 90,
			Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.5, 0), NumberSequenceKeypoint.new(1, 1) }),
		}),
	})
end
-- Franja clara de brillo arriba
new("Frame", {
	Name = "Gloss",
	BackgroundColor3 = Color3.new(1, 1, 1),
	BackgroundTransparency = 0.9,
	BorderSizePixel = 0,
	Position = UDim2.fromScale(0.5, 0.02),
	AnchorPoint = Vector2.new(0.5, 0),
	Size = UDim2.fromScale(0.97, 0.18),
	ZIndex = 1,
	Parent = summary,
}, { corner(0.4) })

-- Cinta "RESULTS" sobre el borde de arriba
local banner = new("Frame", {
	Name = "Banner",
	BackgroundColor3 = Color3.new(1, 1, 1),
	Position = UDim2.fromScale(0.5, 0.01),
	AnchorPoint = Vector2.new(0.5, 0.5),
	Size = UDim2.fromScale(0.5, 0.14),
	Rotation = -2,
	ZIndex = 6,
	Parent = summary,
}, { corner(0.3), stroke(0.05, GOLD), gradient(PURPLE) })
label(banner, "Title", "RESULTS", LUCKIEST, GOLD, UDim2.fromScale(0.5, 0.52), UDim2.fromScale(0.86, 0.78), { AnchorPoint = Vector2.new(0.5, 0.5), ZIndex = 7 })

label(summary, "Result", "VICTORY!", LUCKIEST, GOLD, UDim2.fromScale(0.5, 0.2), UDim2.fromScale(0.74, 0.15), { AnchorPoint = Vector2.new(0.5, 0.5), ZIndex = 5 }):FindFirstChildOfClass("UIStroke").Thickness = 0.1
local modePill = new("Frame", {
	Name = "ModePill",
	BackgroundColor3 = NAVY,
	BackgroundTransparency = 0.15,
	Position = UDim2.fromScale(0.5, 0.315),
	AnchorPoint = Vector2.new(0.5, 0.5),
	Size = UDim2.fromScale(0.46, 0.065),
	ZIndex = 4,
	Parent = summary,
}, { corner(1), stroke(0.06, GOLD) })
label(modePill, "Mode", "Classic · Survivor", FREDOKA, Color3.new(1, 1, 1), UDim2.fromScale(0.5, 0.5), UDim2.fromScale(0.9, 0.72), { AnchorPoint = Vector2.new(0.5, 0.5), ZIndex = 5 })

card("StatsCard", "STATS", 0.05)
card("RewardsCard", "REWARDS", 0.52)
list("Stats", 0.07)
list("Rewards", 0.54)

-- Total ganado
local total = new("Frame", {
	Name = "Total",
	BackgroundColor3 = NAVY,
	BackgroundTransparency = 0.1,
	Position = UDim2.fromScale(0.05, 0.94),
	AnchorPoint = Vector2.new(0, 1),
	Size = UDim2.fromScale(0.5, 0.11),
	ZIndex = 3,
	Parent = summary,
}, { corner(1), stroke(0.05, GOLD) })
new("ImageLabel", {
	Name = "Icon",
	BackgroundTransparency = 1,
	Position = UDim2.fromScale(0.02, 0.5),
	AnchorPoint = Vector2.new(0, 0.5),
	Size = UDim2.fromScale(1.25, 1.25),
	SizeConstraint = Enum.SizeConstraint.RelativeYY,
	Image = AssetIds.Images.IconCoin or "",
	ScaleType = Enum.ScaleType.Fit,
	ZIndex = 5,
	Parent = total,
})
label(total, "Amount", "+0", LUCKIEST, GOLD, UDim2.fromScale(0.25, 0.5), UDim2.fromScale(0.48, 0.78), { AnchorPoint = Vector2.new(0, 0.5), TextXAlignment = Enum.TextXAlignment.Left })
local multiplier = new("TextLabel", {
	Name = "Multiplier",
	BackgroundColor3 = Color3.new(1, 1, 1),
	Position = UDim2.fromScale(0.97, 0.5),
	AnchorPoint = Vector2.new(1, 0.5),
	Size = UDim2.fromScale(0.24, 0.72),
	FontFace = LUCKIEST,
	Text = "x2",
	TextScaled = true,
	TextColor3 = Color3.new(1, 1, 1),
	ZIndex = 5,
	Parent = total,
}, { corner(1), stroke(0.08, nil, true), gradient(PURPLE) })
multiplier:SetAttribute("FontYFix", true)
new("UIPadding", { Name = "FontYFix", PaddingTop = UDim.new(0.2, 0), PaddingBottom = UDim.new(0.06, 0), Parent = multiplier })

-- Continuar (botón verde como los de compra)
local continue = new("ImageButton", {
	Name = "Continue",
	Image = "",
	AutoButtonColor = false,
	BackgroundColor3 = Color3.new(1, 1, 1),
	Position = UDim2.fromScale(0.95, 0.945),
	AnchorPoint = Vector2.new(1, 1),
	Size = UDim2.fromScale(0.36, 0.12),
	ZIndex = 4,
	Parent = summary,
}, { corner(0.3), stroke(0.05), gradient(GREEN) })
label(continue, "Label", "CONTINUE", LUCKIEST, Color3.new(1, 1, 1), UDim2.fromScale(0.5, 0.52), UDim2.fromScale(0.84, 0.66), { AnchorPoint = Vector2.new(0.5, 0.5), ZIndex = 5 })

--------------------------------------------------------------------------------
-- Plantillas de fila
--------------------------------------------------------------------------------
for _, name in { "StatRow", "RewardRow" } do
	local old = templates:FindFirstChild(name)
	if old then
		old:Destroy()
	end
end
local statRow = new("Frame", {
	Name = "StatRow",
	BackgroundColor3 = Color3.new(1, 1, 1),
	BackgroundTransparency = 0.9,
	Size = UDim2.fromScale(1, 0.22),
	Visible = false,
	ZIndex = 4,
	Parent = templates,
}, { corner(0.4) })
new("ImageLabel", {
	Name = "Icon",
	BackgroundTransparency = 1,
	Position = UDim2.fromScale(0.02, 0.5),
	AnchorPoint = Vector2.new(0, 0.5),
	Size = UDim2.fromScale(0.85, 0.85),
	SizeConstraint = Enum.SizeConstraint.RelativeYY,
	ScaleType = Enum.ScaleType.Fit,
	ZIndex = 5,
	Parent = statRow,
})
label(statRow, "Label", "Eliminations", FREDOKA, Color3.new(1, 1, 1), UDim2.fromScale(0.15, 0.5), UDim2.fromScale(0.55, 0.62), { AnchorPoint = Vector2.new(0, 0.5), TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 5 })
label(statRow, "Value", "0", LUCKIEST, GOLD, UDim2.fromScale(0.97, 0.5), UDim2.fromScale(0.3, 0.7), { AnchorPoint = Vector2.new(1, 0.5), TextXAlignment = Enum.TextXAlignment.Right, ZIndex = 5 })

local rewardRow = new("Frame", {
	Name = "RewardRow",
	BackgroundColor3 = Color3.new(1, 1, 1),
	BackgroundTransparency = 0.9,
	Size = UDim2.fromScale(1, 0.22),
	Visible = false,
	ZIndex = 4,
	Parent = templates,
}, { corner(0.4) })
label(rewardRow, "Label", "Victory", FREDOKA, Color3.new(1, 1, 1), UDim2.fromScale(0.04, 0.5), UDim2.fromScale(0.62, 0.62), { AnchorPoint = Vector2.new(0, 0.5), TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 5 })
label(rewardRow, "Value", "+0", LUCKIEST, Color3.fromRGB(150, 255, 140), UDim2.fromScale(0.97, 0.5), UDim2.fromScale(0.32, 0.7), { AnchorPoint = Vector2.new(1, 0.5), TextXAlignment = Enum.TextXAlignment.Right, ZIndex = 5 })

gui:SetAttribute("LayoutVersion", 2)
return "ok"
