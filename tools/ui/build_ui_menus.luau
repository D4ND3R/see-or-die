--[[
	build_ui_menus.luau
	Se ejecuta a través de tools/ui/run.luau (recibe { Kit = kit }). Crea como instancias
	editables:

	  ReplicatedFirst > LoadingGui   pantalla de carga al entrar (precarga de assets)
	  StarterGui      > MainMenuGui  pantalla principal: JUGAR, CRÉDITOS, AJUSTES
	                  > CreditsGui   créditos (se rellenan con SettingsConfig/CreditsConfig)
	                  > SettingsGui  ajustes (filas creadas desde SettingsConfig)
	                  > MatchLoadingGui  carga al empezar la partida (todos congelados)
	                  > SpectateGui  barra para espectear desde el lobby

	Lo que ya existe no se toca salvo que esté en la lista de regenerar.
]]

local args = ...
local kit = args.Kit
local make, label, img = kit.make, kit.label, kit.img
local corner, border, aspect = kit.corner, kit.border, kit.aspect
local DARK, CREAM_TEXT = kit.DARK, kit.CREAM_TEXT

local StarterGui = game:GetService("StarterGui")
local ReplicatedFirst = game:GetService("ReplicatedFirst")

local GAME_TITLE = "SEE OR DIE"

-- Fondo a pantalla completa: azul marino con rayas y un degradado
local function backdrop(parent: Instance, transparency: number?): Instance
	return make("Frame", {
		Name = "Background",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Color3.new(1, 1, 1),
		BackgroundTransparency = transparency or 0,
		ZIndex = 0,
		Parent = parent,
	}, {
		kit.gradient(Color3.fromRGB(58, 66, 140), Color3.fromRGB(20, 22, 52)),
		make("ImageLabel", {
			Name = "Stripes",
			Size = UDim2.fromScale(1, 1),
			BackgroundTransparency = 1,
			Image = img("PanelStripes"),
			ImageTransparency = 0.95,
			ScaleType = Enum.ScaleType.Tile,
			TileSize = UDim2.fromOffset(110, 110),
			ZIndex = 0,
		}),
	})
end

-- Barra de progreso redondeada (Fill con degradado dorado y Percent)
local function progressBar(parent: Instance, position: UDim2, size: UDim2): Instance
	return make("Frame", {
		Name = "Bar",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = position,
		Size = size,
		BackgroundColor3 = DARK,
		Parent = parent,
	}, {
		corner(1),
		border(kit.CREAM, 4),
		make("Frame", {
			Name = "Fill",
			Size = UDim2.fromScale(0, 1),
			BackgroundColor3 = Color3.new(1, 1, 1),
			BorderSizePixel = 0,
		}, {
			corner(1),
			kit.gradient(Color3.fromRGB(255, 236, 120), Color3.fromRGB(255, 150, 30)),
		}),
		label("Percent", {
			Size = UDim2.fromScale(1, 1),
			Font = Enum.Font.LuckiestGuy,
			Text = "0%",
			StrokeThickness = 2,
			ZIndex = 3,
		}),
	})
end

local function gameTitle(parent: Instance, position: UDim2, size: UDim2, anchor: Vector2?): Instance
	local title = label("Title", {
		AnchorPoint = anchor or Vector2.new(0.5, 0.5),
		Position = position,
		Size = size,
		Font = Enum.Font.LuckiestGuy,
		Text = GAME_TITLE,
		TextColor3 = kit.GOLD,
		StrokeThickness = 5,
		Parent = parent,
	})
	-- La marca del juego es fija, incluso si el place de pruebas sigue llamándose "Test".
	title:SetAttribute("UseExperienceName", false)
	kit.gradient(Color3.fromRGB(255, 244, 150), Color3.fromRGB(255, 170, 40)).Parent = title
	return title
end

