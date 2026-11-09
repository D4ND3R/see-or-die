--[[
	build_ui_shop.luau
	Se ejecuta a través de tools/ui/run.luau (recibe { Kit = kit }). Crea como instancias
	editables en StarterGui:

	  ArmoryGui   inventario de armas y skins
	  EmotesGui   sección de emotes (huecos de la rueda) y la rueda que sale con G
	  ShopGui     tienda (diaria, giros, pases, monedas) y la capa de la animación del giro

	Lo que ya existe no se toca salvo que esté en la lista de regenerar.
]]

local args = ...
local kit = args.Kit
local make, label, img = kit.make, kit.label, kit.img
local corner, border, aspect = kit.corner, kit.border, kit.aspect
local DARK, CREAM_TEXT = kit.DARK, kit.CREAM_TEXT

local StarterGui = game:GetService("StarterGui")

local function scrollGrid(name: string, position: UDim2, size: UDim2, cell: UDim2, gap: number): Instance
	return make("ScrollingFrame", {
		Name = name,
		Position = position,
		Size = size,
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollBarThickness = 6,
		ScrollBarImageColor3 = CREAM_TEXT,
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		ScrollingDirection = Enum.ScrollingDirection.Y,
	}, {
		kit.grid(cell, UDim2.fromOffset(gap, gap)),
		make("UIPadding", {
			PaddingTop = UDim.new(0, 6),
			PaddingBottom = UDim.new(0, 6),
			PaddingLeft = UDim.new(0, 4),
			PaddingRight = UDim.new(0, 8),
		}),
	})
end

--------------------------------------------------------------------------------
-- Botones de abajo para saltar a otra sección (como SHOP / PERKS de las referencias)
--------------------------------------------------------------------------------
local function shortcut(parent: Instance, name: string, colorKey: string, text: string, iconKey: string, x: number, width: number, target: string): Instance
	local button = kit.colorButton(name, colorKey, text, iconKey, {
		Position = UDim2.fromScale(x, 0.855),
		Size = UDim2.fromScale(width, 0.115),
		Parent = parent,
	})
	button:SetAttribute("OpensPanel", target)
	return button
end

-- Cuadrícula sobre un fondo claro (el fondo es hermano, para que Grid siga siendo hijo
-- directo del panel como esperan los scripts)
local function boxedGrid(panel: Instance, position: UDim2, size: UDim2, cell: UDim2, gap: number)
	kit.lightBox("GridBack", position, size, panel)
	local grid = scrollGrid("Grid", position, size, cell, gap)
	grid.Parent = panel
	local padding = grid:FindFirstChildOfClass("UIPadding") :: UIPadding
	padding.PaddingTop = UDim.new(0, 10)
	padding.PaddingLeft = UDim.new(0, 8)
	padding.PaddingRight = UDim.new(0, 12)
	return grid
end

local function styledCard(name: string): Instance
	local card = kit.menuCard(name)
	card:SetAttribute("Styled", true)
	return card
end

--------------------------------------------------------------------------------
-- ArmoryGui
--------------------------------------------------------------------------------
local armory = kit.screenGui("ArmoryGui", { DisplayOrder = 20 })
if armory then
	local panel = kit.menuPanel(armory, kit.crumb("MENU", "WEAPONS"))
	make("Frame", {
		Name = "Tabs",
		Position = UDim2.fromScale(0.025, 0.145),
		Size = UDim2.fromScale(0.6, 0.075),
		BackgroundTransparency = 1,
		Parent = panel,
	}, {
		kit.list(Enum.FillDirection.Horizontal, 12, Enum.HorizontalAlignment.Left),
		kit.menuTab("Weapons", 1, "Blue", "WEAPONS", "IconSword"),
		kit.menuTab("Skins", 2, "Purple", "SKINS", "IconTrail"),
	})
	for _, tab in panel.Tabs:GetChildren() do
		if tab:IsA("GuiObject") then
			tab.Size = UDim2.new(0.5, -6, 1, 0)
		end
	end
	boxedGrid(panel, UDim2.fromScale(0.025, 0.235), UDim2.fromScale(0.6, 0.555), UDim2.fromOffset(100, 100), 10)
	local details = kit.menuDetails(panel, UDim2.fromScale(0.645, 0.145), UDim2.fromScale(0.33, 0.69))
	details.Visible = false
	kit.menuNotice(panel, UDim2.fromScale(0.025, 0.8), UDim2.fromScale(0.6, 0.04))
	shortcut(panel, "ShopShortcut", "Green", "SHOP", "IconCart", 0.025, 0.29, "Shop")
	shortcut(panel, "AbilitiesShortcut", "Orange", "ABILITIES", "IconAbilitiesStar", 0.335, 0.29, "Inventory")
	shortcut(panel, "EmotesShortcut", "Teal", "EMOTES", "IconEmote", 0.645, 0.33, "Emotes")
	local templates = make("Folder", { Name = "Templates", Parent = armory })
	styledCard("ItemCard").Parent = templates
	armory.Parent = StarterGui
