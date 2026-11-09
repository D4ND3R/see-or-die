--[[
	build_ui_v3.luau
	Se ejecuta a través de tools/ui/run.luau (recibe { Kit = kit }), modo Edit.

	Crea como instancias editables (si no existen):
	  StarterGui > TransitionGui   cortina de transición (TransitionController)
	  StarterGui > HotbarGui       barra de objetos propia (HotbarClient)

	Y reorganiza la interfaz que ya existe al estilo de las referencias (Super Bomb
	Survival / Untitled Tag Game) SIN rehacerla: cambia posiciones, tamaños y colores y
	conserva nombres, textos y lo demás que se haya tocado en Studio. Cada GUI recibe el
	atributo LayoutVersion = 3 y no se vuelve a tocar (para repetirlo, bórralo):
	  MenuGui         barra de la izquierda: mosaicos grandes MENU y SHOP (teclas M y B) y
	                  una cuadrícula de botones pequeños (Row) debajo
	  HudGui          monedas y victorias arriba en el centro (píldoras con + para comprar)
	  RoundGui        estado y tiempo debajo de las monedas
	  Paneles         Volver (naranja ◀) y Cerrar (rojo ✕) como en las referencias
	  ModeVoteGui     cartas de modo flotando sobre el fondo desenfocado
	  MainMenuGui     logo y personajes a la izquierda, botones grandes a la derecha
	Además pone los atributos de animación (Anim, Entrance: ver UiAnimator).
]]

local args = ...
local kit = args.Kit
local make, label = kit.make, kit.label
local corner, border = kit.corner, kit.border
local DARK = kit.DARK
local log = kit.log

local StarterGui = game:GetService("StarterGui")

local VERSION = 3

local function needsPatch(screen: Instance?): boolean
	return screen ~= nil and (screen:GetAttribute("LayoutVersion") or 1) < VERSION
end

local function done(screen: Instance, what: string)
	screen:SetAttribute("LayoutVersion", VERSION)
	table.insert(log, "PATCH   StarterGui." .. screen.Name .. " (" .. what .. ")")
end

local function setAnim(gui: Instance?, spec: string, extra: { [string]: any }?)
	if gui then
		gui:SetAttribute("Anim", spec)
		for key, value in extra or {} do
			gui:SetAttribute(key, value)
		end
	end
end

local function removeChildren(parent: Instance, className: string)
	for _, child in parent:GetChildren() do
		if child:IsA(className) then
			child:Destroy()
		end
	end
end

-- Etiqueta de tecla (cuadradito oscuro con borde blanco) arriba a la izquierda
local function keyBadge(parent: Instance, text: string, size: number)
	local existing = parent:FindFirstChild("Key")
	if existing then
		existing:Destroy()
	end
	local key = kit.keyBadge(text, size)
	key.ZIndex = 8
	kit.finishKey(key)
	key.Parent = parent
end

--------------------------------------------------------------------------------
-- TransitionGui
--------------------------------------------------------------------------------
local transition = kit.screenGui("TransitionGui", { DisplayOrder = 1000, IgnoreGuiInset = true, Enabled = false })
if transition then
	local wipe = make("Frame", {
		Name = "Wipe",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(-1.1, 0.5),
		Size = UDim2.fromScale(1.6, 3),
		Rotation = 14,
		BackgroundColor3 = Color3.new(1, 1, 1),
		BorderSizePixel = 0,
		ZIndex = 1,
		Parent = transition,
	}, {
		make("UIGradient", {
			Color = ColorSequence.new({
				ColorSequenceKeypoint.new(0, Color3.fromRGB(70, 40, 190)),
				ColorSequenceKeypoint.new(0.5, Color3.fromRGB(130, 60, 230)),
				ColorSequenceKeypoint.new(1, Color3.fromRGB(235, 70, 170)),
			}),
		}),
		make("ImageLabel", {
			Name = "Stripes",
			Size = UDim2.fromScale(1, 1),
			BackgroundTransparency = 1,
			Image = kit.img("PanelStripes"),
			ImageTransparency = 0.82,
			ScaleType = Enum.ScaleType.Tile,
			TileSize = UDim2.fromOffset(120, 120),
			ZIndex = 1,
		}),
		make("Frame", {
			Name = "EdgeA",
			Size = UDim2.new(0, 22, 1, 0),
			BackgroundColor3 = Color3.fromRGB(255, 214, 64),
			BorderSizePixel = 0,
			ZIndex = 2,
		}),
		make("Frame", {
			Name = "EdgeB",
			AnchorPoint = Vector2.new(1, 0),
			Position = UDim2.fromScale(1, 0),
			Size = UDim2.new(0, 22, 1, 0),
			BackgroundColor3 = Color3.new(1, 1, 1),
			BorderSizePixel = 0,
			ZIndex = 2,
		}),
	})
	local content = make("CanvasGroup", {
		Name = "Content",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		GroupTransparency = 1,
		ZIndex = 5,
		Parent = transition,
	})
	kit.icon("Icon", "IconVision", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.32),
		Size = UDim2.fromOffset(130, 130),
		ZIndex = 6,
		Parent = content,
	}, nil)
	make("UIScale", { Parent = content:FindFirstChild("Icon") })
	setAnim(content:FindFirstChild("Icon"), "Wiggle")
	label("Logo", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.new(0.7, 0, 0, 96),
		Font = Enum.Font.LuckiestGuy,
		Text = "SEE OR DIE",
		TextColor3 = kit.GOLD,
		StrokeThickness = 5,
		ZIndex = 6,
		Parent = content,
	})
	label("Text", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.62),
		Size = UDim2.new(0.7, 0, 0, 58),
		Font = Enum.Font.LuckiestGuy,
		Text = "GET READY!",
		StrokeThickness = 4,
		ZIndex = 6,
		Parent = content,
	})
	label("Sub", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.7),
		Size = UDim2.new(0.6, 0, 0, 30),
		Text = "",
		TextColor3 = Color3.fromRGB(235, 225, 255),
		StrokeThickness = 2.5,
		ZIndex = 6,
		Parent = content,
	})
	transition.Parent = StarterGui
