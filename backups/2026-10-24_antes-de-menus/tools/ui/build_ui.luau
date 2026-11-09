--[[
	build_ui.luau
	Se ejecuta en Roblox Studio (execute_luau del MCP, modo Edit) con
	tools/studio_sync_server.py en marcha, a través de tools/ui/run.luau, que le pasa
	{ Kit = kit, Presets = vfx-presets.json }. Crea como INSTANCIAS editables:

	  StarterGui      HudGui, RoundGui, MenuGui, InventoryGui, SoundIndicatorGui,
	                  PlayerListGui, UiEffectsGui, CustomMovementCrosshair
	  SoundService    SoundGroups Music, Ambience, SFX, UI
	  ReplicatedStorage > Assets > VFX > Gameplay   35 efectos de partículas (pack ECHO)

	Lo que ya existe NO se toca (para no perder cambios hechos en Studio), salvo lo que
	esté en la lista de regenerar. RoundGui y PlayerListGui se completan si les falta algo
	(el texto del modo y las victorias) sin rehacerlos.
]]

local args = ...
local kit = args.Kit
local presets = args.Presets
local make, label, img = kit.make, kit.label, kit.img
local corner, border, aspect = kit.corner, kit.border, kit.aspect
local DARK, CREAM_TEXT = kit.DARK, kit.CREAM_TEXT
local log = kit.log
local REBUILD = kit.rebuild

local StarterGui = game:GetService("StarterGui")
local SoundService = game:GetService("SoundService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

--------------------------------------------------------------------------------
-- HudGui: habilidades, silbido, vida, energía, monedas, victorias y avisos
--------------------------------------------------------------------------------
local function abilitySlot(name: string, order: number, key: string, text: string, icon: string): Instance
	local slot = make("ImageButton", {
		Name = name,
		LayoutOrder = order,
		Size = UDim2.fromOffset(78, 78),
		BackgroundTransparency = 1,
		Image = img("CardSlate"),
		AutoButtonColor = false,
	}, {
		kit.icon("Icon", icon, {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.47),
			Size = UDim2.fromScale(0.64, 0.64),
			ZIndex = 1,
		}),
		make("Frame", {
			Name = "Hold",
			AnchorPoint = Vector2.new(0.5, 1),
			Position = UDim2.fromScale(0.5, 0.9),
			Size = UDim2.fromScale(0.8, 0.8),
			BackgroundColor3 = Color3.fromRGB(255, 80, 40),
			BackgroundTransparency = 0.35,
			Visible = false,
			ZIndex = 2,
		}, { corner(0.18) }),
		make("Frame", {
			Name = "Cooldown",
			AnchorPoint = Vector2.new(0.5, 1),
			Position = UDim2.fromScale(0.5, 0.9),
			Size = UDim2.fromScale(0.8, 0.8),
			BackgroundColor3 = Color3.new(0, 0, 0),
			BackgroundTransparency = 0.4,
			Visible = false,
			ZIndex = 3,
		}, { corner(0.18) }),
		label("Countdown", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.48),
			Size = UDim2.fromScale(0.7, 0.45),
			Font = Enum.Font.LuckiestGuy,
			TextColor3 = kit.GOLD,
			StrokeThickness = 2.5,
			ZIndex = 4,
		}),
		kit.keyBadge(key, 26),
		label("Label", {
			AnchorPoint = Vector2.new(0.5, 0),
			Position = UDim2.new(0.5, 0, 1, -2),
			Size = UDim2.new(1.4, 0, 0, 18),
			Text = text,
			ZIndex = 5,
		}),
	})
	kit.finishKey(slot:FindFirstChild("Key"))
	return slot
end

local function bar(name: string, frameImage: string, fillImage: string, track: { X: number, Y: number, W: number, H: number }, slice: Rect, props: { [string]: any }): Instance
	local base = {
		Name = name,
		BackgroundTransparency = 1,
	}
	for key, value in props do
		base[key] = value
	end
	return make("Frame", base, {
		make("ImageLabel", {
			Name = "Fill",
			Position = UDim2.fromScale(track.X, track.Y),
			Size = UDim2.fromScale(track.W, track.H),
			BackgroundTransparency = 1,
			Image = img(fillImage),
			ScaleType = Enum.ScaleType.Slice,
			SliceCenter = slice,
			SliceScale = 0.22,
			ZIndex = 1,
		}),
		make("ImageLabel", {
			Name = "Frame",
			Size = UDim2.fromScale(1, 1),
			BackgroundTransparency = 1,
			Image = img(frameImage),
			ZIndex = 2,
		}),
		label("Label", {
			Position = UDim2.fromScale(track.X, track.Y - 0.02),
			Size = UDim2.fromScale(track.W, track.H + 0.04),
			Text = "100 / 100",
			ZIndex = 3,
		}),
	})
