--[[
	build_shop_v5.luau
	Se ejecuta una vez en Studio (execute_luau, modo Edit). Rehace el contenido de las
	páginas Rolls, Passes y Currency de StarterGui > ShopGui con el estilo de las
	referencias de "shop references/":
	  · Rolls y Passes: toda la página hace scroll (Grid). Primera pantalla: destacada a la
	    izquierda y 3 tarjetas a la derecha; al bajar, el resto en dos columnas.
	  · Currency: tarjetas grandes de colores en dos columnas y la barra de multiplicadores
	    (Boosts) abajo.
	  · Daily: plantilla Templates > DailyCard (tarjeta horizontal roja) en rejilla 3 x 2.
	  · Spin > Result: el panel de "YOU GOT IT!".
	Todo en Scale. Cada tarjeta lleva su atributo (SpinId, PassId, ProductId): ShopClient
	solo pone el precio y si ya lo tienes. Marca ShopGui con LayoutVersion = 5.
]]

local ShopConfig = require(game.ReplicatedStorage.Settings.ShopConfig:Clone())
local Rarity = require(game.ReplicatedStorage.Settings.RarityConfig:Clone())
local AssetIds = require(game.ReplicatedStorage.Shared.Modules.AssetIds:Clone())

local shopGui = game.StarterGui.ShopGui
local pages = shopGui.Panel.Pages

local NAVY = Color3.fromRGB(22, 26, 58)
local LUCKIEST = Font.new("rbxasset://fonts/families/LuckiestGuy.json")
local FREDOKA = Font.new("rbxasset://fonts/families/FredokaOne.json")
local TITLE_COLORS = {
	Color3.fromRGB(255, 230, 120),
	Color3.fromRGB(255, 154, 213),
	Color3.fromRGB(157, 255, 208),
	Color3.fromRGB(159, 211, 255),
}

-- Paletas { claro, oscuro } de las tarjetas
type Palette = { Color3 }
local PALETTES: { [string]: Palette } = {
	Crimson = { Color3.fromRGB(235, 70, 90), Color3.fromRGB(150, 15, 50) },
	Teal = { Color3.fromRGB(60, 205, 175), Color3.fromRGB(15, 115, 110) },
	Blue = { Color3.fromRGB(95, 155, 255), Color3.fromRGB(40, 65, 190) },
	Purple = { Color3.fromRGB(185, 110, 255), Color3.fromRGB(95, 35, 175) },
	Orange = { Color3.fromRGB(255, 165, 60), Color3.fromRGB(215, 75, 30) },
	Pink = { Color3.fromRGB(255, 120, 190), Color3.fromRGB(190, 40, 120) },
	Navy = { Color3.fromRGB(60, 70, 140), Color3.fromRGB(22, 26, 58) },
}
local GOLD = Color3.fromRGB(255, 205, 60)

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

local function stroke(thickness: number, color: Color3?): UIStroke
	return new("UIStroke", {
		Thickness = thickness,
		Color = color or NAVY,
		StrokeSizingMode = Enum.StrokeSizingMode.ScaledSize,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
	})
end

local function textStroke(thickness: number): UIStroke
	return new("UIStroke", {
		Thickness = thickness,
		Color = NAVY,
		StrokeSizingMode = Enum.StrokeSizingMode.ScaledSize,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual,
	})
end

local function gradient(top: Color3, bottom: Color3, rotation: number?): UIGradient
	return new("UIGradient", { Color = ColorSequence.new(top, bottom), Rotation = rotation or 90 })
end

-- Texto con la fuente de título (LuckiestGuy necesita el ajuste vertical FontYFix)
local function title(parent: Instance, name: string, text: string, color: Color3, position: UDim2, size: UDim2, anchor: Vector2?, align: Enum.TextXAlignment?): TextLabel
	local label = new("TextLabel", {
		Name = name,
		BackgroundTransparency = 1,
		Position = position,
		Size = size,
		AnchorPoint = anchor or Vector2.zero,
		FontFace = LUCKIEST,
		Text = text,
		TextColor3 = color,
		TextScaled = true,
		RichText = true,
		TextXAlignment = align or Enum.TextXAlignment.Left,
		ZIndex = 4,
		Parent = parent,
	}, { textStroke(0.08) })
	label:SetAttribute("FontYFix", true)
	new("UIPadding", { Name = "FontYFix", PaddingTop = UDim.new(0.14, 0), Parent = label })
	return label
end

local function body(parent: Instance, name: string, text: string, position: UDim2, size: UDim2, align: Enum.TextXAlignment?): TextLabel
	return new("TextLabel", {
		Name = name,
		BackgroundTransparency = 1,
		Position = position,
		Size = size,
		FontFace = FREDOKA,
		Text = text,
		TextColor3 = Color3.new(1, 1, 1),
		TextScaled = true,
		RichText = true,
		TextWrapped = true,
		TextXAlignment = align or Enum.TextXAlignment.Center,
		TextYAlignment = Enum.TextYAlignment.Top,
		ZIndex = 4,
		Parent = parent,
	}, { textStroke(0.06) })
end

-- Línea de guiones bajo el título
local function underline(parent: Instance, color: Color3, position: UDim2, size: UDim2)
	new("TextLabel", {
		Name = "Underline",
		BackgroundTransparency = 1,
		Position = position,
		Size = size,
		FontFace = FREDOKA,
		Text = string.rep("- ", 40),
		TextColor3 = color,
		TextTransparency = 0.25,
		TextScaled = true,
		TextXAlignment = Enum.TextXAlignment.Left,
		ClipsDescendants = true,
		ZIndex = 4,
		Parent = parent,
	})
end