end

--------------------------------------------------------------------------------
-- HotbarGui
--------------------------------------------------------------------------------
local hotbar = kit.screenGui("HotbarGui", { DisplayOrder = 6 })
if hotbar then
	local bar = make("Frame", {
		Name = "Bar",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -4),
		Size = UDim2.fromOffset(640, 90),
		BackgroundTransparency = 1,
		Visible = false,
		Parent = hotbar,
	}, { kit.list(Enum.FillDirection.Horizontal, 10, Enum.HorizontalAlignment.Center, Enum.VerticalAlignment.Bottom) })
	bar:SetAttribute("Entrance", "Bottom")
	local itemName = make("Frame", {
		Name = "ItemName",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -96),
		Size = UDim2.fromOffset(380, 54),
		BackgroundTransparency = 1,
		Visible = false,
		Parent = hotbar,
	})
	label("Title", {
		Size = UDim2.fromScale(1, 0.62),
		Font = Enum.Font.LuckiestGuy,
		Text = "SWORD",
		StrokeThickness = 3,
		Parent = itemName,
	})
	label("Sub", {
		Position = UDim2.fromScale(0, 0.62),
		Size = UDim2.fromScale(1, 0.38),
		Text = "Fire skin",
		TextColor3 = Color3.fromRGB(235, 240, 255),
		StrokeThickness = 2,
		Parent = itemName,
	})
	local templates = make("Folder", { Name = "Templates", Parent = hotbar })
	local slot = make("Frame", {
		Name = "Slot",
		Size = UDim2.fromOffset(72, 86),
		BackgroundTransparency = 1,
		Visible = false,
		Parent = templates,
	})
	-- Brillo detrás del objeto en la mano (hermano del botón para quedar por detrás)
	make("ImageLabel", {
		Name = "Glow",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, 0, 1, -44),
		Size = UDim2.fromOffset(130, 130),
		BackgroundTransparency = 1,
		Image = "rbxassetid://" .. tostring(kit.vfxTexture("glow")),
		ImageTransparency = 0.25,
		Visible = false,
		ZIndex = 1,
		Parent = slot,
	})
	setAnim(slot:FindFirstChild("Glow"), "Spin, Breathe", { AnimSpeed = 1.5 })
	local button = make("ImageButton", {
		Name = "Button",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.fromScale(0.5, 1),
		Size = UDim2.fromOffset(68, 68),
		BackgroundColor3 = Color3.new(1, 1, 1),
		Image = "",
		AutoButtonColor = false,
		ZIndex = 2,
		Parent = slot,
	}, {
		kit.gradient(Color3.fromRGB(205, 215, 240), Color3.fromRGB(120, 132, 175)),
		corner(0.24),
		make("UIStroke", { Name = "Border", Color = DARK, Thickness = 3, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }),
		make("UIScale", {}),
	})
	make("Frame", {
		Name = "Shine",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 3),
		Size = UDim2.new(1, -10, 0.4, 0),
		BackgroundColor3 = Color3.new(1, 1, 1),
		BackgroundTransparency = 0.75,
		BorderSizePixel = 0,
		ZIndex = 3,
		Parent = button,
	}, { corner(0.5) })
	make("ViewportFrame", {
		Name = "Viewport",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(0.94, 0.94),
		BackgroundTransparency = 1,
		Ambient = Color3.fromRGB(190, 190, 205),
		LightColor = Color3.new(1, 1, 1),
		LightDirection = Vector3.new(-1, -1.5, -1),
		ZIndex = 4,
		Parent = button,
	})
	kit.icon("Icon", nil, {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(0.74, 0.74),
		ZIndex = 4,
		Visible = false,
		Parent = button,
	})
	make("Frame", {
		Name = "Cooldown",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.fromScale(0.5, 1),
		Size = UDim2.fromScale(1, 0),
		BackgroundColor3 = Color3.fromRGB(10, 12, 30),
		BackgroundTransparency = 0.4,
		BorderSizePixel = 0,
		Visible = false,
		ZIndex = 5,
		Parent = button,
	}, { corner(0.24) })
	keyBadge(button, "1", 24)
	hotbar.Parent = StarterGui