end

local hud = kit.screenGui("HudGui", { DisplayOrder = 5 })
if hud then
	local abilityBar = make("Frame", {
		Name = "AbilityBar",
		AnchorPoint = Vector2.new(1, 1),
		-- A la izquierda del StateButton de GeneralGui (que está en X = 0.93)
		Position = UDim2.new(0.93, -14, 1, -30),
		Size = UDim2.fromOffset(450, 78),
		BackgroundTransparency = 1,
		Parent = hud,
	}, { kit.list(Enum.FillDirection.Horizontal, 12, Enum.HorizontalAlignment.Right, Enum.VerticalAlignment.Bottom) })
	abilitySlot("DashSlot", 1, "E", "Dash", "IconDash").Parent = abilityBar
	abilitySlot("Slot1", 2, "Q", "Habilidad 1", "IconBoombox").Parent = abilityBar
	abilitySlot("Slot2", 3, "R", "Habilidad 2", "IconSpring").Parent = abilityBar
	abilitySlot("Slot3", 4, "T", "Habilidad 3", "IconShield").Parent = abilityBar
	abilitySlot("WhistleSlot", 5, "F", "Silbar", "IconWhistle").Parent = abilityBar

	make("ImageLabel", {
		Name = "ForcedWhistle",
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(0.93, -10, 1, -138),
		Size = UDim2.fromOffset(228, 76),
		BackgroundTransparency = 1,
		Image = img("StripSlate"),
		Visible = false,
		Parent = hud,
	}, {
		kit.icon("Icon", "IconWarning", {
			AnchorPoint = Vector2.new(0, 0.5),
			Position = UDim2.fromScale(0.07, 0.5),
			Size = UDim2.fromOffset(32, 32),
		}),
		label("Text", {
			AnchorPoint = Vector2.new(0, 0.5),
			Position = UDim2.fromScale(0.25, 0.5),
			Size = UDim2.fromScale(0.68, 0.36),
			Font = Enum.Font.LuckiestGuy,
			Text = "SILBIDO EN 10s",
			TextColor3 = kit.GOLD,
			TextXAlignment = Enum.TextXAlignment.Left,
		}),
	})

	-- Huecos transparentes de las barras según bar-anchors.json del pack
	bar("HealthBar", "BarHealthFrame", "BarHealthFill", { X = 0.2597, Y = 0.511, W = 0.632, H = 0.229 }, Rect.new(52, 20, 460, 83), {
		AnchorPoint = Vector2.new(0.5, 1),
		-- Por encima de la barra de herramientas de Roblox (abajo en el centro)
		Position = UDim2.new(0.5, 0, 1, -118),
		Size = UDim2.fromOffset(300, 100),
		Parent = hud,
	})
	bar("StaminaBar", "BarEnergyFrame", "BarEnergyFill", { X = 0.2661, Y = 0.3702, W = 0.6183, H = 0.2597 }, Rect.new(40, 15, 472, 75), {
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -64),
		Size = UDim2.fromOffset(230, 77),
		Parent = hud,
	})

	make("Frame", {
		Name = "StatusBar",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -226),
		Size = UDim2.fromOffset(320, 34),
		BackgroundColor3 = DARK,
		BackgroundTransparency = 0.2,
		Visible = false,
		Parent = hud,
	}, {
		corner(0.5),
		border(Color3.new(1, 1, 1), 2),
		make("Frame", {
			Name = "Fill",
			Size = UDim2.fromScale(1, 1),
			BackgroundColor3 = Color3.fromRGB(255, 80, 60),
			BackgroundTransparency = 0.2,
		}, { corner(0.5) }),
		label("Label", {
			Size = UDim2.fromScale(1, 1),
			Font = Enum.Font.LuckiestGuy,
			Text = "¡ATURDIDO!",
			ZIndex = 2,
		}),
	})

	local currency = make("Frame", {
		Name = "Currency",
		-- Debajo del temporizador de RoundGui (arriba a la izquierda)
		Position = UDim2.fromOffset(14, 96),
		Size = UDim2.fromOffset(230, 130),
		BackgroundTransparency = 1,
		Parent = hud,
	}, { kit.list(Enum.FillDirection.Vertical, 4, Enum.HorizontalAlignment.Left, Enum.VerticalAlignment.Top) })
	make("ImageLabel", {
		Name = "Coins",
		LayoutOrder = 1,
		Size = UDim2.fromOffset(210, 70),
		BackgroundTransparency = 1,
		Image = img("CounterCoins"),
		Parent = currency,
	}, {
		-- Hueco oscuro de la imagen del contador
		label("Amount", {
			Position = UDim2.fromScale(0.43, 0.38),
			Size = UDim2.fromScale(0.48, 0.32),
			Font = Enum.Font.LuckiestGuy,
			Text = "0",
			TextXAlignment = Enum.TextXAlignment.Center,
		}),
		label("Boost", {
			Position = UDim2.fromScale(0.43, 0.76),
			Size = UDim2.fromScale(0.48, 0.24),
			Text = "x2 · 15:00",
			TextColor3 = Color3.fromRGB(140, 255, 160),
			Visible = false,
		}),
	})
	make("ImageLabel", {
		Name = "Wins",
		LayoutOrder = 2,
		Size = UDim2.fromOffset(150, 50),
		BackgroundTransparency = 1,
		Image = img("StripSlate"),
		Parent = currency,
	}, {
		kit.icon("Icon", "IconTrophy", {
			AnchorPoint = Vector2.new(0, 0.5),
			Position = UDim2.fromScale(0.06, 0.5),
			Size = UDim2.fromScale(0.26, 0.85),
		}),
		label("Amount", {
			Position = UDim2.fromScale(0.36, 0.22),
			Size = UDim2.fromScale(0.56, 0.56),
			Font = Enum.Font.LuckiestGuy,
			Text = "0",
			TextXAlignment = Enum.TextXAlignment.Left,
		}),
	})

	make("Frame", { Name = "Popups", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Active = false, Parent = hud })
	make("Frame", {
		Name = "Toasts",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 190),
		Size = UDim2.fromOffset(440, 240),
		BackgroundTransparency = 1,
		Parent = hud,
	}, { kit.list(Enum.FillDirection.Vertical, 6, Enum.HorizontalAlignment.Center, Enum.VerticalAlignment.Top) })

	local templates = make("Folder", { Name = "Templates", Parent = hud })
	make("Frame", {
		Name = "CoinPopup",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Size = UDim2.fromOffset(110, 40),
		BackgroundTransparency = 1,
		Visible = false,
		Parent = templates,
	}, {
		kit.icon("Icon", "IconCoin", { Size = UDim2.fromOffset(34, 34), Position = UDim2.fromOffset(0, 3) }),
		label("Text", {
			Position = UDim2.fromOffset(38, 0),
			Size = UDim2.new(1, -38, 1, 0),
			Font = Enum.Font.LuckiestGuy,
			Text = "+5",
			TextColor3 = kit.GOLD,
			TextXAlignment = Enum.TextXAlignment.Left,
			StrokeThickness = 2.5,
		}),
	})
	make("ImageLabel", {
		Name = "Toast",
		Size = UDim2.fromOffset(420, 54),
		BackgroundTransparency = 1,
		Image = img("StripSlate"),
		Visible = false,
		Parent = templates,
	}, {
		kit.icon("Icon", "IconInfo", {
			AnchorPoint = Vector2.new(0, 0.5),
			Position = UDim2.fromScale(0.04, 0.5),
			Size = UDim2.fromOffset(34, 34),
		}),
		label("Text", {
			Position = UDim2.fromScale(0.15, 0.2),
			Size = UDim2.fromScale(0.8, 0.6),
			Text = "Aviso",
			TextXAlignment = Enum.TextXAlignment.Left,
		}),
	})
	hud.Parent = StarterGui