--------------------------------------------------------------------------------
-- ReplicatedFirst > LoadingGui
--------------------------------------------------------------------------------
local loading = kit.screenGuiIn(ReplicatedFirst, "LoadingGui", { DisplayOrder = 1000, IgnoreGuiInset = true })
if loading then
	backdrop(loading)
	gameTitle(loading, UDim2.fromScale(0.5, 0.3), UDim2.fromScale(0.7, 0.16))
	kit.icon("Blind", "CharacterBlind", {
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.fromScale(0.02, 1),
		Size = UDim2.fromScale(0.3, 0.55),
		ZIndex = 1,
	}).Parent = loading
	kit.icon("Survivor", "CharacterSurvivor", {
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.fromScale(0.98, 1),
		Size = UDim2.fromScale(0.3, 0.55),
		ZIndex = 1,
	}).Parent = loading
	progressBar(loading, UDim2.fromScale(0.5, 0.62), UDim2.fromScale(0.42, 0.055))
	label("Status", {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromScale(0.5, 0.67),
		Size = UDim2.fromScale(0.5, 0.04),
		Text = "Loading…",
		StrokeThickness = 2,
		Parent = loading,
	})
	label("Tip", {
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.fromScale(0.5, 0.95),
		Size = UDim2.fromScale(0.5, 0.04),
		Text = "",
		TextColor3 = Color3.fromRGB(200, 210, 255),
		StrokeThickness = 2,
		Parent = loading,
	})
	loading.Parent = ReplicatedFirst
end

--------------------------------------------------------------------------------
-- MainMenuGui: pantalla principal
--------------------------------------------------------------------------------
local mainMenu = kit.screenGui("MainMenuGui", { DisplayOrder = 900, IgnoreGuiInset = true, Enabled = false })
if mainMenu then
	-- Oscurece la izquierda (los botones) y deja ver el lobby a la derecha
	make("Frame", {
		Name = "Shade",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Color3.fromRGB(16, 18, 44),
		ZIndex = 0,
		Parent = mainMenu,
	}, {
		make("UIGradient", {
			Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 0.05),
				NumberSequenceKeypoint.new(0.45, 0.35),
				NumberSequenceKeypoint.new(1, 0.85),
			}),
		}),
	})
	make("ImageLabel", {
		Name = "Stripes",
		Size = UDim2.fromScale(0.5, 1),
		BackgroundTransparency = 1,
		Image = img("PanelStripes"),
		ImageTransparency = 0.96,
		ScaleType = Enum.ScaleType.Tile,
		TileSize = UDim2.fromOffset(110, 110),
		ZIndex = 0,
		Parent = mainMenu,
	})
	local left = make("Frame", {
		Name = "Left",
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.fromScale(0.06, 0.5),
		Size = UDim2.fromScale(0.36, 0.86),
		BackgroundTransparency = 1,
		Parent = mainMenu,
	}, { make("UISizeConstraint", { MaxSize = Vector2.new(560, 900) }) })
	gameTitle(left, UDim2.fromScale(0, 0.04), UDim2.fromScale(1, 0.18), Vector2.new(0, 0))
	label("Subtitle", {
		Position = UDim2.fromScale(0, 0.22),
		Size = UDim2.fromScale(1, 0.05),
		Text = "Hide. Listen. Survive.",
		TextColor3 = Color3.fromRGB(205, 215, 255),
		StrokeThickness = 2,
		Parent = left,
	})
	local buttons = make("Frame", {
		Name = "Buttons",
		Position = UDim2.fromScale(0, 0.36),
		Size = UDim2.fromScale(0.9, 0.5),
		BackgroundTransparency = 1,
		Parent = left,
	}, { kit.list(Enum.FillDirection.Vertical, 16, Enum.HorizontalAlignment.Left, Enum.VerticalAlignment.Top) })
	kit.colorButton("Play", "Green", "PLAY", "IconSkip", { LayoutOrder = 1, Size = UDim2.fromScale(1, 0.3), Parent = buttons })
	kit.colorButton("Settings", "Slate", "SETTINGS", "IconSettings", { LayoutOrder = 2, Size = UDim2.fromScale(0.82, 0.2), Parent = buttons })
	kit.colorButton("Credits", "Pink", "CREDITS", "IconStar", { LayoutOrder = 3, Size = UDim2.fromScale(0.82, 0.2), Parent = buttons })
	label("Version", {
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.fromScale(0, 1),
		Size = UDim2.fromScale(1, 0.035),
		Text = "",
		TextColor3 = Color3.fromRGB(170, 180, 225),
		TextXAlignment = Enum.TextXAlignment.Left,
		StrokeThickness = 1.5,
		Parent = left,
	})
	label("Players", {
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.fromScale(0, 0.955),
		Size = UDim2.fromScale(1, 0.035),
		Text = "",
		TextColor3 = Color3.fromRGB(170, 255, 180),
		TextXAlignment = Enum.TextXAlignment.Left,
		StrokeThickness = 1.5,
		Parent = left,
	})
	kit.icon("Blind", "CharacterBlind", {
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.fromScale(0.8, 1.02),
		Size = UDim2.fromScale(0.3, 0.62),
		ZIndex = 1,
	}).Parent = mainMenu
	kit.icon("Survivor", "CharacterSurvivor", {
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.fromScale(1, 1.02),
		Size = UDim2.fromScale(0.27, 0.56),
		ZIndex = 1,
	}).Parent = mainMenu
	mainMenu.Parent = StarterGui