end

--------------------------------------------------------------------------------
-- MenuGui: barra de la izquierda como en las referencias
--------------------------------------------------------------------------------
local BIG = 124
local SMALL = 60

-- Mosaico grande con icono, nombre dentro y tecla
local function bigTile(button: Instance?, colorKey: string, title: string, icons: { string }, key: string)
	if not button or not button:IsA("GuiButton") then
		return
	end
	local gui = button :: any
	gui.Size = UDim2.fromOffset(BIG, BIG)
	kit.candy(gui, colorKey, 0.16)
	local stroke = gui:FindFirstChildOfClass("UIStroke")
	if stroke then
		stroke.Thickness = 4
	end
	for _, name in { "Icon", "Icon2" } do
		local old = gui:FindFirstChild(name)
		if old then
			old:Destroy()
		end
	end
	if icons[2] then
		kit.icon("Icon2", icons[2], {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.34, 0.34),
			Size = UDim2.fromScale(0.46, 0.46),
			ImageTransparency = 0.05,
			ZIndex = gui.ZIndex + 1,
			Parent = gui,
		})
	end
	local icon = kit.icon("Icon", icons[1], {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(if icons[2] then 0.56 else 0.5, 0.44),
		Size = UDim2.fromScale(0.62, 0.62),
		ZIndex = gui.ZIndex + 2,
		Parent = gui,
	})
	setAnim(icon, "Wiggle")
	local text = gui:FindFirstChild("Label")
	if text and text:IsA("TextLabel") then
		text.AnchorPoint = Vector2.new(0.5, 1)
		text.Position = UDim2.new(0.5, 0, 1, -4)
		text.Size = UDim2.new(1, -6, 0, 34)
		text.Font = Enum.Font.LuckiestGuy
		text.Text = title
		text.ZIndex = gui.ZIndex + 3
		local textStroke = text:FindFirstChildOfClass("UIStroke")
		if textStroke then
			textStroke.Thickness = 3
		end
	end
	keyBadge(gui, key, 28)
	setAnim(gui, "Shine")
end

-- Botón pequeño de la cuadrícula: el nombre va dentro, abajo
local function smallTile(button: Instance?, colorKey: string?)
	if not button or not button:IsA("GuiButton") then
		return
	end
	local gui = button :: any
	if colorKey then
		kit.candy(gui, colorKey, 0.24)
	end
	for _, descendant in gui:GetDescendants() do
		if descendant:IsA("TextLabel") and descendant.Name == "Label" then
			descendant.AnchorPoint = Vector2.new(0.5, 1)
			descendant.Position = UDim2.new(0.5, 0, 1, -1)
			descendant.Size = UDim2.new(1.1, 0, 0, 15)
			descendant.ZIndex = 6
		end
	end
	local icon = gui:FindFirstChild("Icon")
	if icon and icon:IsA("GuiObject") then
		icon.Position = UDim2.fromScale(0.5, 0.4)
		icon.Size = UDim2.fromScale(0.6, 0.6)
		setAnim(icon, "Wiggle")
	end
end