end

--------------------------------------------------------------------------------
-- RoundGui: estado, modo, tiempo y anuncios
--------------------------------------------------------------------------------
local round = kit.screenGui("RoundGui", { DisplayOrder = 10 })
if round then
	local top = make("Frame", {
		Name = "Top",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 2),
		Size = UDim2.fromOffset(330, 190),
		BackgroundTransparency = 1,
		Parent = round,
	})
	make("ImageLabel", {
		Name = "Status",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromScale(0.5, 0),
		Size = UDim2.fromOffset(330, 110),
		BackgroundTransparency = 1,
		Image = img("StatusBase"),
		Parent = top,
	}, {
		label("Title", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.49),
			Size = UDim2.fromScale(0.66, 0.34),
			Font = Enum.Font.LuckiestGuy,
			Text = "ESPERANDO JUGADORES",
			StrokeThickness = 2.5,
		}),
	})
	local timeTrack = { X = 0.2551, Y = 0.5083, W = 0.6363, H = 0.1685 }
	make("Frame", {
		Name = "Timer",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 90),
		Size = UDim2.fromOffset(240, 80),
		BackgroundTransparency = 1,
		Parent = top,
	}, {
		make("ImageLabel", {
			Name = "Fill",
			Position = UDim2.fromScale(timeTrack.X, timeTrack.Y),
			Size = UDim2.fromScale(timeTrack.W, timeTrack.H),
			BackgroundTransparency = 1,
			Image = img("BarTimeFill"),
			ScaleType = Enum.ScaleType.Slice,
			SliceCenter = Rect.new(48, 20, 464, 76),
			SliceScale = 0.2,
			ZIndex = 1,
		}),
		make("ImageLabel", {
			Name = "Frame",
			Size = UDim2.fromScale(1, 1),
			BackgroundTransparency = 1,
			Image = img("BarTimeFrame"),
			ZIndex = 2,
		}),
		label("TimeLabel", {
			Position = UDim2.fromScale(timeTrack.X, 0.3),
			Size = UDim2.fromScale(timeTrack.W, 0.5),
			Font = Enum.Font.LuckiestGuy,
			Text = "00:00",
			StrokeThickness = 2.5,
			ZIndex = 3,
		}),
	})
	make("Frame", {
		Name = "Announcement",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.42),
		Size = UDim2.fromOffset(580, 330),
		BackgroundTransparency = 1,
		Visible = false,
		Parent = round,
	}, {
		kit.icon("Character", "CharacterBlind", {
			AnchorPoint = Vector2.new(0.5, 0),
			Position = UDim2.fromScale(0.5, 0),
			Size = UDim2.fromOffset(200, 200),
		}),
		label("Title", {
			AnchorPoint = Vector2.new(0.5, 0),
			Position = UDim2.new(0.5, 0, 0, 196),
			Size = UDim2.new(1, 0, 0, 62),
			Font = Enum.Font.LuckiestGuy,
			Text = "¡ERES EL CIEGO!",
			TextColor3 = kit.GOLD,
			StrokeThickness = 4,
		}),
		label("Subtitle", {
			AnchorPoint = Vector2.new(0.5, 0),
			Position = UDim2.new(0.5, 0, 0, 262),
			Size = UDim2.new(0.92, 0, 0, 54),
			TextWrapped = true,
			Text = "No ves nada: guíate por los sonidos.",
			MaxTextSize = 24,
		}),
	})
	round.Parent = StarterGui