-- Círculo con el icono
local function iconBadge(parent: Instance, iconKey: string, position: UDim2, size: UDim2, anchor: Vector2, ring: Color3, palette: Palette?)
	local tint = palette or PALETTES.Pink
	local circle = new("Frame", {
		Name = "Circle",
		BackgroundColor3 = Color3.fromRGB(255, 120, 160),
		Position = position,
		Size = size,
		AnchorPoint = anchor,
		SizeConstraint = Enum.SizeConstraint.RelativeYY,
		ZIndex = 3,
		Parent = parent,
	}, { corner(1), stroke(0.04, ring), gradient(tint[1]:Lerp(Color3.new(1, 1, 1), 0.35), tint[2]) })
	new("ImageLabel", {
		Name = "Icon",
		BackgroundTransparency = 1,
		Position = UDim2.fromScale(0.5, 0.5),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Size = UDim2.fromScale(0.78, 0.78),
		Image = AssetIds.Images[iconKey] or "",
		ScaleType = Enum.ScaleType.Fit,
		ZIndex = 4,
		Parent = circle,
	})
end

-- Botón verde de precio (ShopClient rellena Icon y Amount)
local function buyButton(parent: Instance, position: UDim2, size: UDim2, anchor: Vector2): ImageButton
	-- Se ancla siempre en el centro: la animación de pulsar lo agranda desde ahí
	position = UDim2.new(
		position.X.Scale + (0.5 - anchor.X) * size.X.Scale, 0,
		position.Y.Scale + (0.5 - anchor.Y) * size.Y.Scale, 0
	)
	anchor = Vector2.new(0.5, 0.5)
	local button = new("ImageButton", {
		Name = "Buy",
		BackgroundColor3 = Color3.new(1, 1, 1),
		Image = "",
		AutoButtonColor = false,
		Position = position,
		Size = size,
		AnchorPoint = anchor,
		ZIndex = 4,
		Parent = parent,
	}, {
		corner(0.22),
		stroke(0.05),
		gradient(Color3.fromRGB(196, 255, 90), Color3.fromRGB(48, 190, 70)),
		new("Frame", {
			Name = "Shine",
			BackgroundColor3 = Color3.new(1, 1, 1),
			BackgroundTransparency = 0.7,
			Position = UDim2.fromScale(0.5, 0.07),
			AnchorPoint = Vector2.new(0.5, 0),
			Size = UDim2.fromScale(0.92, 0.4),
			ZIndex = 5,
		}, { corner(0.5) }),
	})
	button:SetAttribute("Anim", "Shine")
	button:SetAttribute("AnimSpeed", 0.8)
	new("ImageLabel", {
		Name = "Icon",
		BackgroundTransparency = 1,
		Position = UDim2.fromScale(0.2, 0.5),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Size = UDim2.fromScale(0.3, 0.78),
		Image = AssetIds.Images.IconRobux or "",
		ScaleType = Enum.ScaleType.Fit,
		ZIndex = 6,
		Parent = button,
	})
	local amount = title(button, "Amount", "0", Color3.new(1, 1, 1), UDim2.fromScale(0.36, 0.5), UDim2.fromScale(0.6, 0.68), Vector2.new(0, 0.5))
	amount.ZIndex = 6
	return button
end

local function owned(parent: Instance, position: UDim2, size: UDim2, anchor: Vector2)
	local label = title(parent, "Owned", "GOT IT!", Color3.fromRGB(150, 255, 150), position, size, anchor, Enum.TextXAlignment.Center)
	label.Visible = false
end

-- Tarjeta de color (fondo de las de pases, giros y diaria): franja de acento a la
-- izquierda y un brillo diagonal (recortado dentro de SheenClip)
local function redCard(parent: Instance, name: string, gold: boolean, palette: Palette?): Frame
	local colors = palette or PALETTES.Crimson
	local card = new("Frame", {
		Name = name,
		BackgroundColor3 = Color3.new(1, 1, 1),
		ZIndex = 2,
		Parent = parent,
	}, {
		corner(0.06),
		stroke(if gold then 0.014 else 0.02, if gold then GOLD else NAVY),
		gradient(colors[1], colors[2], 70),
	})
	local clip = new("Frame", {
		Name = "SheenClip",
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		ClipsDescendants = true,
		ZIndex = 2,
		Parent = card,
	})
	new("Frame", {
		Name = "Sheen",
		BackgroundColor3 = Color3.new(1, 1, 1),
		BackgroundTransparency = 0.88,
		BorderSizePixel = 0,
		Position = UDim2.fromScale(0.62, 0.5),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Size = UDim2.fromScale(0.14, 1.8),
		Rotation = 22,
		ZIndex = 2,
		Parent = clip,
	})
	new("Frame", {
		Name = "Accent",
		BackgroundColor3 = colors[1]:Lerp(Color3.new(1, 1, 1), 0.5),
		BackgroundTransparency = 0.15,
		Position = UDim2.fromScale(0.012, 0.5),
		AnchorPoint = Vector2.new(0, 0.5),
		Size = UDim2.fromScale(0.012, 0.7),
		ZIndex = 3,
		Parent = card,
	}, { corner(1) })
	return card
end

-- Cinta inclinada en una esquina ("PREMIUM", "FEATURED", "NEW"...)
local function cornerTag(parent: Instance, text: string, color: Color3, position: UDim2, size: UDim2, rotation: number)
	local tag = new("Frame", {
		Name = "CornerTag",
		BackgroundColor3 = Color3.new(1, 1, 1),
		Position = position,
		Size = size,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Rotation = rotation,
		ZIndex = 8,
		Parent = parent,
	}, { corner(0.25), stroke(0.08), gradient(color:Lerp(Color3.new(1, 1, 1), 0.3), color) })
	local label = title(tag, "Label", text, Color3.new(1, 1, 1), UDim2.fromScale(0.5, 0.5), UDim2.fromScale(0.9, 0.78), Vector2.new(0.5, 0.5), Enum.TextXAlignment.Center)
	label.ZIndex = 9
	return tag