local menuGui = StarterGui:FindFirstChild("MenuGui")
if needsPatch(menuGui) then
	local menu = menuGui:FindFirstChild("Menu")
	if menu and menu:IsA("GuiObject") then
		menu.AnchorPoint = Vector2.new(0, 0.5)
		menu.Position = UDim2.new(0, 10, 0.5, 16)
		menu.Size = UDim2.fromOffset(BIG + 12, 440)
		menu:SetAttribute("Entrance", "Left")
		local layout = menu:FindFirstChildOfClass("UIListLayout")
		if layout then
			layout.Padding = UDim.new(0, 10)
			layout.HorizontalAlignment = Enum.HorizontalAlignment.Left
			layout.VerticalAlignment = Enum.VerticalAlignment.Center
		end
		bigTile(menu:FindFirstChild("MenuButton"), "Orange", "MENU", { "IconStar", "IconSettings" }, "M")
		local menuButton = menu:FindFirstChild("MenuButton")
		if menuButton then
			local gradient = menuButton:FindFirstChildOfClass("UIGradient")
			if gradient then
				-- Amarillo → rosa, como el mosaico MENU de las referencias
				gradient.Color = ColorSequence.new(Color3.fromRGB(255, 214, 80), Color3.fromRGB(255, 96, 150))
			end
			;(menuButton :: any).LayoutOrder = 1
		end
		bigTile(menu:FindFirstChild("ShopButton"), "Green", "SHOP", { "IconCart" }, "B")
		local shopButton = menu:FindFirstChild("ShopButton")
		if shopButton then
			local gradient = shopButton:FindFirstChildOfClass("UIGradient")
			if gradient then
				gradient.Color = ColorSequence.new(Color3.fromRGB(120, 255, 190), Color3.fromRGB(30, 176, 110))
			end
			;(shopButton :: any).LayoutOrder = 2
		end
		local row = menu:FindFirstChild("Row") or make("Frame", {
			Name = "Row",
			LayoutOrder = 3,
			Size = UDim2.fromOffset(BIG + 4, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			BackgroundTransparency = 1,
			Parent = menu,
		}, {
			make("UIGridLayout", {
				CellSize = UDim2.fromOffset(SMALL, SMALL),
				CellPadding = UDim2.fromOffset(4, 8),
				FillDirectionMaxCells = 2,
				HorizontalAlignment = Enum.HorizontalAlignment.Left,
				SortOrder = Enum.SortOrder.LayoutOrder,
			}),
		})
		for order, info in {
			{ "ParticipateButton", nil },
			{ "SettingsButton", "Slate" },
			{ "SpectateButton", "Sky" },
			{ "LobbyButton", "Red" },
		} do
			local button = menu:FindFirstChild(info[1])
			if button and button:IsA("GuiObject") then
				button.LayoutOrder = order
				button.Parent = row
				smallTile(button, info[2])
			end
		end
	end
	done(menuGui, "barra de la izquierda")
end

--------------------------------------------------------------------------------
-- HudGui: monedas y victorias arriba en el centro
--------------------------------------------------------------------------------
local function pill(frame: Instance?, width: number)
	if not frame or not frame:IsA("GuiObject") then
		return
	end
	local gui = frame :: any
	if gui:IsA("ImageLabel") then
		gui.Image = ""
	end
	gui.Size = UDim2.fromOffset(width, 40)
	gui.BackgroundColor3 = DARK
	gui.BackgroundTransparency = 0.18
	removeChildren(gui, "UICorner")
	corner(1).Parent = gui
	local stroke = border(Color3.new(1, 1, 1), 2, 0.55)
	stroke.Parent = gui
	local amount = gui:FindFirstChild("Amount")
	if amount and amount:IsA("TextLabel") then
		amount.AnchorPoint = Vector2.new(0, 0.5)
		amount.Position = UDim2.new(0, 40, 0.5, 0)
		amount.Size = UDim2.new(1, -48, 0.7, 0)
		amount.TextXAlignment = Enum.TextXAlignment.Left
		amount.ZIndex = 3
	end
end

local hud = StarterGui:FindFirstChild("HudGui")
if needsPatch(hud) then
	local currency = hud:FindFirstChild("Currency")
	if currency and currency:IsA("GuiObject") then
		currency.AnchorPoint = Vector2.new(0.5, 0)
		currency.Position = UDim2.new(0.5, 0, 0, 6)
		currency.Size = UDim2.fromOffset(440, 46)
		currency:SetAttribute("Entrance", "Top")
		local layout = currency:FindFirstChildOfClass("UIListLayout")
		if layout then
			layout.FillDirection = Enum.FillDirection.Horizontal
			layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
			layout.VerticalAlignment = Enum.VerticalAlignment.Center
			layout.Padding = UDim.new(0, 22)
		end
		local coins = currency:FindFirstChild("Coins")
		pill(coins, 210)
		if coins then
			local amount = coins:FindFirstChild("Amount")
			if amount and amount:IsA("TextLabel") then
				amount.Size = UDim2.new(1, -80, 0.7, 0)
				amount.TextColor3 = kit.GOLD
			end
			if not coins:FindFirstChild("Icon") then
				kit.icon("Icon", "IconCoin", {
					AnchorPoint = Vector2.new(0, 0.5),
					Position = UDim2.new(0, -16, 0.5, 0),
					Size = UDim2.fromOffset(50, 50),
					ZIndex = 4,
					Parent = coins,
				})
			end
			setAnim(coins:FindFirstChild("Icon"), "Wiggle")
			local boost = coins:FindFirstChild("Boost")
			if boost and boost:IsA("GuiObject") then
				boost.AnchorPoint = Vector2.new(0.5, 0)
				boost.Position = UDim2.new(0.5, 0, 1, 3)
				boost.Size = UDim2.new(1, 0, 0, 16)
			end
			if not coins:FindFirstChild("Plus") then
				local plus = make("ImageButton", {
					Name = "Plus",
					AnchorPoint = Vector2.new(1, 0.5),
					Position = UDim2.new(1, -5, 0.5, 0),
					Size = UDim2.fromOffset(30, 30),
					ZIndex = 4,
					Parent = coins,
				})
				kit.candy(plus, "Green", 0.3)
				kit.icon("Glyph", "GlyphPlus", {
					AnchorPoint = Vector2.new(0.5, 0.5),
					Position = UDim2.fromScale(0.5, 0.5),
					Size = UDim2.fromScale(0.7, 0.7),
					ZIndex = 6,
					Parent = plus,
				})
			end
		end
		local wins = currency:FindFirstChild("Wins")
		pill(wins, 130)
		if wins then
			local icon = wins:FindFirstChild("Icon")
			if icon and icon:IsA("GuiObject") then
				icon.AnchorPoint = Vector2.new(0, 0.5)
				icon.Position = UDim2.new(0, -14, 0.5, 0)
				icon.Size = UDim2.fromOffset(46, 46)
				icon.ZIndex = 4
				setAnim(icon, "Wiggle")
			end
		end
	end
	local toasts = hud:FindFirstChild("Toasts")
	if toasts and toasts:IsA("GuiObject") then
		-- Debajo del estado y el tiempo de la ronda
		toasts.Position = UDim2.new(0.5, 0, 0, 228)
	end
	-- Vida y energía suben para dejar sitio al hotbar debajo
	for name, offset in { HealthBar = -194, StaminaBar = -152 } do
		local bar = hud:FindFirstChild(name)
		if bar and bar:IsA("GuiObject") then
			bar.Position = UDim2.new(bar.Position.X.Scale, bar.Position.X.Offset, bar.Position.Y.Scale, offset)
		end
	end
	for name, side in { HealthBar = "Bottom", StaminaBar = "Bottom", AbilityBar = "Right" } do
		local item = hud:FindFirstChild(name)
		if item then
			item:SetAttribute("Entrance", side)
		end
	end
	done(hud, "monedas arriba en el centro")
end

--------------------------------------------------------------------------------
-- RoundGui: estado y tiempo debajo de las monedas
--------------------------------------------------------------------------------
local round = StarterGui:FindFirstChild("RoundGui")
if needsPatch(round) then
	local top = round:FindFirstChild("Top")
	if top and top:IsA("GuiObject") then
		top.AnchorPoint = Vector2.new(0.5, 0)
		top.Position = UDim2.new(0.5, 0, 0, 52)
		top.Size = UDim2.fromOffset(330, 170)
		top:SetAttribute("Entrance", "Top")
		local status = top:FindFirstChild("Status")
		if status and status:IsA("GuiObject") then
			status.AnchorPoint = Vector2.new(0.5, 0)
			status.Position = UDim2.fromScale(0.5, 0)
			status.Size = UDim2.fromOffset(320, 88)
		end
		-- El temporizador se queda donde estaba en pantalla (sus piezas se movieron a mano
		-- arriba a la izquierda): Top baja 50 px, así que Timer sube lo mismo
		local timer = top:FindFirstChild("Timer")
		if timer and timer:IsA("GuiObject") then
			timer.Position = UDim2.new(timer.Position.X.Scale, timer.Position.X.Offset, timer.Position.Y.Scale, timer.Position.Y.Offset - 50)
		end
		local mode = top:FindFirstChild("Mode")
		if mode and mode:IsA("GuiObject") then
			mode.Position = UDim2.new(0.5, 0, 0, 138)
		end
	end
	done(round, "estado y tiempo arriba en el centro")
end

--------------------------------------------------------------------------------
-- Cabeceras de los paneles: Volver naranja y Cerrar rojo
--------------------------------------------------------------------------------
local function headerize(button: Instance, colorKey: string, glyphKey: string, anchorRight: boolean)
	if not button:IsA("ImageButton") then
		return
	end
	removeChildren(button, "UIAspectRatioConstraint")
	make("UIAspectRatioConstraint", { AspectRatio = 1.7, DominantAxis = Enum.DominantAxis.Height, Parent = button })
	button.Size = UDim2.fromScale(0.2, 0.088)
	button.AnchorPoint = Vector2.new(if anchorRight then 1 else 0, 0.5)
	kit.candy(button, colorKey, 0.25)
	local glyph = button:FindFirstChild("Glyph")
	if glyph then
		glyph:Destroy()
	end
	kit.icon("Glyph", glyphKey, {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(0.62, 0.72),
		ZIndex = button.ZIndex + 2,
		Parent = button,
	})
end

for _, screen in StarterGui:GetChildren() do
	if not screen:IsA("ScreenGui") or (screen:GetAttribute("HeaderVersion") or 1) >= VERSION then
		continue
	end
	local changed = false
	for _, descendant in screen:GetDescendants() do
		local parent = descendant.Parent
		if parent and parent:FindFirstChild("Header") and descendant:IsA("ImageButton") then
			if descendant.Name == "Back" then
				headerize(descendant, "Orange", "GlyphBack", false)
				changed = true
			elseif descendant.Name == "Close" then
				headerize(descendant, "Red", "GlyphClose", true)
				changed = true
			end
		end
	end
	if changed then
		screen:SetAttribute("HeaderVersion", VERSION)
		table.insert(log, "PATCH   StarterGui." .. screen.Name .. " (botones Volver/Cerrar)")
	end
end

--------------------------------------------------------------------------------
-- ModeVoteGui: cartas de modo sobre el fondo desenfocado
--------------------------------------------------------------------------------
local vote = StarterGui:FindFirstChild("ModeVoteGui")
if needsPatch(vote) then
	local panel = vote:FindFirstChild("Panel")
	if panel and panel:IsA("GuiObject") then
		panel.BackgroundTransparency = 1
		for _, name in { "Stripes", "Header", "OptionsBack", "Dice" } do
			local item = panel:FindFirstChild(name)
			if item and item:IsA("GuiObject") then
				item.Visible = false
			end
		end
		for _, child in panel:GetChildren() do
			if child:IsA("UIStroke") then
				child.Enabled = false
			end
		end
		local title = panel:FindFirstChild("Title")
		if title and title:IsA("TextLabel") then
			title.Position = UDim2.fromScale(0.5, 0.05)
			title.Size = UDim2.fromScale(0.7, 0.09)
			title.Text = "VOTE FOR A MODE"
			setAnim(title, "Breathe", { AnimAmount = 0.6 })
		end
		local options = panel:FindFirstChild("Options")
		if options and options:IsA("GuiObject") then
			options.Position = UDim2.fromScale(0.03, 0.13)
			options.Size = UDim2.fromScale(0.94, 0.76)
			local layout = options:FindFirstChildOfClass("UIListLayout")
			if layout then
				layout.Padding = UDim.new(0, 26)
			end
		end
		local hint = panel:FindFirstChild("Hint")
		if hint and hint:IsA("GuiObject") then
			hint.Position = UDim2.fromScale(0.025, 0.91)
		end
	end
	if not vote:FindFirstChild("Shade") then
		make("Frame", {
			Name = "Shade",
			Size = UDim2.new(1, 0, 1, 80),
			Position = UDim2.fromOffset(0, -60),
			BackgroundColor3 = Color3.fromRGB(16, 12, 40),
			BackgroundTransparency = 0.45,
			Visible = false,
			ZIndex = 0,
			Parent = vote,
		})
	end
	local templates = vote:FindFirstChild("Templates")
	local card = templates and templates:FindFirstChild("ModeCard")
	if card and card:IsA("GuiObject") then
		card.Size = UDim2.fromScale(0.29, 1)
		card.BackgroundColor3 = Color3.new(1, 1, 1)
		removeChildren(card, "UIGradient")
		kit.gradient(Color3.fromRGB(255, 120, 230), Color3.fromRGB(130, 70, 235)).Parent = card
		local stroke = card:FindFirstChildOfClass("UIStroke")
		if stroke then
			stroke.Thickness = 4
		end
		if not card:FindFirstChild("Inset") then
			make("Frame", {
				Name = "Inset",
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(0.5, 0.5),
				Size = UDim2.fromScale(0.86, 0.9),
				BackgroundTransparency = 1,
				ZIndex = 1,
				Parent = card,
			}, { corner(0.05), border(Color3.new(1, 1, 1), 3, 0.35) })
		end
		local icon = card:FindFirstChild("Icon")
		if icon and icon:IsA("GuiObject") then
			icon.Position = UDim2.fromScale(0.5, 0.1)
			icon.Size = UDim2.fromScale(0.66, 0.36)
			icon.ZIndex = 2
		end
		local name = card:FindFirstChild("Name")
		if name and name:IsA("TextLabel") then
			name.Position = UDim2.fromScale(0.5, 0.48)
			name.Size = UDim2.fromScale(0.86, 0.12)
			name.ZIndex = 3
		end
		local description = card:FindFirstChild("Description")
		if description and description:IsA("TextLabel") then
			description.Position = UDim2.fromScale(0.5, 0.61)
			description.Size = UDim2.fromScale(0.8, 0.22)
			description.TextColor3 = Color3.new(1, 1, 1)
			description.ZIndex = 3
			if not description:FindFirstChildOfClass("UIStroke") then
				kit.stroke(DARK, 1.5).Parent = description
			end
		end
		local votes = card:FindFirstChild("Votes")
		if votes and votes:IsA("TextLabel") then
			votes.TextColor3 = Color3.new(1, 1, 1)
			-- Entre los dos contadores de las esquinas, sin tocarlos
			votes.Position = UDim2.fromScale(0.5, 0.86)
			votes.Size = UDim2.fromScale(0.5, 0.07)
			votes.ZIndex = 3
			if not votes:FindFirstChildOfClass("UIStroke") then
				kit.stroke(DARK, 2).Parent = votes
			end
		end
		-- Contador en dos esquinas, como las cartas de las referencias
		for _, info in { { "CountTop", Vector2.new(0, 0), UDim2.fromScale(0.09, 0.05), 0 }, { "CountBottom", Vector2.new(1, 1), UDim2.fromScale(0.91, 0.95), 180 } } do
			if not card:FindFirstChild(info[1]) then
				make("Frame", {
					Name = info[1],
					AnchorPoint = info[2],
					Position = info[3],
					Size = UDim2.fromScale(0.2, 0.11),
					BackgroundColor3 = Color3.new(1, 1, 1),
					Rotation = info[4],
					ZIndex = 4,
					Parent = card,
				}, {
					make("UIAspectRatioConstraint", { AspectRatio = 0.8 }),
					corner(1),
					border(DARK, 3),
					label("Text", {
						Size = UDim2.fromScale(1, 1),
						Font = Enum.Font.LuckiestGuy,
						Text = "0",
						TextColor3 = DARK,
						StrokeThickness = false,
						ZIndex = 5,
					}),
				})
			end
		end
	end
	done(vote, "cartas de modo")
end

--------------------------------------------------------------------------------
-- ShopGui: teclas Q y E en los extremos de las pestañas
--------------------------------------------------------------------------------
local shopGui = StarterGui:FindFirstChild("ShopGui")
if needsPatch(shopGui) then
	local tabs = shopGui:FindFirstChild("Tabs", true)
	if tabs then
		local first = tabs:FindFirstChild("Daily")
		local last = tabs:FindFirstChild("Currency")
		if first then
			keyBadge(first, "Q", 26)
		end
		if last then
			keyBadge(last, "E", 26)
			local key = last:FindFirstChild("Key")
			if key and key:IsA("GuiObject") then
				key.AnchorPoint = Vector2.new(1, 0)
				key.Position = UDim2.new(1, 6, 0, -6)
			end
		end
	end
	done(shopGui, "teclas Q/E en las pestañas")
end

--------------------------------------------------------------------------------
-- MainMenuGui: logo y personajes a la izquierda, botones a la derecha
--------------------------------------------------------------------------------
local mainMenu = StarterGui:FindFirstChild("MainMenuGui")
if needsPatch(mainMenu) then
	local left = mainMenu:FindFirstChild("Left")
	if left and left:IsA("GuiObject") then
		left.AnchorPoint = Vector2.new(0.5, 0.5)
		left.Position = UDim2.fromScale(0.5, 0.5)
		left.Size = UDim2.fromScale(0.9, 0.88)
		removeChildren(left, "UISizeConstraint")
		local title = left:FindFirstChild("Title")
		if title and title:IsA("GuiObject") then
			title.AnchorPoint = Vector2.new(0, 0)
			title.Position = UDim2.fromScale(0, 0.03)
			title.Size = UDim2.fromScale(0.5, 0.2)
			title.Rotation = -4
			setAnim(title, "Breathe", { AnimAmount = 0.5 })
		end
		local subtitle = left:FindFirstChild("Subtitle")
		if subtitle and subtitle:IsA("GuiObject") then
			subtitle.Position = UDim2.fromScale(0.02, 0.24)
			subtitle.Size = UDim2.fromScale(0.46, 0.05)
			subtitle.Rotation = -4
		end
		-- Jugadores y versión abajo a la derecha (a la izquierda están los personajes)
		for _, name in { "Players", "Version" } do
			local info = left:FindFirstChild(name)
			if info and info:IsA("TextLabel") then
				info.AnchorPoint = Vector2.new(1, 1)
				info.Position = UDim2.fromScale(1, if name == "Version" then 1 else 0.955)
				info.Size = UDim2.fromScale(0.4, 0.035)
				info.TextXAlignment = Enum.TextXAlignment.Right
			end
		end
		local buttons = left:FindFirstChild("Buttons")
		if buttons and buttons:IsA("GuiObject") then
			buttons.AnchorPoint = Vector2.new(1, 0.5)
			buttons.Position = UDim2.fromScale(1, 0.52)
			buttons.Size = UDim2.fromScale(0.4, 0.6)
			local layout = buttons:FindFirstChildOfClass("UIListLayout")
			if layout then
				layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
				layout.Padding = UDim.new(0, 18)
			end
			local play = buttons:FindFirstChild("Play")
			if play and play:IsA("GuiObject") then
				play.Size = UDim2.fromScale(1, 0.38)
				setAnim(play, "Shine")
			end
			for _, name in { "Settings", "Credits" } do
				local button = buttons:FindFirstChild(name)
				if button and button:IsA("GuiObject") then
					button.Size = UDim2.fromScale(0.82, 0.19)
					setAnim(button, "Shine", { AnimSpeed = 0.7 })
				end
			end
		end
	end
	local blind = mainMenu:FindFirstChild("Blind")
	if blind and blind:IsA("GuiObject") then
		blind.AnchorPoint = Vector2.new(0.5, 1)
		blind.Position = UDim2.fromScale(0.2, 1.02)
		blind.Size = UDim2.fromScale(0.3, 0.64)
		setAnim(blind, "Float")
	end
	local survivor = mainMenu:FindFirstChild("Survivor")
	if survivor and survivor:IsA("GuiObject") then
		survivor.AnchorPoint = Vector2.new(0.5, 1)
		survivor.Position = UDim2.fromScale(0.43, 1.02)
		survivor.Size = UDim2.fromScale(0.26, 0.56)
		setAnim(survivor, "Float", { AnimSpeed = 1.2 })
	end
	local shade = mainMenu:FindFirstChild("Shade")
	local gradient = shade and shade:FindFirstChildOfClass("UIGradient")
	if gradient then
		gradient.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.3),
			NumberSequenceKeypoint.new(0.5, 0.55),
			NumberSequenceKeypoint.new(1, 0.25),
		})
	end
	local stripes = mainMenu:FindFirstChild("Stripes")
	if stripes and stripes:IsA("GuiObject") then
		stripes.Size = UDim2.fromScale(1, 1)
	end
	done(mainMenu, "logo a la izquierda y botones a la derecha")