end
-- Parche: el texto del modo (también en un RoundGui ya existente)
do
	local existing = StarterGui:FindFirstChild("RoundGui")
	local top = existing and existing:FindFirstChild("Top")
	if top and not top:FindFirstChild("Mode") then
		label("Mode", {
			AnchorPoint = Vector2.new(0.5, 0),
			Position = UDim2.new(0.5, 0, 0, 166),
			Size = UDim2.fromOffset(300, 22),
			Font = Enum.Font.LuckiestGuy,
			Text = "MODO: CLÁSICO",
			Visible = false,
			Parent = top,
		})
		if top:IsA("GuiObject") then
			top.Size = UDim2.fromOffset(330, 190)
		end
		table.insert(log, "PATCH   StarterGui.RoundGui.Top.Mode")
	end
end

--------------------------------------------------------------------------------
-- MenuGui: habilidades, armas, emotes, tienda (solo en el lobby), música y sonido
--------------------------------------------------------------------------------
local function menuButton(name: string, order: number, image: string, text: string, overlay: string?): Instance
	local children: { Instance } = {
		label("Label", {
			AnchorPoint = Vector2.new(0.5, 0),
			Position = UDim2.new(0.5, 0, 1, -10),
			Size = UDim2.new(1.5, 0, 0, 20),
			Text = text,
			ZIndex = 3,
		}),
	}
	if overlay then
		table.insert(children, kit.icon("Icon", overlay, {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.46),
			Size = UDim2.fromScale(0.66, 0.66),
			ZIndex = 2,
		}))
	end
	return make("ImageButton", {
		Name = name,
		LayoutOrder = order,
		Size = UDim2.fromOffset(66, 66),
		BackgroundTransparency = 1,
		Image = img(image),
		AutoButtonColor = false,
	}, children)
end

local menuGui = kit.screenGui("MenuGui", { DisplayOrder = 6 })
if menuGui then
	-- Abajo a la izquierda, debajo de las monedas y las victorias
	local menu = make("Frame", {
		Name = "Menu",
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 14, 1, -14),
		Size = UDim2.fromOffset(100, 400),
		BackgroundTransparency = 1,
		Parent = menuGui,
	}, { kit.list(Enum.FillDirection.Vertical, 20, Enum.HorizontalAlignment.Center, Enum.VerticalAlignment.Bottom) })
	menuButton("InventoryButton", 1, "ButtonAbilities", "Habilidades").Parent = menu
	menuButton("WeaponsButton", 2, "ButtonInventory", "Armas").Parent = menu
	menuButton("EmotesButton", 3, "CardPink", "Emotes", "IconEmote").Parent = menu
	menuButton("ShopButton", 4, "ButtonStore", "Tienda").Parent = menu
	local toggles = make("Frame", {
		Name = "Toggles",
		LayoutOrder = 5,
		Size = UDim2.fromOffset(100, 46),
		BackgroundTransparency = 1,
		Parent = menu,
	}, { kit.list(Enum.FillDirection.Horizontal, 8) })
	for order, info in { { "MusicButton", "IconMusicOn" }, { "SoundButton", "IconSoundOn" } } do
		make("ImageButton", {
			Name = info[1],
			LayoutOrder = order,
			Size = UDim2.fromOffset(46, 46),
			BackgroundTransparency = 1,
			Image = img("CardCream"),
			AutoButtonColor = false,
			Parent = toggles,
		}, {
			kit.icon("Icon", info[2], {
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(0.5, 0.5),
				Size = UDim2.fromScale(0.68, 0.68),
			}),
		})
	end
	menuGui.Parent = StarterGui