end

--------------------------------------------------------------------------------
-- CreditsGui
--------------------------------------------------------------------------------
local credits = kit.screenGui("CreditsGui", { DisplayOrder = 950 })
if credits then
	local panel = kit.menuPanel(credits, kit.crumb("MENU", "CREDITS"))
	kit.lightBox("ListBack", UDim2.fromScale(0.025, 0.15), UDim2.fromScale(0.95, 0.82), panel)
	make("ScrollingFrame", {
		Name = "List",
		Position = UDim2.fromScale(0.035, 0.16),
		Size = UDim2.fromScale(0.93, 0.8),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollBarThickness = 6,
		ScrollBarImageColor3 = CREAM_TEXT,
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		ScrollingDirection = Enum.ScrollingDirection.Y,
		Parent = panel,
	}, {
		kit.list(Enum.FillDirection.Vertical, 6, Enum.HorizontalAlignment.Center, Enum.VerticalAlignment.Top),
		make("UIPadding", { PaddingTop = UDim.new(0, 10), PaddingBottom = UDim.new(0, 14), PaddingRight = UDim.new(0, 10) }),
	})
	local templates = make("Folder", { Name = "Templates", Parent = credits })
	label("Section", {
		Size = UDim2.new(0.96, 0, 0, 40),
		Font = Enum.Font.LuckiestGuy,
		Text = "SECTION",
		TextColor3 = Color3.fromRGB(255, 150, 40),
		StrokeThickness = 2.5,
		Visible = false,
		Parent = templates,
	})
	make("Frame", {
		Name = "Row",
		Size = UDim2.new(0.96, 0, 0, 34),
		BackgroundColor3 = Color3.new(1, 1, 1),
		BackgroundTransparency = 0.45,
		Visible = false,
		Parent = templates,
	}, {
		corner(0.3),
		label("Role", {
			Position = UDim2.fromScale(0.03, 0.12),
			Size = UDim2.fromScale(0.45, 0.76),
			Text = "Role",
			TextColor3 = kit.MUTED_TEXT,
			TextXAlignment = Enum.TextXAlignment.Left,
			StrokeThickness = false,
		}),
		label("Name", {
			AnchorPoint = Vector2.new(1, 0),
			Position = UDim2.fromScale(0.97, 0.1),
			Size = UDim2.fromScale(0.5, 0.8),
			Font = Enum.Font.LuckiestGuy,
			Text = "Name",
			TextColor3 = DARK,
			TextXAlignment = Enum.TextXAlignment.Right,
			StrokeThickness = false,
		}),
	})
	credits.Parent = StarterGui