end

--------------------------------------------------------------------------------
-- Animaciones en el resto de la interfaz (solo si aún no tienen)
--------------------------------------------------------------------------------
local function animIfMissing(gui: Instance?, spec: string, extra: { [string]: any }?)
	if gui and gui:GetAttribute("Anim") == nil then
		setAnim(gui, spec, extra)
	end
end

local hub = menuGui and menuGui:FindFirstChild("Hub")
local tiles = hub and hub:FindFirstChild("Tiles")
if tiles then
	for _, tile in tiles:GetChildren() do
		if tile:IsA("GuiButton") then
			animIfMissing(tile:FindFirstChild("Icon"), "Wiggle")
			animIfMissing(tile, "Shine", { AnimSpeed = 0.6 })
		end
	end
end
for _, screen in StarterGui:GetChildren() do
	if screen:IsA("ScreenGui") then
		for _, descendant in screen:GetDescendants() do
			-- Botones grandes de acción (EQUIPAR, comprar...)
			if descendant:IsA("GuiButton") and (descendant.Name == "Equip" or descendant.Name == "Buy" or descendant.Name == "Continue") then
				animIfMissing(descendant, "Shine", { AnimSpeed = 0.8 })
			end
		end
	end
end
local playerList = StarterGui:FindFirstChild("PlayerListGui")
local listContainer = playerList and playerList:FindFirstChild("Container")
if listContainer and listContainer:GetAttribute("Entrance") == nil then
	listContainer:SetAttribute("Entrance", "Right")
end
table.insert(log, "ANIM    atributos de animación revisados")