end

--------------------------------------------------------------------------------
-- InventoryGui: habilidades de superviviente y de ciego
--------------------------------------------------------------------------------
local function inventorySection(name: string, position: UDim2, title: string, icon: string, color: Color3): Instance
	local section = make("Frame", {
		Name = name,
		Position = position,
		Size = UDim2.fromScale(0.49, 1),
		BackgroundColor3 = Color3.new(1, 1, 1),
		BackgroundTransparency = 0.45,
	}, {
		corner(0.06),
		border(color, 2.5),
		make("Frame", {
			Name = "Header",
			Size = UDim2.fromScale(1, 0.17),
			BackgroundTransparency = 1,
		}, {
			kit.icon("Icon", icon, { Position = UDim2.fromScale(0.03, 0.1), Size = UDim2.fromScale(0.12, 0.8) }),
			label("Title", {
				Position = UDim2.fromScale(0.17, 0.12),
				Size = UDim2.fromScale(0.6, 0.76),
				Font = Enum.Font.LuckiestGuy,
				Text = title,
				TextColor3 = color,
				TextXAlignment = Enum.TextXAlignment.Left,
			}),
			label("Count", {
				Position = UDim2.fromScale(0.78, 0.15),
				Size = UDim2.fromScale(0.18, 0.7),
				Text = "2/2",
				TextColor3 = CREAM_TEXT,
				StrokeThickness = false,
			}),
		}),
		make("Frame", {
			Name = "Equipped",
			Position = UDim2.fromScale(0, 0.18),
			Size = UDim2.fromScale(1, 0.3),
			BackgroundTransparency = 1,
		}, { kit.list(Enum.FillDirection.Horizontal, 10) }),
		make("ScrollingFrame", {
			Name = "List",
			Position = UDim2.fromScale(0.03, 0.51),
			Size = UDim2.fromScale(0.94, 0.47),
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
			ScrollBarThickness = 6,
			ScrollBarImageColor3 = CREAM_TEXT,
			CanvasSize = UDim2.new(),
			AutomaticCanvasSize = Enum.AutomaticSize.Y,
			ScrollingDirection = Enum.ScrollingDirection.Y,
		}, {
			kit.grid(UDim2.fromOffset(62, 62), UDim2.fromOffset(8, 8)),
			make("UIPadding", { PaddingTop = UDim.new(0, 6), PaddingBottom = UDim.new(0, 6) }),
		}),
	})
	local equipped = section:FindFirstChild("Equipped")
	for index, key in { "Q", "R", "T" } do
		local slot = make("ImageButton", {
			Name = "Slot" .. index,
			LayoutOrder = index,
			Size = UDim2.fromScale(0.26, 0.92),
			BackgroundTransparency = 1,
			Image = img("CardCream"),
			AutoButtonColor = false,
			Parent = equipped,
		}, {
			aspect(1, Enum.DominantAxis.Height),
			kit.icon("Icon", nil, {
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(0.5, 0.5),
				Size = UDim2.fromScale(0.62, 0.62),
				ZIndex = 2,
			}),
			kit.keyBadge(key, 22),
			kit.icon("Lock", "IconLock", {
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(0.5, 0.5),
				Size = UDim2.fromScale(0.5, 0.5),
				Visible = false,
				ZIndex = 4,
			}),
		})
		kit.finishKey(slot:FindFirstChild("Key"))
	end
	return section
end