end

--------------------------------------------------------------------------------
-- EmotesGui
--------------------------------------------------------------------------------
local emotes = kit.screenGui("EmotesGui", { DisplayOrder = 21 })
if emotes then
	local panel = kit.menuPanel(emotes, kit.crumb("MENU", "EMOTES"))
	boxedGrid(panel, UDim2.fromScale(0.025, 0.145), UDim2.fromScale(0.6, 0.645), UDim2.fromOffset(96, 96), 10)

	-- Huecos de la rueda (G): 4, y 8 con el pase de doble capacidad
	local wheelBox = make("Frame", {
		Name = "WheelBox",
		Position = UDim2.fromScale(0.645, 0.145),
		Size = UDim2.fromScale(0.33, 0.69),
		BackgroundColor3 = Color3.new(1, 1, 1),
		Parent = panel,
	}, {
		kit.gradient(Color3.fromRGB(240, 196, 150), Color3.fromRGB(214, 160, 116)),
		kit.corner(0, 14),
		border(DARK, 3),
		label("Title", {
			AnchorPoint = Vector2.new(0.5, 0),
			Position = UDim2.fromScale(0.5, 0.03),
			Size = UDim2.fromScale(0.9, 0.08),
			Font = Enum.Font.LuckiestGuy,
			Text = "YOUR WHEEL (G)",
			TextColor3 = Color3.fromRGB(255, 196, 60),
			StrokeThickness = 3,
		}),
		label("Hint", {
			AnchorPoint = Vector2.new(0.5, 0),
			Position = UDim2.fromScale(0.5, 0.11),
			Size = UDim2.fromScale(0.9, 0.05),
			Text = "Pick an emote, then a slot",
			StrokeThickness = 1.5,
		}),
		label("Page1", {
			Position = UDim2.fromScale(0.06, 0.17),
			Size = UDim2.fromScale(0.88, 0.05),
			Font = Enum.Font.LuckiestGuy,
			Text = "WHEEL 1",
			TextXAlignment = Enum.TextXAlignment.Left,
			StrokeThickness = 2,
		}),
		label("Page2", {
			Position = UDim2.fromScale(0.06, 0.575),
			Size = UDim2.fromScale(0.88, 0.05),
			Font = Enum.Font.LuckiestGuy,
			Text = "WHEEL 2 (PASS)",
			TextXAlignment = Enum.TextXAlignment.Left,
			StrokeThickness = 2,
		}),
	})
	-- Rueda 1 (huecos 1-4) y rueda 2 (5-8, con el pase), una fila de cuatro cada una
	local slots = make("Frame", {
		Name = "Slots",
		Position = UDim2.fromScale(0.665, 0.33),
		Size = UDim2.fromScale(0.29, 0.44),
		BackgroundTransparency = 1,
		Parent = panel,
	})
	for index = 1, 8 do
		local slot = styledCard("Slot" .. index)
		slot.Visible = true
		slot.LayoutOrder = index
		local column = (index - 1) % 4
		local row = math.floor((index - 1) / 4)
		slot.Position = UDim2.fromScale(column * 0.25 + 0.01, if row == 0 then 0.1 else 0.62)
		slot.Size = UDim2.fromScale(0.23, 0.23)
		aspect(1, Enum.DominantAxis.Width).Parent = slot
		slot:FindFirstChild("Tag"):Destroy()
		slot:FindFirstChild("Equipped"):Destroy()
		slot:FindFirstChild("Selection"):Destroy()
		local number = label("Number", {
			Position = UDim2.fromOffset(-6, -6),
			Size = UDim2.fromOffset(22, 22),
			BackgroundTransparency = 0,
			BackgroundColor3 = DARK,
			Text = tostring((index - 1) % 4 + 1),
			StrokeThickness = false,
			ZIndex = 6,
		})
		number.Parent = slot
		kit.finishKey(number)
		kit.icon("Lock", "IconLock", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.45),
			Size = UDim2.fromScale(0.45, 0.45),
			Visible = false,
			ZIndex = 6,
		}).Parent = slot
		slot.Parent = slots
	end
	-- Los títulos de las ruedas, a la altura de cada bloque
	wheelBox.Page1.Position = UDim2.fromScale(0.06, 0.25)
	wheelBox.Page2.Position = UDim2.fromScale(0.06, 0.58)
	kit.menuNotice(panel, UDim2.fromScale(0.025, 0.8), UDim2.fromScale(0.6, 0.04))
	shortcut(panel, "ShopShortcut", "Green", "SHOP", "IconCart", 0.025, 0.29, "Shop")
	shortcut(panel, "AbilitiesShortcut", "Orange", "ABILITIES", "IconAbilitiesStar", 0.335, 0.29, "Inventory")
	shortcut(panel, "WeaponsShortcut", "Blue", "WEAPONS", "IconSword", 0.645, 0.33, "Armory")

	-- Rueda de emotes (G)
	local wheel = make("Frame", {
		Name = "Wheel",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(340, 340),
		BackgroundColor3 = DARK,
		BackgroundTransparency = 0.35,
		Visible = false,
		Parent = emotes,
	}, {
		corner(1),
		border(Color3.new(1, 1, 1), 3),
		label("Center", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.47),
			Size = UDim2.fromScale(0.36, 0.12),
			Font = Enum.Font.LuckiestGuy,
			Text = "EMOTES",
		}),
		label("Hint", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.57),
			Size = UDim2.fromScale(0.4, 0.07),
			Text = "1-4 or click · G closes",
			TextColor3 = Color3.fromRGB(200, 210, 255),
		}),
	})
	local positions = {
		UDim2.fromScale(0.5, 0.17),
		UDim2.fromScale(0.83, 0.5),
		UDim2.fromScale(0.5, 0.83),
		UDim2.fromScale(0.17, 0.5),
	}
	for index, position in positions do
		local segment = make("ImageButton", {
			Name = "Segment" .. index,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = position,
			Size = UDim2.fromOffset(92, 92),
			BackgroundTransparency = 1,
			Image = img("CardCream"),
			AutoButtonColor = false,
			Parent = wheel,
		}, {
			kit.icon("Icon", nil, {
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(0.5, 0.42),
				Size = UDim2.fromScale(0.55, 0.55),
				ZIndex = 2,
			}),
			label("Name", {
				AnchorPoint = Vector2.new(0.5, 1),
				Position = UDim2.fromScale(0.5, 0.94),
				Size = UDim2.fromScale(0.86, 0.2),
				StrokeThickness = 1.5,
				ZIndex = 3,
			}),
			label("Number", {
				Position = UDim2.fromOffset(-5, -5),
				Size = UDim2.fromOffset(24, 24),
				BackgroundTransparency = 0,
				BackgroundColor3 = DARK,
				Text = tostring(index),
				StrokeThickness = false,
				ZIndex = 5,
			}),
		})
		kit.finishKey(segment:FindFirstChild("Number"))
	end
	make("ImageButton", {
		Name = "Prev",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.3, 0, 1, 8),
		Size = UDim2.fromOffset(48, 48),
		BackgroundTransparency = 1,
		Image = img("ButtonBack"),
		AutoButtonColor = false,
		Parent = wheel,
	})
	make("ImageButton", {
		Name = "Next",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.7, 0, 1, 8),
		Size = UDim2.fromOffset(48, 48),
		BackgroundTransparency = 1,
		Image = img("ButtonBack"),
		Rotation = 180,
		AutoButtonColor = false,
		Parent = wheel,
	})
	label("Page", {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 1, 16),
		Size = UDim2.fromOffset(70, 32),
		Font = Enum.Font.LuckiestGuy,
		Text = "1/2",
		Parent = wheel,
	})

	local templates = make("Folder", { Name = "Templates", Parent = emotes })
	styledCard("EmoteCard").Parent = templates
	emotes.Parent = StarterGui