end

--------------------------------------------------------------------------------
-- SettingsGui
--------------------------------------------------------------------------------
local settings = kit.screenGui("SettingsGui", { DisplayOrder = 950 })
if settings then
	local panel = kit.menuPanel(settings, kit.crumb("MENU", "SETTINGS"))
	kit.lightBox("ListBack", UDim2.fromScale(0.025, 0.15), UDim2.fromScale(0.95, 0.69), panel)
	make("ScrollingFrame", {
		Name = "List",
		Position = UDim2.fromScale(0.035, 0.16),
		Size = UDim2.fromScale(0.93, 0.67),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollBarThickness = 6,
		ScrollBarImageColor3 = CREAM_TEXT,
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		ScrollingDirection = Enum.ScrollingDirection.Y,
		Parent = panel,
	}, {
		kit.list(Enum.FillDirection.Vertical, 8, Enum.HorizontalAlignment.Center, Enum.VerticalAlignment.Top),
		make("UIPadding", { PaddingTop = UDim.new(0, 10), PaddingBottom = UDim.new(0, 14), PaddingRight = UDim.new(0, 10) }),
	})
	kit.colorButton("Reset", "Red", "RESET", "IconCancel", {
		Position = UDim2.fromScale(0.025, 0.86),
		Size = UDim2.fromScale(0.3, 0.11),
		Parent = panel,
	})
	kit.colorButton("Done", "Green", "DONE", "IconCheck", {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.fromScale(0.975, 0.86),
		Size = UDim2.fromScale(0.3, 0.11),
		Parent = panel,
	})
	label("Saved", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.915),
		Size = UDim2.fromScale(0.3, 0.05),
		Text = "Saves automatically",
		TextColor3 = kit.MUTED_ON_DARK,
		StrokeThickness = 1.5,
		Parent = panel,
	})

	local templates = make("Folder", { Name = "Templates", Parent = settings })
	label("Section", {
		Size = UDim2.new(0.97, 0, 0, 38),
		Font = Enum.Font.LuckiestGuy,
		Text = "SECTION",
		TextColor3 = Color3.fromRGB(255, 150, 40),
		TextXAlignment = Enum.TextXAlignment.Left,
		StrokeThickness = 2.5,
		Visible = false,
		Parent = templates,
	})
	local function row(name: string): Instance
		return make("Frame", {
			Name = name,
			Size = UDim2.new(0.97, 0, 0, 74),
			BackgroundColor3 = Color3.new(1, 1, 1),
			BackgroundTransparency = 0.35,
			Visible = false,
			Parent = templates,
		}, {
			corner(0, 12),
			border(Color3.fromRGB(230, 170, 120), 2),
			kit.icon("Icon", "IconSettings", {
				AnchorPoint = Vector2.new(0, 0.5),
				Position = UDim2.fromScale(0.015, 0.5),
				Size = UDim2.fromOffset(52, 52),
			}),
			label("Name", {
				Position = UDim2.new(0, 72, 0.1, 0),
				Size = UDim2.new(0.42, 0, 0.44, 0),
				Font = Enum.Font.LuckiestGuy,
				Text = "Setting",
				TextColor3 = DARK,
				TextXAlignment = Enum.TextXAlignment.Left,
				StrokeThickness = false,
			}),
			label("Description", {
				Position = UDim2.new(0, 72, 0.56, 0),
				Size = UDim2.new(0.5, 0, 0.32, 0),
				Text = "What it does",
				TextColor3 = kit.MUTED_TEXT,
				TextXAlignment = Enum.TextXAlignment.Left,
				StrokeThickness = false,
			}),
		})
	end
	local slider = row("SliderRow")
	make("Frame", {
		Name = "Slider",
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.fromScale(0.985, 0.5),
		Size = UDim2.fromScale(0.4, 0.62),
		BackgroundTransparency = 1,
		Parent = slider,
	}, {
		kit.colorButton("Minus", "Slate", "-", nil, {
			AnchorPoint = Vector2.new(0, 0.5),
			Position = UDim2.fromScale(0, 0.5),
			Size = UDim2.fromScale(0.12, 0.8),
		}),
		make("ImageButton", {
			Name = "Track",
			AnchorPoint = Vector2.new(0, 0.5),
			Position = UDim2.fromScale(0.15, 0.5),
			Size = UDim2.fromScale(0.5, 0.28),
			BackgroundColor3 = DARK,
			Image = "",
			AutoButtonColor = false,
		}, {
			corner(1),
			make("Frame", {
				Name = "Fill",
				Size = UDim2.fromScale(0.5, 1),
				BackgroundColor3 = Color3.new(1, 1, 1),
				BorderSizePixel = 0,
			}, { corner(1), kit.gradient(Color3.fromRGB(140, 245, 120), Color3.fromRGB(30, 176, 74)) }),
			make("Frame", {
				Name = "Knob",
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(0.5, 0.5),
				Size = UDim2.fromScale(2.2, 2.2),
				BackgroundColor3 = Color3.new(1, 1, 1),
				ZIndex = 3,
			}, { aspect(1, Enum.DominantAxis.Height), corner(1), border(DARK, 3) }),
		}),
		kit.colorButton("Plus", "Slate", "+", nil, {
			AnchorPoint = Vector2.new(0, 0.5),
			Position = UDim2.fromScale(0.68, 0.5),
			Size = UDim2.fromScale(0.12, 0.8),
		}),
		label("Value", {
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.fromScale(1, 0.5),
			Size = UDim2.fromScale(0.18, 0.7),
			Font = Enum.Font.LuckiestGuy,
			Text = "100%",
			TextColor3 = DARK,
			StrokeThickness = false,
		}),
	})
	local toggle = row("ToggleRow")
	make("ImageButton", {
		Name = "Switch",
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.fromScale(0.985, 0.5),
		Size = UDim2.fromScale(0.16, 0.56),
		BackgroundColor3 = Color3.fromRGB(30, 176, 74),
		Image = "",
		AutoButtonColor = false,
		Parent = toggle,
	}, {
		corner(1),
		border(DARK, 3),
		make("Frame", {
			Name = "Knob",
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.78, 0.5),
			Size = UDim2.fromScale(0.8, 0.8),
			BackgroundColor3 = Color3.new(1, 1, 1),
			ZIndex = 3,
		}, { aspect(1, Enum.DominantAxis.Height), corner(1) }),
		label("Label", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.36, 0.5),
			Size = UDim2.fromScale(0.5, 0.6),
			Font = Enum.Font.LuckiestGuy,
			Text = "YES",
			StrokeThickness = 2,
			ZIndex = 2,
		}),
	})
	settings.Parent = StarterGui