local inventory = kit.screenGui("InventoryGui", { DisplayOrder = 20 })
if inventory then
	local panel = kit.panel(inventory, "PanelAbilities", "HABILIDADES")
	local sections = make("Frame", {
		Name = "Sections",
		Position = UDim2.fromScale(0.05, 0.365),
		Size = UDim2.fromScale(0.9, 0.36),
		BackgroundTransparency = 1,
		Parent = panel,
	})
	inventorySection("Survivor", UDim2.fromScale(0, 0), "SUPERVIVIENTE", "IconSurvivorShoe", Color3.fromRGB(70, 170, 90)).Parent = sections
	inventorySection("Blind", UDim2.fromScale(0.51, 0), "CIEGO", "IconBlindfold", Color3.fromRGB(220, 70, 70)).Parent = sections

	-- Detalles en horizontal bajo las dos secciones
	make("Frame", {
		Name = "Details",
		Position = UDim2.fromScale(0.05, 0.735),
		Size = UDim2.fromScale(0.9, 0.12),
		BackgroundColor3 = Color3.new(1, 1, 1),
		BackgroundTransparency = 0.25,
		Visible = false,
		Parent = panel,
	}, {
		corner(0.15),
		border(CREAM_TEXT, 2),
		kit.icon("Icon", nil, { Position = UDim2.fromScale(0.01, 0.1), Size = UDim2.fromScale(0.09, 0.8) }),
		label("Name", {
			Position = UDim2.fromScale(0.11, 0.06),
			Size = UDim2.fromScale(0.3, 0.38),
			Font = Enum.Font.LuckiestGuy,
			TextColor3 = CREAM_TEXT,
			TextXAlignment = Enum.TextXAlignment.Left,
			StrokeThickness = false,
		}),
		label("Rarity", {
			Position = UDim2.fromScale(0.42, 0.1),
			Size = UDim2.fromScale(0.18, 0.3),
			TextXAlignment = Enum.TextXAlignment.Left,
			StrokeThickness = 1,
		}),
		label("Stats", {
			Position = UDim2.fromScale(0.6, 0.1),
			Size = UDim2.fromScale(0.15, 0.3),
			TextColor3 = kit.MUTED_TEXT,
			TextXAlignment = Enum.TextXAlignment.Left,
			StrokeThickness = false,
		}),
		label("Description", {
			Position = UDim2.fromScale(0.11, 0.46),
			Size = UDim2.fromScale(0.64, 0.5),
			TextColor3 = Color3.fromRGB(45, 50, 80),
			TextWrapped = true,
			TextXAlignment = Enum.TextXAlignment.Left,
			TextYAlignment = Enum.TextYAlignment.Top,
			StrokeThickness = false,
			MaxTextSize = 16,
		}),
		kit.stripButton("Equip", "ButtonConfirm", nil, "EQUIPAR", {
			LabelLeft = 0.3,
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.fromScale(0.985, 0.5),
			Size = UDim2.fromScale(0.22, 0.8),
		}),
	})
	kit.notice(panel, UDim2.fromScale(0.05, 0.86), UDim2.fromScale(0.9, 0.04))

	local templates = make("Folder", { Name = "Templates", Parent = inventory })
	kit.itemCard("AbilityCard").Parent = templates
	inventory.Parent = StarterGui
end

--------------------------------------------------------------------------------
-- SoundIndicatorGui: plantillas de los indicadores de sonido
--------------------------------------------------------------------------------
local indicators = kit.screenGui("SoundIndicatorGui", { DisplayOrder = 15, IgnoreGuiInset = true })
if indicators then
	make("Frame", { Name = "Container", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Parent = indicators })
	local templates = make("Folder", { Name = "Templates", Parent = indicators })
	make("Frame", {
		Name = "Indicator",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Size = UDim2.fromOffset(46, 46),
		BackgroundTransparency = 1,
		Visible = false,
		Parent = templates,
	}, {
		kit.icon("Arrow", "IconArrow", { Size = UDim2.fromScale(1, 1) }),
	})
	make("Frame", {
		Name = "Label",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Size = UDim2.fromOffset(130, 30),
		BackgroundTransparency = 1,
		Visible = false,
		Parent = templates,
	}, {
		kit.icon("Icon", nil, {
			AnchorPoint = Vector2.new(0, 0.5),
			Position = UDim2.fromScale(0, 0.5),
			Size = UDim2.fromOffset(28, 28),
		}),
		label("Text", {
			Position = UDim2.fromOffset(32, 0),
			Size = UDim2.new(1, -32, 1, 0),
			TextScaled = false,
			TextSize = 18,
			TextXAlignment = Enum.TextXAlignment.Left,
		}),
	})
	indicators.Parent = StarterGui
end

--------------------------------------------------------------------------------
-- PlayerListGui: lista de jugadores por equipos con victorias
--------------------------------------------------------------------------------
local function winsBadge(): Instance
	return make("Frame", {
		Name = "Wins",
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -36, 0.5, 0),
		Size = UDim2.fromOffset(44, 20),
		BackgroundTransparency = 1,
	}, {
		kit.icon("Icon", "IconTrophy", { Size = UDim2.fromOffset(18, 18), Position = UDim2.fromOffset(0, 1) }),
		label("Amount", {
			Position = UDim2.fromOffset(20, 0),
			Size = UDim2.new(1, -20, 1, 0),
			TextScaled = false,
			TextSize = 14,
			Text = "0",
			TextColor3 = kit.GOLD,
			TextXAlignment = Enum.TextXAlignment.Left,
			StrokeThickness = 1,
		}),
	})