end

-- Franja diagonal con texto tenue que cruza la página por detrás de las tarjetas
local function ribbon(parent: Instance, text: string, color: Color3, y: number, rotation: number, transparency: number)
	local strip = new("Frame", {
		Name = "Ribbon",
		BackgroundColor3 = color,
		BackgroundTransparency = transparency,
		BorderSizePixel = 0,
		Position = UDim2.fromScale(0.5, y),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Size = UDim2.fromScale(1.7, 0.11),
		Rotation = rotation,
		ZIndex = 1,
		Parent = parent,
	})
	new("TextLabel", {
		Name = "Text",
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
	return strip
end

-- Fondo de página: dos franjas que se cruzan
local function pageBackdrop(page: Instance, words: string, colorA: Color3, colorB: Color3)
	(page :: Frame).ClipsDescendants = true
	ribbon(page, words, colorA, 0.3, -9, 0.55)
	ribbon(page, words, colorB, 0.78, 7, 0.6)
end

-- Página de pases / giros: destacada + lista
type Entry = { Id: string, Attribute: string, Name: string, Text: string, Icon: string, Bullets: string?, Palette: Palette?, Tag: string? }

local function buildFeaturedPage(page: Frame, entries: { Entry }, featuredId: string, words: string)
	for _, child in page:GetChildren() do
		child:Destroy()
	end
	pageBackdrop(page, words, Color3.fromRGB(255, 120, 150), Color3.fromRGB(120, 140, 255))
	local featured: Entry? = nil
	for _, entry in entries do
		if entry.Id == featuredId then
			featured = entry
		end
	end
	assert(featured, "falta la destacada " .. featuredId)
	-- Toda la página es un ScrollingFrame (Grid). Las alturas van en Scale del lienzo:
	-- el lienzo mide `canvas` alturas de página, así que 1 / canvas = una pantalla.
	-- Arriba (primera pantalla): destacada a la izquierda y 3 tarjetas a la derecha.
	-- Al bajar: el resto en dos columnas, a todo el ancho.
	local others: { Entry } = {}
	for _, entry in entries do
		if entry.Id ~= featuredId then
			table.insert(others, entry)
		end
	end
	local TOP_COUNT = 3
	local ROW = 0.36 -- alto de una fila de abajo (en alturas de página, con el hueco)
	local GAP = 0.14 -- hueco entre la primera pantalla y el resto (lleva la franja "MORE")
	local rows = math.ceil(math.max(#others - TOP_COUNT, 0) / 2)
	local canvas = 1 + (if rows > 0 then GAP + rows * ROW else 0)
	local function y(pages: number): number
		return pages / canvas
	end
	local scroll = new("ScrollingFrame", {
		Name = "Grid",
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Size = UDim2.fromScale(1, 1),
		ZIndex = 2,
		CanvasSize = UDim2.fromScale(0, canvas),
		AutomaticCanvasSize = Enum.AutomaticSize.None,
		ScrollingDirection = Enum.ScrollingDirection.Y,
		ScrollBarThickness = 6,
		ScrollBarImageColor3 = NAVY,
		Parent = page,
	})
	-- Franja con texto que cruza la página entre la primera pantalla y el resto
	if rows > 0 then
		local divider = new("Frame", {
			Name = "Divider",
			BackgroundColor3 = Color3.new(1, 1, 1),
			BorderSizePixel = 0,
			Position = UDim2.fromScale(0.5, y(1 + GAP / 2 - 0.01)),
			AnchorPoint = Vector2.new(0.5, 0.5),
			Size = UDim2.fromScale(1.1, y(GAP * 0.55)),
			Rotation = -1.5,
			ZIndex = 2,
			Parent = scroll,
		}, { gradient(Color3.fromRGB(255, 205, 60), Color3.fromRGB(255, 120, 60), 0) })
		new("TextLabel", {
			Name = "Text",
			BackgroundTransparency = 1,
			Size = UDim2.fromScale(1, 0.8),
			Position = UDim2.fromScale(0.5, 0.5),
			AnchorPoint = Vector2.new(0.5, 0.5),
			FontFace = LUCKIEST,
			Text = string.rep("MORE  •  ", 18),
			TextColor3 = NAVY,
			TextTransparency = 0.15,
			TextScaled = true,
			ZIndex = 3,
			Parent = divider,
		})
	end
	-- Destacada (izquierda)
	local big = redCard(scroll, featured.Id, true, featured.Palette)
	big:SetAttribute(featured.Attribute, featured.Id)
	big:SetAttribute("Styled", true)
	big.Position = UDim2.fromScale(0, 0)
	big.Size = UDim2.fromScale(0.39, y(0.99))
	iconBadge(big, featured.Icon, UDim2.fromScale(0.04, 0.05), UDim2.fromScale(0.28, 0.28), Vector2.zero, GOLD, featured.Palette)
	cornerTag(big, "FEATURED", Color3.fromRGB(255, 150, 30), UDim2.fromScale(0.78, 0.055), UDim2.fromScale(0.36, 0.06), 6)
	title(big, "Name", featured.Name, TITLE_COLORS[1], UDim2.fromScale(0.45, 0.07), UDim2.fromScale(0.51, 0.2))
	underline(big, TITLE_COLORS[1], UDim2.fromScale(0.45, 0.26), UDim2.fromScale(0.51, 0.05))
	body(big, "Perks", featured.Bullets or featured.Text, UDim2.fromScale(0.06, 0.37), UDim2.fromScale(0.88, 0.38), Enum.TextXAlignment.Left)
	buyButton(big, UDim2.fromScale(0.5, 0.96), UDim2.fromScale(0.9, 0.16), Vector2.new(0.5, 1))
	owned(big, UDim2.fromScale(0.5, 0.96), UDim2.fromScale(0.9, 0.14), Vector2.new(0.5, 1))
	-- Tarjeta horizontal (las 3 de la derecha y las de abajo)
	for order, entry in others do
		local color = TITLE_COLORS[(order - 1) % #TITLE_COLORS + 1]
		-- Las premium llevan borde dorado
		local card = redCard(scroll, entry.Id, entry.Tag == "PREMIUM", entry.Palette)
		card:SetAttribute(entry.Attribute, entry.Id)
		card:SetAttribute("Styled", true)
		card.LayoutOrder = order
		if order <= TOP_COUNT then
			card.Position = UDim2.fromScale(0.405, y((order - 1) * 0.335))
			card.Size = UDim2.fromScale(0.585, y(0.32))
		else
			local index = order - TOP_COUNT - 1
			card.Position = UDim2.fromScale((index % 2) * 0.5, y(1 + GAP + (index // 2) * ROW))
			card.Size = UDim2.fromScale(0.49, y(ROW - 0.04))
		end
		title(card, "Name", entry.Name, color, UDim2.fromScale(0.04, 0.08), UDim2.fromScale(0.58, 0.26))
		underline(card, color, UDim2.fromScale(0.04, 0.32), UDim2.fromScale(0.58, 0.07))
		body(card, "Perks", entry.Text, UDim2.fromScale(0.04, 0.45), UDim2.fromScale(0.58, 0.47))
		iconBadge(card, entry.Icon, UDim2.fromScale(0.82, 0.06), UDim2.fromScale(0.5, 0.5), Vector2.new(0.5, 0), Color3.fromRGB(255, 235, 245), entry.Palette)
		if entry.Tag == "PREMIUM" then
			card.UIStroke.Thickness = 0.03
		elseif entry.Tag then
			cornerTag(card, entry.Tag, Color3.fromRGB(70, 200, 90), UDim2.fromScale(0.93, 0.12), UDim2.fromScale(0.11, 0.16), 10)
		end
		buyButton(card, UDim2.fromScale(0.97, 0.93), UDim2.fromScale(0.3, 0.32), Vector2.new(1, 1))
		owned(card, UDim2.fromScale(0.97, 0.93), UDim2.fromScale(0.3, 0.3), Vector2.new(1, 1))
	end
end

-- Texto de probabilidades de un giro
local function odds(spin: any, separator: string): string
	local values = ShopConfig.Odds[spin.Odds] or {}
	local parts = {}
	for _, rarityId in Rarity.Order do
		if (values[rarityId] or 0) > 0 then
			local info = Rarity.Get(rarityId)
			table.insert(parts, ('<font color="#%s">%s %d%%</font>'):format(info.Color:ToHex(), info.Name, values[rarityId]))
		end
	end
	return table.concat(parts, separator)
end

--------------------------------------------------------------------------------
-- Rolls
--------------------------------------------------------------------------------
local rollEntries: { Entry } = {}
for _, key in ShopConfig.SpinOrder.Rolls do
	local spin = ShopConfig.Spins[key]
	table.insert(rollEntries, {
		Id = key,
		Attribute = "SpinId",
		Name = string.upper(spin.Name),
		Text = odds(spin, " · "),
		Bullets = "• " .. odds(spin, "\n• "),
		Icon = spin.Icon,
		Palette = PALETTES[if spin.Kind == "Ability" then (if spin.Pool == "Survivor" then "Teal" else "Crimson")
			elseif spin.Kind == "Weapon" then "Blue"
			elseif spin.Kind == "Skin" then "Purple"
			else "Orange"],
		Tag = if spin.Product then "PREMIUM" else nil,
	})
end
buildFeaturedPage(pages.Rolls, rollEntries, "EmotePremium", "ROLL  •  SPIN  •  WIN")

--------------------------------------------------------------------------------
-- Passes
--------------------------------------------------------------------------------
local passEntries: { Entry } = {}
local PASS_PALETTES = { "Crimson", "Purple", "Teal", "Blue", "Orange", "Pink", "Navy", "Crimson" }
for _, key in ShopConfig.GamepassOrder do
	local pass = ShopConfig.Gamepasses[key]
	table.insert(passEntries, {
		Id = key,
		Attribute = "PassId",
		Name = pass.Name,
		Text = table.concat(pass.Perks, "\n"),
		Bullets = "• " .. table.concat(pass.Perks, "\n• "),
		Icon = pass.Icon,
		Palette = PALETTES[PASS_PALETTES[#passEntries % #PASS_PALETTES + 1]],
		Tag = if key == "EmotePack2" or key == "EmotePack3" then "NEW" else nil,
	})
end
buildFeaturedPage(pages.Passes, passEntries, "VIP", "PASSES  •  FOREVER  •  VIP")

--------------------------------------------------------------------------------
-- Currency
--------------------------------------------------------------------------------
local currency = pages.Currency
for _, child in currency:GetChildren() do
	child:Destroy()
end
pageBackdrop(currency, "COINS  •  BOOSTS  •  BONUS", Color3.fromRGB(255, 200, 60), Color3.fromRGB(80, 210, 120))
local grid = new("Frame", {
	Name = "Grid",
	BackgroundTransparency = 1,
	Size = UDim2.fromScale(1, 1),
	ZIndex = 2,
	Parent = currency,
})
local COIN_CARDS = {
	-- clave, fila, columna, colores, bonus (monedas por Robux frente al paquete pequeño)
	{ "Coins4000", 0, 0, Color3.fromRGB(110, 190, 255), Color3.fromRGB(50, 105, 225), "+31% BONUS" },
	{ "Coins10000", 0, 1, Color3.fromRGB(255, 120, 145), Color3.fromRGB(205, 45, 80), "+51% BONUS" },
	{ "Coins500", 1, 0, Color3.fromRGB(205, 245, 80), Color3.fromRGB(85, 200, 50), nil },
	{ "Coins1500", 1, 1, Color3.fromRGB(205, 245, 80), Color3.fromRGB(85, 200, 50), "+14% BONUS" },
}
local CARD_W, CARD_H, GAP_X, GAP_Y = 0.49, 0.31, 0.02, 0.035
for _, info in COIN_CARDS do
	local key = info[1]
	local product = ShopConfig.Products[key]
	local card = new("Frame", {
		Name = key,
		BackgroundColor3 = Color3.new(1, 1, 1),
		Position = UDim2.fromScale(info[3] * (CARD_W + GAP_X), info[2] * (CARD_H + GAP_Y)),
		Size = UDim2.fromScale(CARD_W, CARD_H),
		ZIndex = 2,
		Parent = grid,
	}, { corner(0.1), stroke(0.025, Color3.new(1, 1, 1)), gradient(info[4], info[5]) })
	card:SetAttribute("ProductId", key)
	card:SetAttribute("Styled", true)
	new("ImageLabel", {
		Name = "Icon",
		BackgroundTransparency = 1,
		Position = UDim2.fromScale(0.02, 0.5),
		AnchorPoint = Vector2.new(0, 0.5),
		Size = UDim2.fromScale(0.8, 0.8),
		SizeConstraint = Enum.SizeConstraint.RelativeYY,
		Rotation = -12,
		Image = AssetIds.Images[product.Icon] or "",
		ScaleType = Enum.ScaleType.Fit,
		ZIndex = 3,
		Parent = card,
	})
	local name = title(card, "Name", product.Name:gsub("coins", "Coins"), Color3.new(1, 1, 1), UDim2.fromScale(0.97, 0.08), UDim2.fromScale(0.66, 0.46), Vector2.new(1, 0), Enum.TextXAlignment.Right)
	gradient(Color3.new(1, 1, 1), Color3.fromRGB(255, 200, 235)).Parent = name
	-- Botón de precio abajo a la derecha
	buyButton(card, UDim2.fromScale(0.97, 0.9), UDim2.fromScale(0.34, 0.36), Vector2.new(1, 1))
	if info[6] then
		local badge = new("Frame", {
			Name = "Badge",
			BackgroundColor3 = Color3.fromRGB(255, 140, 40),
			Position = UDim2.fromScale(0.08, 0.95),
			AnchorPoint = Vector2.new(0, 1),
			Size = UDim2.fromScale(0.36, 0.28),
			Rotation = -6,
			ZIndex = 7,
			Parent = card,
		}, { corner(0.12), gradient(Color3.fromRGB(255, 190, 60), Color3.fromRGB(255, 110, 30)) })
		local label = title(badge, "Label", info[6], Color3.fromRGB(190, 20, 40), UDim2.fromScale(0.5, 0.5), UDim2.fromScale(0.92, 0.8), Vector2.new(0.5, 0.5), Enum.TextXAlignment.Center)
		label.ZIndex = 8
		label.UIStroke.Color = Color3.fromRGB(255, 240, 200)
	end
end
-- Multiplicadores de monedas
local boosts = new("Frame", {
	Name = "Boosts",
	BackgroundColor3 = Color3.new(1, 1, 1),
	Position = UDim2.fromScale(0, 2 * (CARD_H + GAP_Y)),
	Size = UDim2.fromScale(1, 1 - 2 * (CARD_H + GAP_Y)),
	ZIndex = 2,
	Parent = grid,
}, { corner(0.12), stroke(0.025, Color3.fromRGB(255, 230, 120)), gradient(Color3.fromRGB(60, 200, 90), Color3.fromRGB(20, 120, 60)) })
title(boosts, "Title", 'Start a <font color="#FFE678">COIN BOOST!</font>', Color3.new(1, 1, 1), UDim2.fromScale(0.5, 0.05), UDim2.fromScale(0.6, 0.3), Vector2.new(0.5, 0), Enum.TextXAlignment.Center)
local BOOSTS = { "Boost2x15", "Boost2x60", "Boost3x30" }
for index, key in BOOSTS do
	local product = ShopConfig.Products[key]
	local option = new("Frame", {
		Name = key,
		BackgroundColor3 = Color3.fromRGB(10, 90, 50),
		BackgroundTransparency = 0.35,
		Position = UDim2.fromScale(0.02 + (index - 1) * 0.327, 0.4),
		Size = UDim2.fromScale(0.307, 0.55),
		ZIndex = 3,
		Parent = boosts,
	}, { corner(0.25) })
	option:SetAttribute("ProductId", key)
	option:SetAttribute("Styled", true)
	body(option, "Name", product.Name:gsub("Coins ", ""), UDim2.fromScale(0.04, 0.12), UDim2.fromScale(0.5, 0.76), Enum.TextXAlignment.Center).TextYAlignment = Enum.TextYAlignment.Center
	buyButton(option, UDim2.fromScale(0.97, 0.5), UDim2.fromScale(0.42, 0.8), Vector2.new(1, 0.5))
end


--------------------------------------------------------------------------------
-- Daily: tarjetas horizontales rojas (plantilla Templates > DailyCard; el script la
-- clona y rellena Icon, Name, Kind, Owned, CoinButton y RobuxButton)
--------------------------------------------------------------------------------
local templates = shopGui.Templates
local oldDaily = templates:FindFirstChild("DailyCard")
if oldDaily then
	oldDaily:Destroy()
end
local daily = redCard(templates, "DailyCard", false)
daily.Visible = false
daily:SetAttribute("Styled", true)
daily.UIStroke.Thickness = 0.03 -- el color lo pone la rareza (RarityConfig.StyleCard)
iconBadge(daily, "IconGift", UDim2.fromScale(0.03, 0.5), UDim2.fromScale(0.56, 0.56), Vector2.new(0, 0.5), Color3.fromRGB(255, 200, 220))
daily.Circle.Icon.Name = "Icon"
local kind = body(daily, "Kind", "", UDim2.fromScale(0.43, 0.07), UDim2.fromScale(0.54, 0.15), Enum.TextXAlignment.Left)
kind.TextYAlignment = Enum.TextYAlignment.Center
title(daily, "Name", "", Color3.new(1, 1, 1), UDim2.fromScale(0.43, 0.22), UDim2.fromScale(0.54, 0.22))
underline(daily, Color3.fromRGB(255, 230, 120), UDim2.fromScale(0.43, 0.45), UDim2.fromScale(0.54, 0.07))
local coinButton = buyButton(daily, UDim2.fromScale(0.43, 0.92), UDim2.fromScale(0.26, 0.3), Vector2.new(0, 1))
coinButton.Name = "CoinButton"
coinButton.UIGradient.Color = ColorSequence.new(Color3.fromRGB(255, 232, 110), Color3.fromRGB(245, 160, 30))
coinButton.Icon.Image = AssetIds.Images.IconCoin or ""
local robuxButton = buyButton(daily, UDim2.fromScale(0.97, 0.92), UDim2.fromScale(0.26, 0.3), Vector2.new(1, 1))
robuxButton.Name = "RobuxButton"
local original = title(robuxButton, "Original", "<s>0</s>", Color3.fromRGB(255, 220, 220), UDim2.fromScale(0.98, -0.12), UDim2.fromScale(0.5, 0.55), Vector2.new(1, 0.5), Enum.TextXAlignment.Right)
original.ZIndex = 7
original.Visible = false
-- Ya lo tienes: la tarjeta se oscurece y sale un sello inclinado
new("Frame", {
	Name = "OwnedShade",
	BackgroundColor3 = Color3.fromRGB(10, 12, 30),
	BackgroundTransparency = 0.45,
	Size = UDim2.fromScale(1, 1),
	Visible = false,
	ZIndex = 6,
	Parent = daily,
}, { corner(0.06) })
owned(daily, UDim2.fromScale(0.62, 0.62), UDim2.fromScale(0.62, 0.36), Vector2.new(0.5, 0.5))
daily.Owned.Rotation = -8
daily.Owned.ZIndex = 7
-- Etiqueta de la esquina: "-15%" o la rareza si es épica / legendaria (la pone ShopClient)
local deal = cornerTag(daily, "-15%", Color3.fromRGB(255, 80, 80), UDim2.fromScale(0.17, 0.13), UDim2.fromScale(0.3, 0.17), -10)
deal.Name = "Deal"
deal.Visible = false

for _, child in pages.Daily:GetChildren() do
	if child.Name == "Ribbon" then
		child:Destroy()
	end
end
pageBackdrop(pages.Daily, "DAILY DEALS  •  NEW EVERY DAY", Color3.fromRGB(255, 150, 60), Color3.fromRGB(255, 110, 170))
local dailyGrid = pages.Daily.Grid
dailyGrid.ZIndex = 2
dailyGrid.AutomaticCanvasSize = Enum.AutomaticSize.None
dailyGrid.CanvasSize = UDim2.new()
dailyGrid.ScrollBarThickness = 0
local dailyLayout = dailyGrid:FindFirstChildOfClass("UIGridLayout") :: UIGridLayout
for _, child in dailyLayout:GetChildren() do
	child:Destroy()
end
dailyLayout.CellSize = UDim2.fromScale(0.325, 0.47)
dailyLayout.CellPadding = UDim2.fromScale(0.012, 0.04)
dailyLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center

--------------------------------------------------------------------------------
-- Resultado del giro (Spin > Result). ShopClient pone Icon, Name, Rarity, Extra y el
-- color de la rareza en el borde y en el círculo
--------------------------------------------------------------------------------
local result = shopGui.Spin.Result
for _, child in result:GetChildren() do
	child:Destroy()
end
for name in result:GetAttributes() do
	result:SetAttribute(name, nil)
end
result.Image = ""
result.BackgroundTransparency = 0
result.BackgroundColor3 = Color3.new(1, 1, 1)
new("UIAspectRatioConstraint", { AspectRatio = 1.15, Parent = result })
corner(0.08).Parent = result
stroke(0.022, Color3.fromRGB(255, 205, 60)).Parent = result
gradient(Color3.fromRGB(235, 70, 90), Color3.fromRGB(150, 15, 50)).Parent = result
-- Rayos de luz detrás del premio
new("Frame", {
	Name = "Glow",
	BackgroundColor3 = Color3.fromRGB(255, 230, 140),
	BackgroundTransparency = 0.55,
	Position = UDim2.fromScale(0.5, 0.39),
	AnchorPoint = Vector2.new(0.5, 0.5),
	Size = UDim2.fromScale(0.62, 0.62),
	SizeConstraint = Enum.SizeConstraint.RelativeYY,
	ZIndex = 31,
	Parent = result,
}, {
	corner(1),
	new("UIGradient", {
		Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.7, 0.6), NumberSequenceKeypoint.new(1, 1) }),
	}),
})
local header = title(result, "Header", "YOU GOT IT!", TITLE_COLORS[1], UDim2.fromScale(0.5, 0.04), UDim2.fromScale(0.85, 0.15), Vector2.new(0.5, 0), Enum.TextXAlignment.Center)
header.ZIndex = 33
iconBadge(result, "IconGift", UDim2.fromScale(0.5, 0.39), UDim2.fromScale(0.42, 0.42), Vector2.new(0.5, 0.5), Color3.fromRGB(255, 205, 60))
result.Circle.ZIndex = 32
result.Circle.Icon.ZIndex = 33
local resultName = title(result, "Name", "", Color3.new(1, 1, 1), UDim2.fromScale(0.5, 0.6), UDim2.fromScale(0.86, 0.12), Vector2.new(0.5, 0), Enum.TextXAlignment.Center)
resultName.ZIndex = 33
local rarityLabel = title(result, "Rarity", "", Color3.new(1, 1, 1), UDim2.fromScale(0.5, 0.715), UDim2.fromScale(0.5, 0.07), Vector2.new(0.5, 0), Enum.TextXAlignment.Center)
rarityLabel.ZIndex = 33
local extra = body(result, "Extra", "", UDim2.fromScale(0.08, 0.79), UDim2.fromScale(0.84, 0.06))
extra.ZIndex = 33
local ok = buyButton(result, UDim2.fromScale(0.5, 0.965), UDim2.fromScale(0.46, 0.1), Vector2.new(0.5, 1))
ok.Name = "Ok"
ok.Icon:Destroy()
ok.Amount.Name = "Label"
ok.Label.Text = "AWESOME!"
ok.Label.Position = UDim2.fromScale(0.5, 0.5)
ok.Label.AnchorPoint = Vector2.new(0.5, 0.5)
ok.Label.Size = UDim2.fromScale(0.86, 0.7)
ok.Label.TextXAlignment = Enum.TextXAlignment.Center
for _, item in result:GetDescendants() do
	if item:IsA("GuiObject") and item.ZIndex < 31 then
		item.ZIndex += 30
	end
end


-- Daily: cabecera por encima de las franjas de fondo; el contador va en una píldora
for _, name in { "Heading", "Timer" } do
	local label = pages.Daily:FindFirstChild(name)
	if label and label:IsA("GuiObject") then
		label.ZIndex = 3
	end
end
local timer = pages.Daily:FindFirstChild("Timer") :: TextLabel?
if timer then
	for _, child in timer:GetChildren() do
		child:Destroy()
	end
	timer.AnchorPoint = Vector2.new(1, 0)
	timer.Position = UDim2.fromScale(1, 0)
	timer.Size = UDim2.fromScale(0.36, 0.075)
	timer.BackgroundTransparency = 0
	timer.BackgroundColor3 = PALETTES.Navy[2] -- sin UIGradient: en un TextLabel también tiñe el texto
	timer.TextColor3 = Color3.new(1, 1, 1)
	timer.TextXAlignment = Enum.TextXAlignment.Center
	timer.TextScaled = true
	corner(0.5).Parent = timer
	stroke(0.06, GOLD).Parent = timer
	textStroke(0.08).Parent = timer
	new("UIPadding", {
		PaddingLeft = UDim.new(0.12, 0),
		PaddingRight = UDim.new(0.04, 0),
		PaddingTop = UDim.new(0.12, 0),
		PaddingBottom = UDim.new(0.12, 0),
		Parent = timer,
	})
	new("ImageLabel", {
		Name = "Clock",
		BackgroundTransparency = 1,
		Position = UDim2.new(-0.1, 0, 0.5, 0),
		AnchorPoint = Vector2.new(0, 0.5),
		Size = UDim2.fromScale(1.3, 1.3),
		SizeConstraint = Enum.SizeConstraint.RelativeYY,
		Image = AssetIds.Images.IconClock or "",
		ScaleType = Enum.ScaleType.Fit,
		ZIndex = 4,
		Parent = timer,
	})
end

--------------------------------------------------------------------------------
-- Capa del giro (Spin): fondo oscuro con rayos, título con cinta, ventana con marco
-- dorado, punteros arriba y abajo, bordes difuminados y cartas nuevas (ReelCard)
--------------------------------------------------------------------------------
local spinLayer = shopGui.Spin
for _, child in spinLayer:GetChildren() do
	if child.Name:sub(1, 4) == "Deco" then
		child:Destroy()
	end
end
spinLayer.BackgroundColor3 = Color3.fromRGB(10, 12, 30)
spinLayer.BackgroundTransparency = 0.3
local window = spinLayer.Window
local center = window.Position

-- Rayos detrás de la ventana
local rays = new("Frame", {
	Name = "DecoRays",
	BackgroundTransparency = 1,
	Position = center,
	AnchorPoint = Vector2.new(0.5, 0.5),
	Size = UDim2.fromScale(0.9, 0.9),
	SizeConstraint = Enum.SizeConstraint.RelativeYY,
	ZIndex = 10,
	Parent = spinLayer,
})
for index = 0, 7 do
	new("Frame", {
		Name = "Ray",
		BackgroundColor3 = Color3.fromRGB(255, 220, 120),
		BackgroundTransparency = 0.88,
		BorderSizePixel = 0,
		Position = UDim2.fromScale(0.5, 0.5),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Size = UDim2.fromScale(0.07, 1),
		Rotation = index * 22.5,
		ZIndex = 10,
		Parent = rays,
	}, {
		new("UIGradient", {
			Rotation = 90,
			Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.5, 0), NumberSequenceKeypoint.new(1, 1) }),
		}),
	})
end

-- Título con cinta
local spinTitle = spinLayer.Title
spinTitle.TextColor3 = TITLE_COLORS[1]
spinTitle.ZIndex = 12
new("Frame", {
	Name = "DecoTitleBand",
	BackgroundColor3 = Color3.new(1, 1, 1),
	Position = UDim2.new(spinTitle.Position.X.Scale, 0, spinTitle.Position.Y.Scale + spinTitle.Size.Y.Scale / 2, 0),
	AnchorPoint = Vector2.new(0.5, 0.5),
	Size = UDim2.fromScale(spinTitle.Size.X.Scale * 0.85, spinTitle.Size.Y.Scale * 1.25),
	Rotation = -2,
	ZIndex = 11,
	Parent = spinLayer,
}, { corner(0.3), stroke(0.06, GOLD), gradient(PALETTES.Crimson[1], PALETTES.Crimson[2]) })

-- Ventana
window.BackgroundColor3 = Color3.new(1, 1, 1)
window.BackgroundTransparency = 0
local windowStroke = window:FindFirstChildOfClass("UIStroke")
if windowStroke then
	windowStroke.Color = GOLD
	windowStroke.StrokeSizingMode = Enum.StrokeSizingMode.ScaledSize
	windowStroke.Thickness = 0.035
end
local windowCorner = window:FindFirstChildOfClass("UICorner")
if windowCorner then
	windowCorner.CornerRadius = UDim.new(0.18, 0)
end
local oldGradient = window:FindFirstChildOfClass("UIGradient")
if oldGradient then
	oldGradient:Destroy()
end
gradient(Color3.fromRGB(70, 60, 150), Color3.fromRGB(25, 20, 70)).Parent = window
for _, child in window:GetChildren() do
	if child.Name:sub(1, 4) == "Deco" then
		child:Destroy()
	end
end
-- Bordes difuminados: las cartas aparecen y desaparecen suavemente
for _, side in { 0, 1 } do
	new("Frame", {
		Name = "DecoFade",
		BackgroundColor3 = Color3.fromRGB(25, 20, 70),
		BorderSizePixel = 0,
		Position = UDim2.fromScale(side, 0),
		AnchorPoint = Vector2.new(side, 0),
		Size = UDim2.fromScale(0.16, 1),
		ZIndex = 19,
		Parent = window,
	}, {
		new("UIGradient", {
			Rotation = if side == 0 then 0 else 180,
			Transparency = NumberSequence.new(0, 1),
		}),
	})
end
local marker = window.Marker
marker.BackgroundColor3 = GOLD
marker.BackgroundTransparency = 0
-- Punteros arriba y abajo
local top = center.Y.Scale - window.Size.Y.Scale / 2
local bottom = center.Y.Scale + window.Size.Y.Scale / 2
for _, info in { { "DecoPointerTop", top }, { "DecoPointerBottom", bottom } } do
	new("Frame", {
		Name = info[1],
		BackgroundColor3 = GOLD,
		Position = UDim2.fromScale(center.X.Scale, info[2]),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Size = UDim2.fromScale(0.045, 0.045),
		SizeConstraint = Enum.SizeConstraint.RelativeYY,
		Rotation = 45,
		ZIndex = 21,
		Parent = spinLayer,
	}, { corner(0.2), stroke(0.12) })
end

-- Carta de la tira
local reelCard = templates.ReelCard
reelCard.BackgroundColor3 = Color3.new(1, 1, 1)
local reelGradient = reelCard:FindFirstChildOfClass("UIGradient")
if reelGradient then
	reelGradient.Color = ColorSequence.new(Color3.fromRGB(235, 70, 90), Color3.fromRGB(140, 15, 50))
	reelGradient.Rotation = 70
end
local reelStroke = reelCard:FindFirstChildOfClass("UIStroke")
if reelStroke then
	reelStroke.Thickness = 0.045
end
local rarityBar = reelCard:FindFirstChild("RarityBar")
if rarityBar and rarityBar:IsA("GuiObject") then
	rarityBar.Position = UDim2.fromScale(0.5, 0.97)
	rarityBar.AnchorPoint = Vector2.new(0.5, 1)
	rarityBar.Size = UDim2.fromScale(0.8, 0.05)
	rarityBar.BackgroundTransparency = 0
end
local reelIcon = reelCard:FindFirstChild("Icon")
if reelIcon and reelIcon:IsA("GuiObject") then
	reelIcon.Position = UDim2.fromScale(0.5, 0.45)
	reelIcon.AnchorPoint = Vector2.new(0.5, 0.5)
	reelIcon.Size = UDim2.fromScale(0.74, 0.5)
end
local reelName = reelCard:FindFirstChild("Name")
if reelName and reelName:IsA("TextLabel") then
	reelName.TextColor3 = Color3.new(1, 1, 1)
	reelName.Position = UDim2.fromScale(0.5, 0.8)
	reelName.AnchorPoint = Vector2.new(0.5, 0.5)
	reelName.Size = UDim2.fromScale(0.9, 0.16)
	if not reelName:FindFirstChildOfClass("UIStroke") then
		textStroke(0.1).Parent = reelName
	end
end
local reelTag = reelCard:FindFirstChild("Tag")
if reelTag and reelTag:IsA("TextLabel") then
	reelTag.Position = UDim2.fromScale(0.5, 0.04)
	reelTag.AnchorPoint = Vector2.new(0.5, 0)
	reelTag.Size = UDim2.fromScale(0.86, 0.15)
	reelTag.TextXAlignment = Enum.TextXAlignment.Center
end
for _, name in { "Equipped", "Selection" } do
	local item = reelCard:FindFirstChild(name)
	if item and item:IsA("GuiObject") then
		item.Visible = false
	end
end

shopGui:SetAttribute("LayoutVersion", 5)
return "ok"