end

--------------------------------------------------------------------------------
-- MatchLoadingGui: al empezar la partida, hasta que todos tienen el mapa cargado
--------------------------------------------------------------------------------
local matchLoading = kit.screenGui("MatchLoadingGui", { DisplayOrder = 800, IgnoreGuiInset = true, Enabled = false })
if matchLoading then
	backdrop(matchLoading)
	kit.icon("ModeIcon", "IconBlindfold", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.24),
		Size = UDim2.fromScale(0.12, 0.16),
		ZIndex = 2,
	}).Parent = matchLoading
	label("Mode", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.39),
		Size = UDim2.fromScale(0.7, 0.1),
		Font = Enum.Font.LuckiestGuy,
		Text = "CLASSIC",
		TextColor3 = kit.GOLD,
		StrokeThickness = 4,
		ZIndex = 2,
		Parent = matchLoading,
	})
	label("Map", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.47),
		Size = UDim2.fromScale(0.6, 0.05),
		Text = "Map: —",
		StrokeThickness = 2,
		ZIndex = 2,
		Parent = matchLoading,
	})
	label("Role", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.54),
		Size = UDim2.fromScale(0.7, 0.055),
		Font = Enum.Font.LuckiestGuy,
		Text = "",
		StrokeThickness = 3,
		ZIndex = 2,
		Parent = matchLoading,
	})
	progressBar(matchLoading, UDim2.fromScale(0.5, 0.66), UDim2.fromScale(0.4, 0.05))
	label("Status", {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromScale(0.5, 0.7),
		Size = UDim2.fromScale(0.6, 0.04),
		Text = "Loading the map…",
		StrokeThickness = 2,
		ZIndex = 2,
		Parent = matchLoading,
	})
	label("Tip", {
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.fromScale(0.5, 0.94),
		Size = UDim2.fromScale(0.6, 0.04),
		Text = "",
		TextColor3 = Color3.fromRGB(200, 210, 255),
		StrokeThickness = 2,
		ZIndex = 2,
		Parent = matchLoading,
	})
	matchLoading.Parent = StarterGui