end

local list = kit.screenGui("PlayerListGui", { DisplayOrder = 8 })
if list then
	make("Frame", {
		Name = "Container",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -12, 0, 12),
		Size = UDim2.fromOffset(260, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundColor3 = Color3.fromRGB(24, 28, 58),
		BackgroundTransparency = 0.15,
		Parent = list,
	}, {
		corner(0.06),
		border(Color3.fromRGB(70, 80, 140), 2),
		kit.padding(8),
		make("UIListLayout", { Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder }),
	})
	local templates = make("Folder", { Name = "Templates", Parent = list })
	make("Frame", {
		Name = "Section",
		Size = UDim2.fromScale(1, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
		Visible = false,
		Parent = templates,
	}, {
		make("UIListLayout", { Padding = UDim.new(0, 3), SortOrder = Enum.SortOrder.LayoutOrder }),
		make("Frame", {
			Name = "Header",
			LayoutOrder = 1,
			Size = UDim2.new(1, 0, 0, 22),
			BackgroundTransparency = 1,
		}, {
			kit.icon("Icon", nil, { Size = UDim2.fromOffset(22, 22) }),
			label("Title", {
				Position = UDim2.fromOffset(28, 0),
				Size = UDim2.new(1, -60, 1, 0),
				Font = Enum.Font.LuckiestGuy,
				TextScaled = false,
				TextSize = 17,
				TextXAlignment = Enum.TextXAlignment.Left,
			}),
			label("Count", {
				AnchorPoint = Vector2.new(1, 0),
				Position = UDim2.fromScale(1, 0),
				Size = UDim2.new(0, 30, 1, 0),
				TextScaled = false,
				TextSize = 15,
				TextXAlignment = Enum.TextXAlignment.Right,
				TextTransparency = 0.2,
			}),
		}),
		make("Frame", {
			Name = "List",
			LayoutOrder = 2,
			Size = UDim2.fromScale(1, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			BackgroundTransparency = 1,
		}, { make("UIListLayout", { Padding = UDim.new(0, 2), SortOrder = Enum.SortOrder.LayoutOrder }) }),
	})
	make("Frame", {
		Name = "PlayerRow",
		Size = UDim2.new(1, 0, 0, 28),
		BackgroundColor3 = Color3.new(1, 1, 1),
		BackgroundTransparency = 0.92,
		Visible = false,
		Parent = templates,
	}, {
		corner(0.25),
		make("ImageLabel", {
			Name = "Avatar",
			Position = UDim2.fromOffset(3, 3),
			Size = UDim2.fromOffset(22, 22),
			BackgroundColor3 = Color3.fromRGB(60, 66, 100),
		}, { corner(1) }),
		label("PlayerName", {
			Position = UDim2.fromOffset(32, 0),
			Size = UDim2.new(1, -116, 1, 0),
			TextScaled = false,
			TextSize = 15,
			TextXAlignment = Enum.TextXAlignment.Left,
			TextTruncate = Enum.TextTruncate.AtEnd,
			StrokeThickness = 1,
		}),
		winsBadge(),
		label("Tag", {
			AnchorPoint = Vector2.new(1, 0),
			Position = UDim2.new(1, -6, 0, 0),
			Size = UDim2.new(0, 30, 1, 0),
			TextScaled = false,
			TextSize = 13,
			TextColor3 = kit.GOLD,
			TextXAlignment = Enum.TextXAlignment.Right,
			StrokeThickness = 1,
		}),
	})
	list.Parent = StarterGui
end
-- Parche: victorias en una lista ya existente
do
	local existing = StarterGui:FindFirstChild("PlayerListGui")
	local templates = existing and existing:FindFirstChild("Templates")
	local row = templates and templates:FindFirstChild("PlayerRow")
	if row and not row:FindFirstChild("Wins") then
		winsBadge().Parent = row
		local name = row:FindFirstChild("PlayerName")
		if name and name:IsA("GuiObject") then
			name.Size = UDim2.new(1, -116, 1, 0)
		end
		table.insert(log, "PATCH   StarterGui.PlayerListGui.Templates.PlayerRow.Wins")
	end
end

--------------------------------------------------------------------------------
-- UiEffectsGui y punto central
--------------------------------------------------------------------------------
local effects = kit.screenGui("UiEffectsGui", { DisplayOrder = 50, IgnoreGuiInset = true })
if effects then
	make("Frame", { Name = "Overlay", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Active = false, Parent = effects })
	effects.Parent = StarterGui
end

local crosshair = kit.screenGui("CustomMovementCrosshair", {
	DisplayOrder = 10,
	IgnoreGuiInset = true,
	ScreenInsets = Enum.ScreenInsets.None,
})
if crosshair then
	make("Frame", {
		Name = "Dot",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(6, 6),
		BackgroundColor3 = Color3.new(1, 1, 1),
		BackgroundTransparency = 0.05,
		BorderSizePixel = 0,
		Active = false,
		Interactable = false,
		Parent = crosshair,
	}, {
		corner(0.5),
		make("UIStroke", { Color = Color3.new(0, 0, 0), Thickness = 1, Transparency = 0.45, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }),
		make("UIScale", { Scale = 1 }),
	})
	crosshair.Parent = StarterGui
end

--------------------------------------------------------------------------------
-- SoundGroups
--------------------------------------------------------------------------------
for name, volume in { Music = 0.5, Ambience = 0.6, SFX = 0.8, UI = 0.7 } do
	if not SoundService:FindFirstChild(name) then
		make("SoundGroup", { Name = name, Volume = volume, Parent = SoundService })
		table.insert(log, "CREATED SoundService." .. name)
	end
end

--------------------------------------------------------------------------------
-- VFX: ReplicatedStorage > Assets > VFX > Gameplay
--------------------------------------------------------------------------------
local function sequence(points): NumberSequence
	local keypoints = {}
	for _, point in points do
		table.insert(keypoints, NumberSequenceKeypoint.new(point[1], point[2]))
	end
	return NumberSequence.new(keypoints)
end

local assets = ReplicatedStorage:FindFirstChild("Assets") or make("Folder", { Name = "Assets", Parent = ReplicatedStorage })
local vfxFolder = assets:FindFirstChild("VFX") or make("Folder", { Name = "VFX", Parent = assets })
local gameplay = vfxFolder:FindFirstChild("Gameplay")
if gameplay and REBUILD.VFX then
	gameplay:Destroy()
	gameplay = nil
end
if not gameplay and presets then
	gameplay = make("Folder", { Name = "Gameplay" })
	local count = 0
	for _, preset in presets.presets do
		if preset.target ~= "gameplay" then
			continue
		end
		local part = make("Part", {
			Name = preset.id,
			Size = Vector3.new(0.2, 0.2, 0.2),
			Anchored = true,
			CanCollide = false,
			CanQuery = false,
			CanTouch = false,
			CastShadow = false,
			Transparency = 1,
		})
		part:SetAttribute("Title", preset.title)
		local cleanup = 0
		for index, layer in preset.layers do
			local attachment = make("Attachment", {
				Name = "Layer" .. index,
				Position = Vector3.new(layer.offset[1], layer.offset[2], layer.offset[3]),
				Parent = part,
			})
			local first = if layer.color == "secondary" then (preset.secondary or "#FFF3D9") else preset.primary
			local streak = layer.texture == "speed" or layer.texture == "streak"
			local emitter = make("ParticleEmitter", {
				Name = layer.texture,
				Enabled = false,
				Rate = 0,
				Texture = "rbxassetid://" .. tostring(kit.vfxTexture(layer.texture)),
				Lifetime = NumberRange.new(layer.life[1], layer.life[2]),
				Speed = NumberRange.new(layer.speed[1], layer.speed[2]),
				Rotation = NumberRange.new(layer.rotation[1], layer.rotation[2]),
				RotSpeed = NumberRange.new(layer.rotSpeed[1], layer.rotSpeed[2]),
				SpreadAngle = Vector2.new(layer.spread, layer.spread),
				Acceleration = Vector3.new(layer.acceleration[1], layer.acceleration[2], layer.acceleration[3]),
				EmissionDirection = Enum.NormalId.Top,
				-- Las líneas de velocidad se alinean con su movimiento
				Orientation = if streak then Enum.ParticleOrientation.VelocityParallel else Enum.ParticleOrientation.FacingCamera,
				Size = sequence(layer.size),
				Transparency = sequence(layer.transparency),
				Color = if layer.bakedColor
					then ColorSequence.new(Color3.new(1, 1, 1))
					else ColorSequence.new(Color3.fromHex(first), Color3.fromHex(preset.secondary or "#FFF3D9")),
				Drag = layer.drag,
				LightEmission = layer.light,
				LightInfluence = 0,
				Parent = attachment,
			})
			emitter:SetAttribute("EmitCount", layer.count)
			emitter:SetAttribute("EmitDelay", layer.delay)
			cleanup = math.max(cleanup, layer.delay + layer.life[2])
		end
		part:SetAttribute("CleanupAfter", cleanup + 0.15)
		part.Parent = gameplay
		count += 1
	end
	gameplay.Parent = vfxFolder
	table.insert(log, ("CREATED ReplicatedStorage.Assets.VFX.Gameplay (%d efectos)"):format(count))
end

return "ok"
