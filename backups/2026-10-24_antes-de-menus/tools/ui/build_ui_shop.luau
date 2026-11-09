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
-- ArmoryGui
--------------------------------------------------------------------------------
local armory = kit.screenGui("ArmoryGui", { DisplayOrder = 20 })
if armory then
	local panel = kit.panel(armory, "PanelInventory", "ARMAS")
	make("Frame", {
		Name = "Tabs",
		Position = UDim2.fromScale(0.05, 0.36),
		Size = UDim2.fromScale(0.55, 0.075),
		BackgroundTransparency = 1,
		Parent = panel,
	}, {
		kit.list(Enum.FillDirection.Horizontal, 10, Enum.HorizontalAlignment.Left),
		kit.tab("Weapons", 1, "StripCobalt", "ARMAS", "IconSword"),
		kit.tab("Skins", 2, "StripPlum", "SKINS", "IconTrail"),
	})
	for _, tab in panel.Tabs:GetChildren() do
		if tab:IsA("GuiObject") then
			tab.Size = UDim2.fromScale(0.46, 1)
		end
	end
	scrollGrid("Grid", UDim2.fromScale(0.05, 0.445), UDim2.fromScale(0.55, 0.405), UDim2.fromOffset(84, 84), 10).Parent = panel
	local details = kit.details(panel, UDim2.fromScale(0.62, 0.365), UDim2.fromScale(0.33, 0.485))
	details.Visible = false
	kit.notice(panel, UDim2.fromScale(0.05, 0.86), UDim2.fromScale(0.9, 0.04))
	local templates = make("Folder", { Name = "Templates", Parent = armory })
	kit.itemCard("ItemCard").Parent = templates
	armory.Parent = StarterGui
end

--------------------------------------------------------------------------------
-- EmotesGui
--------------------------------------------------------------------------------
local emotes = kit.screenGui("EmotesGui", { DisplayOrder = 21 })
if emotes then
	local panel = kit.panel(emotes, "PanelRewards", "EMOTES")
	local slots = make("Frame", {
		Name = "Slots",
		Position = UDim2.fromScale(0.05, 0.4),
		Size = UDim2.fromScale(0.9, 0.16),
		BackgroundTransparency = 1,
		Parent = panel,
	}, { kit.list(Enum.FillDirection.Horizontal, 8) })
	for index = 1, 8 do
		local slot = make("ImageButton", {
			Name = "Slot" .. index,
			LayoutOrder = index,
			Size = UDim2.fromScale(0.11, 0.95),
			BackgroundTransparency = 1,
			Image = img(if index <= 4 then "CardCream" else "CardSky"),
			AutoButtonColor = false,
			Parent = slots,
		}, {
			aspect(1, Enum.DominantAxis.Height),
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
				Size = UDim2.fromOffset(22, 22),
				BackgroundTransparency = 0,
				BackgroundColor3 = DARK,
				Text = tostring((index - 1) % 4 + 1),
				StrokeThickness = false,
				ZIndex = 5,
			}),
			kit.icon("Lock", "IconLock", {
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(0.5, 0.5),
				Size = UDim2.fromScale(0.5, 0.5),
				Visible = false,
				ZIndex = 4,
			}),
		})
		kit.finishKey(slot:FindFirstChild("Number"))
	end
	scrollGrid("Grid", UDim2.fromScale(0.05, 0.58), UDim2.fromScale(0.9, 0.27), UDim2.fromOffset(76, 76), 10).Parent = panel
	kit.notice(panel, UDim2.fromScale(0.05, 0.86), UDim2.fromScale(0.9, 0.04))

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
			Text = "1-4 o clic · G cierra",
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
	kit.itemCard("EmoteCard").Parent = templates
	emotes.Parent = StarterGui
end

--------------------------------------------------------------------------------
-- ShopGui
--------------------------------------------------------------------------------
local function priceButton(name: string, strip: string, icon: string, props: { [string]: any }): Instance
	return kit.stripButton(name, strip, icon, "0", props)
end