end

--------------------------------------------------------------------------------
-- SpectateGui: espectear desde el lobby
--------------------------------------------------------------------------------
local spectate = kit.screenGui("SpectateGui", { DisplayOrder = 7, Enabled = false })
if spectate then
	label("Banner", {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 200),
		Size = UDim2.fromOffset(360, 36),
		Font = Enum.Font.LuckiestGuy,
		Text = "SPECTATING",
		TextColor3 = kit.GOLD,
		StrokeThickness = 3,
		Parent = spectate,
	})
	local bar = make("Frame", {
		Name = "Bar",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -30),
		Size = UDim2.fromOffset(520, 96),
		BackgroundColor3 = kit.PANEL,
		Parent = spectate,
	}, {
		corner(0, 16),
		border(kit.CREAM, 4),
		make("ImageLabel", {
			Name = "Stripes",
			Size = UDim2.fromScale(1, 1),
			BackgroundTransparency = 1,
			Image = img("PanelStripes"),
			ImageTransparency = 0.95,
			ScaleType = Enum.ScaleType.Tile,
			TileSize = UDim2.fromOffset(70, 70),
			ZIndex = 0,
		}, { corner(0, 16) }),
		make("ImageButton", {
			Name = "Prev",
			AnchorPoint = Vector2.new(0, 0.5),
			Position = UDim2.new(0, 12, 0.5, 0),
			Size = UDim2.fromOffset(64, 64),
			BackgroundTransparency = 1,
			Image = img("ButtonBack"),
			AutoButtonColor = false,
		}),
		make("ImageButton", {
			Name = "Next",
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.new(1, -12, 0.5, 0),
			Size = UDim2.fromOffset(64, 64),
			BackgroundTransparency = 1,
			Image = img("ButtonBack"),
			Rotation = 180,
			AutoButtonColor = false,
		}),
		label("Name", {
			AnchorPoint = Vector2.new(0.5, 0),
			Position = UDim2.fromScale(0.5, 0.1),
			Size = UDim2.new(1, -170, 0.44, 0),
			Font = Enum.Font.LuckiestGuy,
			Text = "Player",
			StrokeThickness = 2.5,
		}),
		label("Role", {
			AnchorPoint = Vector2.new(0.5, 0),
			Position = UDim2.fromScale(0.5, 0.56),
			Size = UDim2.new(1, -170, 0.3, 0),
			Text = "Survivor",
			TextColor3 = Color3.fromRGB(150, 255, 160),
			StrokeThickness = 2,
		}),
	})
	kit.colorButton("Exit", "Red", "EXIT", "IconCancel", {
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 0, -10),
		Size = UDim2.fromOffset(180, 46),
		Parent = bar,
	})
	spectate.Parent = StarterGui
end

return "ok"