end

--------------------------------------------------------------------------------
-- ShopGui
--------------------------------------------------------------------------------
local shop = kit.screenGui("ShopGui", { DisplayOrder = 22 })
if shop then
	local panel = kit.menuPanel(shop, kit.crumb("SHOP", "DAILY"), Vector2.new(1140, 760))
	-- Tus monedas, en la cabecera junto a Cerrar
	make("Frame", {
		Name = "Coins",
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.fromScale(0.885, 0.06),
		Size = UDim2.fromScale(0.17, 0.07),
		BackgroundColor3 = DARK,
		ZIndex = 3,
		Parent = panel,
	}, {
		corner(0.5),
		border(kit.GOLD, 2.5),
		kit.icon("Icon", "IconCoin", {
			AnchorPoint = Vector2.new(0, 0.5),
			Position = UDim2.new(0, -6, 0.5, 0),
			Size = UDim2.fromScale(0.34, 1.3),
			ZIndex = 4,
		}),
		label("Amount", {
			Position = UDim2.fromScale(0.3, 0.12),
			Size = UDim2.fromScale(0.64, 0.76),
			Font = Enum.Font.LuckiestGuy,
			Text = "0",
			TextColor3 = kit.GOLD,
			ZIndex = 4,
		}),
	})
	make("Frame", {
		Name = "Tabs",
		Position = UDim2.fromScale(0.025, 0.145),
		Size = UDim2.fromScale(0.95, 0.08),
		BackgroundTransparency = 1,
		Parent = panel,
	}, {
		kit.list(Enum.FillDirection.Horizontal, 10),
		kit.menuTab("Daily", 1, "Orange", "DAILY", "IconCalendar"),
		kit.menuTab("Abilities", 2, "Green", "ABILITIES", "IconWheel"),
		kit.menuTab("Skins", 3, "Purple", "SKINS", "IconTrail"),
		kit.menuTab("Passes", 4, "Red", "PASSES", "IconVip"),
		kit.menuTab("Currency", 5, "Gold", "COINS", "IconCoins"),
	})
	kit.lightBox("PagesBack", UDim2.fromScale(0.025, 0.245), UDim2.fromScale(0.95, 0.62), panel)
	local pages = make("Frame", {
		Name = "Pages",
		Position = UDim2.fromScale(0.035, 0.255),
		Size = UDim2.fromScale(0.93, 0.6),
		BackgroundTransparency = 1,
		Parent = panel,
	})
	local daily = make("Frame", { Name = "Daily", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Parent = pages }, {
		label("Timer", {
			Position = UDim2.fromScale(0.5, 0),
			Size = UDim2.fromScale(0.5, 0.08),
			Text = "New shop in 00:00:00",
			TextColor3 = CREAM_TEXT,
			TextXAlignment = Enum.TextXAlignment.Right,
			StrokeThickness = false,
		}),
		label("Heading", {
			Position = UDim2.fromScale(0, 0),
			Size = UDim2.fromScale(0.5, 0.08),
			Font = Enum.Font.LuckiestGuy,
			Text = "TODAY'S DEALS",
			TextColor3 = Color3.fromRGB(255, 150, 40),
			TextXAlignment = Enum.TextXAlignment.Left,
			StrokeThickness = 2,
		}),
	})
	scrollGrid("Grid", UDim2.fromScale(0, 0.1), UDim2.fromScale(1, 0.9), UDim2.fromOffset(138, 188), 12).Parent = daily
	for _, info in {
		{ "Abilities", UDim2.fromOffset(200, 220) },
		{ "Skins", UDim2.fromOffset(200, 220) },
		{ "Passes", UDim2.fromOffset(470, 132) },
		{ "Currency", UDim2.fromOffset(170, 176) },
	} do
		local page = make("Frame", { Name = info[1], Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Visible = false, Parent = pages })
		scrollGrid("Grid", UDim2.fromScale(0, 0), UDim2.fromScale(1, 1), info[2], 12).Parent = page
	end
	kit.menuNotice(panel, UDim2.fromScale(0.025, 0.89), UDim2.fromScale(0.95, 0.045))

	-- Capa del giro
	local spin = make("Frame", {
		Name = "Spin",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Color3.new(0, 0, 0),
		BackgroundTransparency = 0.35,
		Visible = false,
		ZIndex = 10,
		Parent = shop,
	}, {
		label("Title", {
			AnchorPoint = Vector2.new(0.5, 0),
			Position = UDim2.fromScale(0.5, 0.16),
			Size = UDim2.fromScale(0.6, 0.08),
			Font = Enum.Font.LuckiestGuy,
			Text = "SPIN",
			TextColor3 = kit.GOLD,
			StrokeThickness = 3,
			ZIndex = 11,
		}),
	})
	make("Frame", {
		Name = "Window",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.42),
		Size = UDim2.new(0.8, 0, 0, 150),
		BackgroundColor3 = Color3.fromRGB(250, 244, 228),
		ClipsDescendants = true,
		ZIndex = 11,
		Parent = spin,
	}, {
		corner(0.12),
		border(DARK, 4),
		make("Frame", {
			Name = "Reel",
			AnchorPoint = Vector2.new(0, 0.5),
			Position = UDim2.fromScale(0, 0.5),
			Size = UDim2.new(0, 0, 0, 120),
			AutomaticSize = Enum.AutomaticSize.X,
			BackgroundTransparency = 1,
			ZIndex = 12,
		}, { kit.list(Enum.FillDirection.Horizontal, 10, Enum.HorizontalAlignment.Left) }),
		make("Frame", {
			Name = "Marker",
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.new(0, 5, 1, 0),
			BackgroundColor3 = kit.GOLD,
			BorderSizePixel = 0,
			ZIndex = 20,
		}, { border(DARK, 2) }),
	})
	local result = make("ImageLabel", {
		Name = "Result",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.66),
		Size = UDim2.fromScale(0.45, 0.48),
		BackgroundTransparency = 1,
		Image = img("PanelDaily"),
		Visible = false,
		ZIndex = 30,
		Parent = spin,
	}, {
		aspect(4 / 3, Enum.DominantAxis.Height),
		make("UISizeConstraint", { MaxSize = Vector2.new(560, 420) }),
		label("Header", {
			Position = UDim2.fromScale(0.27, 0.15),
			Size = UDim2.fromScale(0.55, 0.14),
			Font = Enum.Font.LuckiestGuy,
			Text = "YOU GOT IT!",
			TextXAlignment = Enum.TextXAlignment.Left,
			StrokeThickness = 3,
			ZIndex = 31,
		}),
		kit.icon("Icon", nil, {
			AnchorPoint = Vector2.new(0.5, 0),
			Position = UDim2.fromScale(0.5, 0.37),
			Size = UDim2.fromScale(0.25, 0.25),
			ZIndex = 31,
		}),
		label("Name", {
			AnchorPoint = Vector2.new(0.5, 0),
			Position = UDim2.fromScale(0.5, 0.62),
			Size = UDim2.fromScale(0.8, 0.09),
			Font = Enum.Font.LuckiestGuy,
			TextColor3 = CREAM_TEXT,
			StrokeThickness = false,
			ZIndex = 31,
		}),
		label("Rarity", {
			AnchorPoint = Vector2.new(0.5, 0),
			Position = UDim2.fromScale(0.5, 0.71),
			Size = UDim2.fromScale(0.6, 0.06),
			StrokeThickness = 1.5,
			ZIndex = 31,
		}),
		label("Extra", {
			AnchorPoint = Vector2.new(0.5, 0),
			Position = UDim2.fromScale(0.5, 0.775),
			Size = UDim2.fromScale(0.85, 0.05),
			TextColor3 = kit.MUTED_TEXT,
			StrokeThickness = false,
			ZIndex = 31,
		}),
		kit.stripButton("Ok", "ButtonConfirm", nil, "AWESOME!", {
			LabelLeft = 0.3,
			AnchorPoint = Vector2.new(0.5, 1),
			Position = UDim2.fromScale(0.5, 0.95),
			Size = UDim2.fromScale(0.45, 0.11),
			ZIndex = 31,
		}),
	})
	for _, item in result:GetDescendants() do
		if item:IsA("GuiObject") then
			item.ZIndex = math.max(item.ZIndex, 31)
		end
	end

	local templates = make("Folder", { Name = "Templates", Parent = shop })
	-- Tarjetas blancas con una cabecera de color (como "Movement" / "Defense" de las referencias)
	local function whiteCard(name: string, size: UDim2, headerColor: string?): Instance
		local card = make("ImageLabel", {
			Name = name,
			Size = size,
			BackgroundColor3 = Color3.new(1, 1, 1),
			Image = "",
			Visible = false,
			Parent = templates,
		}, {
			kit.gradient(Color3.fromRGB(255, 255, 255), Color3.fromRGB(232, 236, 250)),
			kit.corner(0, 12),
			border(DARK, 3),
		})
		card:SetAttribute("Styled", true)
		if headerColor then
			local colors = kit.COLORS[headerColor]
			make("Frame", {
				Name = "Header",
				Size = UDim2.fromScale(1, 0.13),
				BackgroundColor3 = Color3.new(1, 1, 1),
				BorderSizePixel = 0,
				Parent = card,
			}, {
				kit.gradient(colors[1], colors[2]),
				kit.corner(0, 12),
				make("Frame", {
					Name = "Square",
					Position = UDim2.fromScale(0, 0.5),
					Size = UDim2.fromScale(1, 0.5),
					BackgroundColor3 = colors[2],
					BorderSizePixel = 0,
				}),
			})
		end
		return card
	end

	local daily = whiteCard("DailyCard", UDim2.fromOffset(138, 188), "Orange")
	label("Kind", {
		Position = UDim2.fromScale(0.06, 0.01),
		Size = UDim2.fromScale(0.88, 0.11),
		Font = Enum.Font.LuckiestGuy,
		TextXAlignment = Enum.TextXAlignment.Left,
		StrokeThickness = 1.5,
		ZIndex = 3,
		Parent = daily,
	})
	make("Frame", {
		Name = "RarityBar",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.42),
		Size = UDim2.fromScale(0.62, 0.08),
		BackgroundColor3 = Color3.fromRGB(150, 230, 140),
		BackgroundTransparency = 0.25,
		ZIndex = 2,
		Parent = daily,
	}, { corner(1) })
	kit.icon("Icon", nil, {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromScale(0.5, 0.15),
		Size = UDim2.fromScale(0.5, 0.3),
		ZIndex = 3,
	}).Parent = daily
	label("Name", {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromScale(0.5, 0.47),
		Size = UDim2.fromScale(0.9, 0.11),
		Font = Enum.Font.LuckiestGuy,
		TextColor3 = DARK,
		StrokeThickness = false,
		ZIndex = 3,
		Parent = daily,
	})
	kit.priceButton("CoinButton", "Gold", "IconCoin", {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromScale(0.5, 0.6),
		Size = UDim2.fromScale(0.9, 0.17),
		ZIndex = 3,
		Parent = daily,
	})
	local robux = kit.priceButton("RobuxButton", "Green", "IconRobux", {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromScale(0.5, 0.79),
		Size = UDim2.fromScale(0.9, 0.17),
		ZIndex = 3,
		Parent = daily,
	})
	label("Original", {
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.fromScale(0.98, -0.12),
		Size = UDim2.fromScale(0.4, 0.55),
		RichText = true,
		Text = "<s>50</s>",
		TextColor3 = Color3.fromRGB(255, 120, 120),
		Visible = false,
		ZIndex = 6,
		Parent = robux,
	})
	label("Owned", {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromScale(0.5, 0.66),
		Size = UDim2.fromScale(0.85, 0.16),
		Font = Enum.Font.LuckiestGuy,
		Text = "OWNED!",
		TextColor3 = Color3.fromRGB(110, 230, 120),
		Visible = false,
		ZIndex = 4,
		Parent = daily,
	})

	local spinCard = whiteCard("SpinCard", UDim2.fromOffset(200, 220), "Green")
	label("Name", {
		Position = UDim2.fromScale(0.06, 0.01),
		Size = UDim2.fromScale(0.88, 0.11),
		Font = Enum.Font.LuckiestGuy,
		StrokeThickness = 1.5,
		ZIndex = 3,
		Parent = spinCard,
	})
	kit.icon("Icon", nil, {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromScale(0.5, 0.15),
		Size = UDim2.fromScale(0.4, 0.3),
		ZIndex = 3,
	}).Parent = spinCard
	label("Odds", {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromScale(0.5, 0.47),
		Size = UDim2.fromScale(0.9, 0.27),
		RichText = true,
		TextWrapped = true,
		StrokeThickness = 1,
		ZIndex = 3,
		Parent = spinCard,
	})
	kit.priceButton("Buy", "Gold", "IconCoin", {
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.fromScale(0.5, 0.96),
		Size = UDim2.fromScale(0.88, 0.17),
		ZIndex = 3,
		Parent = spinCard,
	})

	-- Pases: tarjeta roja con icono redondo y precio verde (como PASSES de las referencias)
	local pass = make("Frame", {
		Name = "PassCard",
		Size = UDim2.fromOffset(470, 132),
		BackgroundColor3 = Color3.new(1, 1, 1),
		Visible = false,
		Parent = templates,
	}, {
		kit.gradient(Color3.fromRGB(235, 70, 90), Color3.fromRGB(170, 24, 60)),
		kit.corner(0, 12),
		border(DARK, 3),
		make("Frame", {
			Name = "Circle",
			AnchorPoint = Vector2.new(0, 0.5),
			Position = UDim2.fromScale(0.02, 0.5),
			Size = UDim2.fromScale(0.24, 0.86),
			BackgroundColor3 = Color3.fromRGB(255, 230, 240),
		}, { aspect(1), corner(1), border(Color3.fromRGB(255, 200, 220), 3) }),
		kit.icon("Icon", nil, {
			AnchorPoint = Vector2.new(0, 0.5),
			Position = UDim2.fromScale(0.04, 0.5),
			Size = UDim2.fromScale(0.2, 0.7),
			ZIndex = 2,
		}),
		label("Name", {
			Position = UDim2.fromScale(0.27, 0.06),
			Size = UDim2.fromScale(0.45, 0.26),
			Font = Enum.Font.LuckiestGuy,
			TextColor3 = Color3.fromRGB(255, 230, 120),
			TextXAlignment = Enum.TextXAlignment.Left,
			StrokeThickness = 2.5,
		}),
		label("Perks", {
			Position = UDim2.fromScale(0.27, 0.36),
			Size = UDim2.fromScale(0.45, 0.58),
			TextWrapped = true,
			TextXAlignment = Enum.TextXAlignment.Left,
			TextYAlignment = Enum.TextYAlignment.Top,
			StrokeThickness = 1.5,
			MaxTextSize = 16,
		}),
		kit.priceButton("Buy", "Green", "IconRobux", {
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.fromScale(0.98, 0.5),
			Size = UDim2.fromScale(0.24, 0.42),
		}),
		label("Owned", {
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.fromScale(0.98, 0.5),
			Size = UDim2.fromScale(0.24, 0.32),
			Font = Enum.Font.LuckiestGuy,
			Text = "OWNED!",
			TextColor3 = Color3.fromRGB(150, 255, 150),
			Visible = false,
		}),
	})
	pass:SetAttribute("Styled", true)

	local product = whiteCard("ProductCard", UDim2.fromOffset(170, 176), nil)
	kit.icon("Icon", nil, {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromScale(0.5, 0.06),
		Size = UDim2.fromScale(0.46, 0.4),
	}).Parent = product
	label("Name", {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromScale(0.5, 0.48),
		Size = UDim2.fromScale(0.9, 0.2),
		Font = Enum.Font.LuckiestGuy,
		TextColor3 = DARK,
		TextWrapped = true,
		StrokeThickness = false,
		Parent = product,
	})
	kit.priceButton("Buy", "Green", "IconRobux", {
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.fromScale(0.5, 0.95),
		Size = UDim2.fromScale(0.86, 0.22),
		Parent = product,
	})

	local reel = styledCard("ReelCard")
	reel.Size = UDim2.fromOffset(110, 110)
	reel.Visible = false
	for _, item in reel:GetDescendants() do
		if item:IsA("GuiObject") then
			item.ZIndex += 12
		end
	end
	reel.ZIndex = 13
	reel.Parent = templates
	shop.Parent = StarterGui
end

return "ok"