local shop = kit.screenGui("ShopGui", { DisplayOrder = 22 })
if shop then
	local panel = kit.panel(shop, "PanelStore", "TIENDA", Vector2.new(1000, 750))
	panel.Title.Size = UDim2.fromScale(0.3, 0.14)
	make("Frame", {
		Name = "Coins",
		Position = UDim2.fromScale(0.6, 0.16),
		Size = UDim2.fromScale(0.25, 0.11),
		BackgroundColor3 = DARK,
		BackgroundTransparency = 0.2,
		Parent = panel,
	}, {
		corner(0.5),
		border(Color3.new(1, 1, 1), 2),
		kit.icon("Icon", "IconCoin", { Position = UDim2.fromScale(0.03, 0.08), Size = UDim2.fromScale(0.25, 0.84) }),
		label("Amount", {
			Position = UDim2.fromScale(0.3, 0.15),
			Size = UDim2.fromScale(0.64, 0.7),
			Font = Enum.Font.LuckiestGuy,
			Text = "0",
			TextColor3 = kit.GOLD,
		}),
	})
	make("Frame", {
		Name = "Tabs",
		Position = UDim2.fromScale(0.05, 0.36),
		Size = UDim2.fromScale(0.9, 0.072),
		BackgroundTransparency = 1,
		Parent = panel,
	}, {
		kit.list(Enum.FillDirection.Horizontal, 6),
		kit.tab("Daily", 1, "StripRed", "DIARIA", "IconCalendar"),
		kit.tab("Abilities", 2, "StripEmerald", "HABILID.", "IconWheel"),
		kit.tab("Skins", 3, "StripSky", "SKINS", "IconTrail"),
		kit.tab("Passes", 4, "StripGold", "PASES", "IconVip"),
		kit.tab("Currency", 5, "StripCobalt", "MONEDAS", "IconCoins"),
	})
	local pages = make("Frame", {
		Name = "Pages",
		Position = UDim2.fromScale(0.05, 0.44),
		Size = UDim2.fromScale(0.9, 0.415),
		BackgroundTransparency = 1,
		Parent = panel,
	})
	local daily = make("Frame", { Name = "Daily", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Parent = pages }, {
		label("Timer", {
			Position = UDim2.fromScale(0.55, 0),
			Size = UDim2.fromScale(0.45, 0.09),
			Text = "Nueva tienda en 00:00:00",
			TextColor3 = CREAM_TEXT,
			TextXAlignment = Enum.TextXAlignment.Right,
			StrokeThickness = false,
		}),
	})
	scrollGrid("Grid", UDim2.fromScale(0, 0.1), UDim2.fromScale(1, 0.9), UDim2.fromOffset(132, 178), 10).Parent = daily
	for _, info in {
		{ "Abilities", UDim2.fromOffset(176, 196) },
		{ "Skins", UDim2.fromOffset(176, 196) },
		{ "Passes", UDim2.fromOffset(380, 118) },
		{ "Currency", UDim2.fromOffset(150, 150) },
	} do
		local page = make("Frame", { Name = info[1], Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Visible = false, Parent = pages })
		scrollGrid("Grid", UDim2.fromScale(0, 0), UDim2.fromScale(1, 1), info[2], 10).Parent = page
	end
	kit.notice(panel, UDim2.fromScale(0.05, 0.865), UDim2.fromScale(0.9, 0.04))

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
			Text = "GIRO",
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
			Text = "¡TE HA TOCADO!",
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
		kit.stripButton("Ok", "ButtonConfirm", nil, "¡GENIAL!", {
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
	make("ImageLabel", {
		Name = "DailyCard",
		Size = UDim2.fromOffset(132, 178),
		BackgroundTransparency = 1,
		Image = img("CardCream"),
		ScaleType = Enum.ScaleType.Stretch,
		Visible = false,
		Parent = templates,
	}, {
		kit.icon("Icon", nil, {
			AnchorPoint = Vector2.new(0.5, 0),
			Position = UDim2.fromScale(0.5, 0.07),
			Size = UDim2.fromScale(0.5, 0.36),
		}),
		label("Name", {
			AnchorPoint = Vector2.new(0.5, 0),
			Position = UDim2.fromScale(0.5, 0.43),
			Size = UDim2.fromScale(0.88, 0.11),
			StrokeThickness = 1.5,
		}),
		label("Kind", {
			AnchorPoint = Vector2.new(0.5, 0),
			Position = UDim2.fromScale(0.5, 0.54),
			Size = UDim2.fromScale(0.88, 0.08),
			StrokeThickness = 1,
		}),
		priceButton("CoinButton", "StripEmerald", "IconCoin", {
			AnchorPoint = Vector2.new(0.5, 0),
			Position = UDim2.fromScale(0.5, 0.64),
			Size = UDim2.fromScale(0.9, 0.16),
		}),
		priceButton("RobuxButton", "StripGold", "IconRobux", {
			AnchorPoint = Vector2.new(0.5, 0),
			Position = UDim2.fromScale(0.5, 0.81),
			Size = UDim2.fromScale(0.9, 0.16),
		}),
		label("Owned", {
			AnchorPoint = Vector2.new(0.5, 0),
			Position = UDim2.fromScale(0.5, 0.7),
			Size = UDim2.fromScale(0.85, 0.14),
			Font = Enum.Font.LuckiestGuy,
			Text = "¡LO TIENES!",
			TextColor3 = Color3.fromRGB(140, 255, 160),
			Visible = false,
		}),
	})
	local robux = templates.DailyCard:FindFirstChild("RobuxButton")
	label("Original", {
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.fromScale(0.98, -0.1),
		Size = UDim2.fromScale(0.4, 0.55),
		RichText = true,
		Text = "<s>50</s>",
		TextColor3 = Color3.fromRGB(255, 120, 120),
		Visible = false,
		ZIndex = 4,
		Parent = robux,
	})
	make("ImageLabel", {
		Name = "SpinCard",
		Size = UDim2.fromOffset(176, 196),
		BackgroundTransparency = 1,
		Image = img("CardEmerald"),
		Visible = false,
		Parent = templates,
	}, {
		kit.icon("Icon", nil, {
			AnchorPoint = Vector2.new(0.5, 0),
			Position = UDim2.fromScale(0.5, 0.07),
			Size = UDim2.fromScale(0.42, 0.34),
		}),
		label("Name", {
			AnchorPoint = Vector2.new(0.5, 0),
			Position = UDim2.fromScale(0.5, 0.42),
			Size = UDim2.fromScale(0.88, 0.1),
			Font = Enum.Font.LuckiestGuy,
		}),
		label("Odds", {
			AnchorPoint = Vector2.new(0.5, 0),
			Position = UDim2.fromScale(0.5, 0.53),
			Size = UDim2.fromScale(0.88, 0.22),
			RichText = true,
			TextWrapped = true,
			StrokeThickness = 1,
		}),
		priceButton("Buy", "StripCream", "IconCoin", {
			AnchorPoint = Vector2.new(0.5, 1),
			Position = UDim2.fromScale(0.5, 0.95),
			Size = UDim2.fromScale(0.86, 0.17),
		}),
	})
	make("Frame", {
		Name = "PassCard",
		Size = UDim2.fromOffset(380, 118),
		BackgroundColor3 = Color3.new(1, 1, 1),
		BackgroundTransparency = 0.25,
		Visible = false,
		Parent = templates,
	}, {
		corner(0.12),
		border(CREAM_TEXT, 2),
		kit.icon("Icon", nil, { Position = UDim2.fromScale(0.02, 0.1), Size = UDim2.fromScale(0.2, 0.8) }),
		label("Name", {
			Position = UDim2.fromScale(0.24, 0.06),
			Size = UDim2.fromScale(0.5, 0.24),
			Font = Enum.Font.LuckiestGuy,
			TextColor3 = CREAM_TEXT,
			TextXAlignment = Enum.TextXAlignment.Left,
			StrokeThickness = false,
		}),
		label("Perks", {
			Position = UDim2.fromScale(0.24, 0.33),
			Size = UDim2.fromScale(0.5, 0.6),
			TextColor3 = Color3.fromRGB(45, 50, 80),
			TextWrapped = true,
			TextXAlignment = Enum.TextXAlignment.Left,
			TextYAlignment = Enum.TextYAlignment.Top,
			StrokeThickness = false,
			MaxTextSize = 14,
		}),
		priceButton("Buy", "StripGold", "IconRobux", {
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.fromScale(0.98, 0.5),
			Size = UDim2.fromScale(0.24, 0.36),
		}),
		label("Owned", {
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.fromScale(0.98, 0.5),
			Size = UDim2.fromScale(0.24, 0.3),
			Font = Enum.Font.LuckiestGuy,
			Text = "¡LO TIENES!",
			TextColor3 = Color3.fromRGB(60, 170, 80),
			StrokeThickness = false,
			Visible = false,
		}),
	})
	make("Frame", {
		Name = "ProductCard",
		Size = UDim2.fromOffset(150, 150),
		BackgroundColor3 = Color3.new(1, 1, 1),
		BackgroundTransparency = 0.25,
		Visible = false,
		Parent = templates,
	}, {
		corner(0.12),
		border(CREAM_TEXT, 2),
		kit.icon("Icon", nil, {
			AnchorPoint = Vector2.new(0.5, 0),
			Position = UDim2.fromScale(0.5, 0.06),
			Size = UDim2.fromScale(0.46, 0.42),
		}),
		label("Name", {
			AnchorPoint = Vector2.new(0.5, 0),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromScale(0.9, 0.18),
			TextColor3 = CREAM_TEXT,
			TextWrapped = true,
			StrokeThickness = false,
		}),
		priceButton("Buy", "StripGold", "IconRobux", {
			AnchorPoint = Vector2.new(0.5, 1),
			Position = UDim2.fromScale(0.5, 0.95),
			Size = UDim2.fromScale(0.86, 0.22),
		}),
	})
	make("ImageLabel", {
		Name = "ReelCard",
		Size = UDim2.fromOffset(110, 110),
		BackgroundTransparency = 1,
		Image = img("CardCream"),
		Visible = false,
		ZIndex = 13,
		Parent = templates,
	}, {
		kit.icon("Icon", nil, {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.42),
			Size = UDim2.fromScale(0.55, 0.55),
			ZIndex = 14,
		}),
		label("Name", {
			AnchorPoint = Vector2.new(0.5, 1),
			Position = UDim2.fromScale(0.5, 0.92),
			Size = UDim2.fromScale(0.85, 0.2),
			StrokeThickness = 1.5,
			ZIndex = 15,
		}),
	})
	shop.Parent = StarterGui
end

return "ok"
