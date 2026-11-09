--[[
	build_ui.luau
	Se ejecuta en Roblox Studio (execute_luau del MCP o la Command Bar, modo Edit) con
	tools/studio_sync_server.py en marcha. Crea como INSTANCIAS editables:

	  StarterGui      HudGui, RoundGui, MenuGui, InventoryGui, SoundIndicatorGui,
	                  PlayerListGui, UiEffectsGui, CustomMovementCrosshair
	  SoundService    SoundGroups Music, Ambience, SFX, UI
	  ReplicatedStorage > Assets > VFX > Gameplay   35 efectos de partículas (pack ECHO)
	  ServerStorage > Weapons   icono (TextureId) de cada arma

	Lo que ya existe NO se toca (para no perder cambios hechos en Studio), salvo lo que
	pongas en REBUILD. Las imágenes salen de assets/asset-ids.json y los VFX de
	tools/assets/vfx-presets.json.
]]

local REBUILD: { [string]: boolean } = {
	-- HudGui = true,  -- descomenta para regenerar ese elemento desde cero
}

local HttpService = game:GetService("HttpService")
local StarterGui = game:GetService("StarterGui")
local SoundService = game:GetService("SoundService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local BASE = "http://127.0.0.1:34873/"

local previousHttp = HttpService.HttpEnabled
HttpService.HttpEnabled = true
local okFetch, idsOrError, presetsOrError = pcall(function()
	local ids = HttpService:JSONDecode(HttpService:GetAsync(BASE .. "assets/asset-ids.json", true))
	local presets = HttpService:JSONDecode(HttpService:GetAsync(BASE .. "tools/assets/vfx-presets.json", true))
	return ids, presets
end)
HttpService.HttpEnabled = previousHttp
if not okFetch then
	return "ERROR al leer los JSON: " .. tostring(idsOrError)
end
local ids = idsOrError
local presets = presetsOrError

local function img(name: string): string
	local id = ids.images[name]
	assert(id, "Falta la imagen " .. name)
	return "rbxassetid://" .. tostring(id)
end

local log = {}

--------------------------------------------------------------------------------
-- Ayudantes
--------------------------------------------------------------------------------
local DARK = Color3.fromRGB(22, 26, 58)
local CREAM_TEXT = Color3.fromRGB(38, 48, 98)

local function make(className: string, props: { [string]: any }, children: { Instance }?): Instance
	local instance = Instance.new(className)
	for key, value in props do
		if key ~= "Parent" then
			(instance :: any)[key] = value
		end
	end
	for _, child in children or {} do
		child.Parent = instance
	end
	if props.Parent then
		instance.Parent = props.Parent
	end
	return instance
end

local function corner(scale: number): Instance
	return make("UICorner", { CornerRadius = UDim.new(scale, 0) })
end

local function stroke(color: Color3, thickness: number, transparency: number?): Instance
	return make("UIStroke", {
		Color = color,
		Thickness = thickness,
		Transparency = transparency or 0,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual,
	})
end

-- Borde alrededor de la caja (no del texto)
local function border(color: Color3, thickness: number): Instance
	return make("UIStroke", { Color = color, Thickness = thickness, ApplyStrokeMode = Enum.ApplyStrokeMode.Border })
end

local function aspect(ratio: number, dominant: Enum.DominantAxis?): Instance
	return make("UIAspectRatioConstraint", { AspectRatio = ratio, DominantAxis = dominant or Enum.DominantAxis.Width })
end

-- Texto con contorno oscuro, estilo dibujos (Luckiest Guy para títulos)
local function label(name: string, props: { [string]: any }): Instance
	local base = {
		Name = name,
		BackgroundTransparency = 1,
		Font = Enum.Font.FredokaOne,
		TextColor3 = Color3.new(1, 1, 1),
		TextScaled = true,
		Text = "",
	}
	for key, value in props do
		base[key] = value
	end
	local strokeThickness = props.StrokeThickness
	base.StrokeThickness = nil
	local maxSize = props.MaxTextSize
	base.MaxTextSize = nil
	local children = {}
	if strokeThickness ~= false then
		table.insert(children, stroke(DARK, if type(strokeThickness) == "number" then strokeThickness else 2))
	end
	if maxSize then
		table.insert(children, make("UITextSizeConstraint", { MaxTextSize = maxSize }))
	end
	return make("TextLabel", base, children)
end

local function screenGui(name: string, props: { [string]: any }): ScreenGui?
	local existing = StarterGui:FindFirstChild(name)
	if existing then
		if not REBUILD[name] then
			table.insert(log, "SKIP    StarterGui." .. name .. " (ya existe)")
			return nil
		end
		existing:Destroy()
	end
	local base = {
		Name = name,
		ResetOnSpawn = false,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
	}
	for key, value in props do
		base[key] = value
	end
	table.insert(log, "CREATED StarterGui." .. name)
	return make("ScreenGui", base) :: ScreenGui
end

--------------------------------------------------------------------------------
-- HudGui: habilidades, silbido obligatorio y vida
--------------------------------------------------------------------------------
local function abilitySlot(name: string, order: number, key: string, text: string, icon: string): Instance
	return make("ImageButton", {
		Name = name,
		LayoutOrder = order,
		Size = UDim2.fromOffset(88, 88),
		BackgroundTransparency = 1,
		Image = img("CardSlate"),
		AutoButtonColor = false,
	}, {
		make("ImageLabel", {
			Name = "Icon",
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.47),
			Size = UDim2.fromScale(0.66, 0.66),
			BackgroundTransparency = 1,
			Image = img(icon),
			ZIndex = 1,
		}),
		make("Frame", {
			Name = "Cooldown",
			AnchorPoint = Vector2.new(0.5, 1),
			Position = UDim2.fromScale(0.5, 0.9),
			Size = UDim2.fromScale(0.8, 0.8),
			BackgroundColor3 = Color3.new(0, 0, 0),
			BackgroundTransparency = 0.4,
			Visible = false,
			ZIndex = 2,
		}, { corner(0.18) }),
		label("Countdown", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.48),
			Size = UDim2.fromScale(0.7, 0.45),
			Font = Enum.Font.LuckiestGuy,
			TextColor3 = Color3.fromRGB(255, 226, 92),
			StrokeThickness = 2.5,
			ZIndex = 4,
		}),
		label("Key", {
			Position = UDim2.fromOffset(-6, -6),
			Size = UDim2.fromOffset(28, 28),
			BackgroundTransparency = 0,
			BackgroundColor3 = DARK,
			Text = key,
			StrokeThickness = false,
			ZIndex = 5,
		}),
		label("Label", {
			AnchorPoint = Vector2.new(0.5, 0),
			Position = UDim2.new(0.5, 0, 1, 0),
			Size = UDim2.new(1.4, 0, 0, 20),
			Text = text,
			ZIndex = 5,
		}),
	})
end

local hud = screenGui("HudGui", { DisplayOrder = 5 })
if hud then
	local bar = make("Frame", {
		Name = "AbilityBar",
		AnchorPoint = Vector2.new(1, 1),
		-- A la izquierda del StateButton de GeneralGui (que está en X = 0.93)
		Position = UDim2.new(0.93, -14, 1, -34),
		Size = UDim2.fromOffset(300, 88),
		BackgroundTransparency = 1,
		Parent = hud,
	}, {
		make("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			HorizontalAlignment = Enum.HorizontalAlignment.Right,
			VerticalAlignment = Enum.VerticalAlignment.Bottom,
			Padding = UDim.new(0, 12),
			SortOrder = Enum.SortOrder.LayoutOrder,
		}),
	})
	abilitySlot("GeneralSlot", 1, "E", "Dash", "IconDash").Parent = bar
	abilitySlot("RoleSlot", 2, "Q", "Eco", "IconSonar").Parent = bar
	abilitySlot("WhistleSlot", 3, "F", "Silbar", "IconWhistle").Parent = bar
	-- Las tarjetas de la key van con fondo redondeado
	for _, slot in bar:GetChildren() do
		local key = slot:FindFirstChild("Key")
		if key then
			corner(0.3).Parent = key
			border(Color3.new(1, 1, 1), 1.5).Parent = key
		end
	end

	make("ImageLabel", {
		Name = "ForcedWhistle",
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(0.93, -10, 1, -148),
		Size = UDim2.fromOffset(228, 76),
		BackgroundTransparency = 1,
		Image = img("StripSlate"),
		Visible = false,
		Parent = hud,
	}, {
		make("ImageLabel", {
			Name = "Icon",
			AnchorPoint = Vector2.new(0, 0.5),
			Position = UDim2.fromScale(0.07, 0.5),
			Size = UDim2.fromOffset(32, 32),
			BackgroundTransparency = 1,
			Image = img("IconWarning"),
		}),
		label("Text", {
			AnchorPoint = Vector2.new(0, 0.5),
			Position = UDim2.fromScale(0.25, 0.5),
			Size = UDim2.fromScale(0.68, 0.36),
			Font = Enum.Font.LuckiestGuy,
			Text = "SILBIDO EN 10s",
			TextColor3 = Color3.fromRGB(255, 226, 92),
			TextXAlignment = Enum.TextXAlignment.Left,
		}),
	})

	-- Hueco transparente de la barra según bar-anchors.json del pack
	local track = { X = 0.2597, Y = 0.511, W = 0.632, H = 0.229 }
	make("Frame", {
		Name = "HealthBar",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -72),
		Size = UDim2.fromOffset(300, 100),
		BackgroundTransparency = 1,
		Parent = hud,
	}, {
		make("ImageLabel", {
			Name = "Fill",
			Position = UDim2.fromScale(track.X, track.Y),
			Size = UDim2.fromScale(track.W, track.H),
			BackgroundTransparency = 1,
			Image = img("BarHealthFill"),
			ScaleType = Enum.ScaleType.Slice,
			SliceCenter = Rect.new(52, 20, 460, 83),
			SliceScale = 0.22,
			ZIndex = 1,
		}),
		make("ImageLabel", {
			Name = "Frame",
			Size = UDim2.fromScale(1, 1),
			BackgroundTransparency = 1,
			Image = img("BarHealthFrame"),
			ZIndex = 2,
		}),
		label("Label", {
			Position = UDim2.fromScale(track.X, track.Y - 0.02),
			Size = UDim2.fromScale(track.W, track.H + 0.04),
			Text = "100 / 100",
			ZIndex = 3,
		}),
	})
	hud.Parent = StarterGui
end

--------------------------------------------------------------------------------
-- RoundGui: estado, tiempo y anuncios
--------------------------------------------------------------------------------
local round = screenGui("RoundGui", { DisplayOrder = 10 })
if round then
	local top = make("Frame", {
		Name = "Top",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 2),
		Size = UDim2.fromOffset(330, 170),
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
		make("ImageLabel", {
			Name = "Character",
			AnchorPoint = Vector2.new(0.5, 0),
			Position = UDim2.fromScale(0.5, 0),
			Size = UDim2.fromOffset(200, 200),
			BackgroundTransparency = 1,
			Image = img("CharacterBlind"),
		}),
		label("Title", {
			AnchorPoint = Vector2.new(0.5, 0),
			Position = UDim2.new(0.5, 0, 0, 196),
			Size = UDim2.new(1, 0, 0, 62),
			Font = Enum.Font.LuckiestGuy,
			Text = "¡ERES EL CIEGO!",
			TextColor3 = Color3.fromRGB(255, 226, 92),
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

--------------------------------------------------------------------------------
-- MenuGui: inventario, música y sonido
--------------------------------------------------------------------------------
local menuGui = screenGui("MenuGui", { DisplayOrder = 6 })
if menuGui then
	local menu = make("Frame", {
		Name = "Menu",
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 14, 0.5, 0),
		Size = UDim2.fromOffset(96, 300),
		BackgroundTransparency = 1,
		Parent = menuGui,
	}, {
		make("UIListLayout", {
			FillDirection = Enum.FillDirection.Vertical,
			HorizontalAlignment = Enum.HorizontalAlignment.Center,
			VerticalAlignment = Enum.VerticalAlignment.Center,
			Padding = UDim.new(0, 14),
			SortOrder = Enum.SortOrder.LayoutOrder,
		}),
	})
	make("ImageButton", {
		Name = "InventoryButton",
		LayoutOrder = 1,
		Size = UDim2.fromOffset(84, 84),
		BackgroundTransparency = 1,
		Image = img("ButtonInventory"),
		AutoButtonColor = false,
		Parent = menu,
	}, {
		label("Label", {
			AnchorPoint = Vector2.new(0.5, 0),
			Position = UDim2.new(0.5, 0, 1, -8),
			Size = UDim2.new(1.4, 0, 0, 22),
			Text = "Inventario",
			ZIndex = 3,
		}),
		make("ImageLabel", {
			Name = "Lock",
			AnchorPoint = Vector2.new(1, 1),
			Position = UDim2.new(1, 6, 1, -6),
			Size = UDim2.fromOffset(32, 32),
			BackgroundTransparency = 1,
			Image = img("IconLock"),
			Visible = false,
			ZIndex = 3,
		}),
		label("Key", {
			Position = UDim2.fromOffset(-6, -6),
			Size = UDim2.fromOffset(26, 26),
			BackgroundTransparency = 0,
			BackgroundColor3 = DARK,
			Text = "G",
			StrokeThickness = false,
			ZIndex = 4,
		}),
	})
	local inventoryKey = menu.InventoryButton.Key
	corner(0.3).Parent = inventoryKey
	border(Color3.new(1, 1, 1), 1.5).Parent = inventoryKey
	for order, info in { { "MusicButton", "IconMusicOn" }, { "SoundButton", "IconSoundOn" } } do
		make("ImageButton", {
			Name = info[1],
			LayoutOrder = order + 1,
			Size = UDim2.fromOffset(62, 62),
			BackgroundTransparency = 1,
			Image = img("CardCream"),
			AutoButtonColor = false,
			Parent = menu,
		}, {
			make("ImageLabel", {
				Name = "Icon",
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(0.5, 0.5),
				Size = UDim2.fromScale(0.68, 0.68),
				BackgroundTransparency = 1,
				Image = img(info[2]),
			}),
		})
	end
	menuGui.Parent = StarterGui
end

--------------------------------------------------------------------------------
-- InventoryGui: panel con pestañas, tarjetas y detalles
--------------------------------------------------------------------------------
local inventory = screenGui("InventoryGui", { DisplayOrder = 20 })
if inventory then
	local panel = make("ImageLabel", {
		Name = "Panel",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.52),
		Size = UDim2.fromScale(0.7, 0.8),
		BackgroundTransparency = 1,
		Image = img("PanelInventory"),
		Visible = false,
		Parent = inventory,
	}, {
		aspect(4 / 3, Enum.DominantAxis.Height),
		make("UISizeConstraint", { MaxSize = Vector2.new(880, 660), MinSize = Vector2.new(440, 330) }),
		label("Title", {
			Position = UDim2.fromScale(0.25, 0.15),
			Size = UDim2.fromScale(0.6, 0.13),
			Font = Enum.Font.LuckiestGuy,
			Text = "INVENTARIO",
			TextXAlignment = Enum.TextXAlignment.Left,
			StrokeThickness = 3,
		}),
		make("ImageButton", {
			Name = "Close",
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.95, 0.13),
			Size = UDim2.fromScale(0.08, 0.08),
			BackgroundTransparency = 1,
			Image = img("IconClose"),
			AutoButtonColor = false,
		}, { aspect(1) }),
	})

	local tabs = make("Frame", {
		Name = "Tabs",
		Position = UDim2.fromScale(0.05, 0.35),
		Size = UDim2.fromScale(0.9, 0.11),
		BackgroundTransparency = 1,
		Parent = panel,
	}, {
		make("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			HorizontalAlignment = Enum.HorizontalAlignment.Center,
			VerticalAlignment = Enum.VerticalAlignment.Center,
			Padding = UDim.new(0.015, 0),
			SortOrder = Enum.SortOrder.LayoutOrder,
		}),
	})
	for order, info in { { "General", "TabGeneral", "GENERALES" }, { "Survivor", "TabSurvivor", "SUPERVIVIENTE" }, { "Blind", "TabBlind", "CIEGO" } } do
		make("ImageButton", {
			Name = info[1],
			LayoutOrder = order,
			Size = UDim2.fromScale(0.32, 1),
			BackgroundTransparency = 1,
			Image = img(info[2]),
			AutoButtonColor = false,
			Parent = tabs,
		}, {
			aspect(3, Enum.DominantAxis.Height),
			label("Label", {
				Position = UDim2.fromScale(0.32, 0.24),
				Size = UDim2.fromScale(0.62, 0.52),
				Font = Enum.Font.LuckiestGuy,
				Text = info[3],
			}),
		})
	end

	make("Frame", {
		Name = "Grid",
		Position = UDim2.fromScale(0.05, 0.48),
		Size = UDim2.fromScale(0.55, 0.36),
		BackgroundTransparency = 1,
		Parent = panel,
	}, {
		make("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			HorizontalAlignment = Enum.HorizontalAlignment.Center,
			VerticalAlignment = Enum.VerticalAlignment.Center,
			Padding = UDim.new(0.03, 0),
			SortOrder = Enum.SortOrder.LayoutOrder,
		}),
	})

	make("Frame", {
		Name = "Details",
		Position = UDim2.fromScale(0.62, 0.48),
		Size = UDim2.fromScale(0.33, 0.36),
		BackgroundColor3 = Color3.new(1, 1, 1),
		BackgroundTransparency = 0.3,
		Parent = panel,
	}, {
		corner(0.08),
		border(CREAM_TEXT, 2),
		make("ImageLabel", {
			Name = "Icon",
			Position = UDim2.fromScale(0.04, 0.05),
			Size = UDim2.fromScale(0.26, 0.3),
			BackgroundTransparency = 1,
			Image = img("IconDash"),
		}, { aspect(1) }),
		label("Name", {
			Position = UDim2.fromScale(0.33, 0.06),
			Size = UDim2.fromScale(0.64, 0.15),
			Font = Enum.Font.LuckiestGuy,
			Text = "Dash",
			TextColor3 = CREAM_TEXT,
			TextXAlignment = Enum.TextXAlignment.Left,
			StrokeThickness = false,
		}),
		label("Stats", {
			Position = UDim2.fromScale(0.33, 0.22),
			Size = UDim2.fromScale(0.64, 0.1),
			Text = "Recarga: 10 s",
			TextColor3 = Color3.fromRGB(90, 100, 140),
			TextXAlignment = Enum.TextXAlignment.Left,
			StrokeThickness = false,
		}),
		label("Description", {
			Position = UDim2.fromScale(0.05, 0.37),
			Size = UDim2.fromScale(0.9, 0.34),
			Text = "Descripción de la habilidad.",
			TextColor3 = Color3.fromRGB(45, 50, 80),
			TextWrapped = true,
			TextXAlignment = Enum.TextXAlignment.Left,
			TextYAlignment = Enum.TextYAlignment.Top,
			StrokeThickness = false,
			MaxTextSize = 20,
		}),
		make("ImageButton", {
			Name = "Equip",
			AnchorPoint = Vector2.new(0.5, 1),
			Position = UDim2.fromScale(0.5, 0.97),
			Size = UDim2.fromScale(0.86, 0.26),
			BackgroundTransparency = 1,
			Image = img("ButtonConfirm"),
			AutoButtonColor = false,
		}, {
			aspect(3, Enum.DominantAxis.Height),
			label("Label", {
				Position = UDim2.fromScale(0.3, 0.24),
				Size = UDim2.fromScale(0.62, 0.52),
				Font = Enum.Font.LuckiestGuy,
				Text = "EQUIPAR",
			}),
		}),
	})

	make("Frame", {
		Name = "Notice",
		Position = UDim2.fromScale(0.05, 0.855),
		Size = UDim2.fromScale(0.9, 0.05),
		BackgroundTransparency = 1,
		Parent = panel,
	}, {
		make("ImageLabel", {
			Name = "Icon",
			Size = UDim2.fromScale(1, 1),
			BackgroundTransparency = 1,
			Image = img("IconCheck"),
		}, { aspect(1, Enum.DominantAxis.Height) }),
		label("Text", {
			Position = UDim2.fromScale(0.05, 0),
			Size = UDim2.fromScale(0.95, 1),
			Text = "Tecla E · Para todos, también en el lobby.",
			TextColor3 = Color3.fromRGB(60, 70, 115),
			TextXAlignment = Enum.TextXAlignment.Left,
			StrokeThickness = false,
		}),
	})

	local templates = make("Folder", { Name = "Templates", Parent = inventory })
	make("ImageButton", {
		Name = "AbilityCard",
		Size = UDim2.fromScale(0.3, 1),
		BackgroundTransparency = 1,
		Image = img("CardCream"),
		AutoButtonColor = false,
		Visible = false,
		Parent = templates,
	}, {
		aspect(1),
		make("ImageLabel", {
			Name = "Icon",
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.42),
			Size = UDim2.fromScale(0.58, 0.58),
			BackgroundTransparency = 1,
		}),
		label("Name", {
			AnchorPoint = Vector2.new(0.5, 1),
			Position = UDim2.fromScale(0.5, 0.92),
			Size = UDim2.fromScale(0.74, 0.16),
			TextColor3 = CREAM_TEXT,
			StrokeThickness = false,
		}),
		make("ImageLabel", {
			Name = "Equipped",
			AnchorPoint = Vector2.new(1, 0),
			Position = UDim2.fromScale(1.05, -0.05),
			Size = UDim2.fromScale(0.34, 0.34),
			BackgroundTransparency = 1,
			Image = img("IconCheck"),
			Visible = false,
			ZIndex = 3,
		}),
		make("Frame", {
			Name = "Selection",
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromScale(0.92, 0.92),
			BackgroundTransparency = 1,
			Visible = false,
			ZIndex = 2,
		}, { corner(0.2), make("UIStroke", { Color = Color3.fromRGB(255, 205, 60), Thickness = 4 }) }),
	})
	inventory.Parent = StarterGui
end

--------------------------------------------------------------------------------
-- SoundIndicatorGui: plantillas de los indicadores de sonido
--------------------------------------------------------------------------------
local indicators = screenGui("SoundIndicatorGui", { DisplayOrder = 15, IgnoreGuiInset = true })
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
		make("ImageLabel", {
			Name = "Arrow",
			Size = UDim2.fromScale(1, 1),
			BackgroundTransparency = 1,
			Image = img("IconArrow"),
		}),
	})
	make("Frame", {
		Name = "Label",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Size = UDim2.fromOffset(130, 30),
		BackgroundTransparency = 1,
		Visible = false,
		Parent = templates,
	}, {
		make("ImageLabel", {
			Name = "Icon",
			AnchorPoint = Vector2.new(0, 0.5),
			Position = UDim2.fromScale(0, 0.5),
			Size = UDim2.fromOffset(28, 28),
			BackgroundTransparency = 1,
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
-- PlayerListGui: lista de jugadores por equipos
--------------------------------------------------------------------------------
local list = screenGui("PlayerListGui", { DisplayOrder = 8 })
if list then
	make("Frame", {
		Name = "Container",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -12, 0, 12),
		Size = UDim2.fromOffset(240, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundColor3 = Color3.fromRGB(24, 28, 58),
		BackgroundTransparency = 0.15,
		Parent = list,
	}, {
		corner(0.06),
		border(Color3.fromRGB(70, 80, 140), 2),
		make("UIPadding", {
			PaddingTop = UDim.new(0, 8),
			PaddingBottom = UDim.new(0, 8),
			PaddingLeft = UDim.new(0, 8),
			PaddingRight = UDim.new(0, 8),
		}),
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
			make("ImageLabel", {
				Name = "Icon",
				Size = UDim2.fromOffset(22, 22),
				BackgroundTransparency = 1,
			}),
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
			Size = UDim2.new(1, -70, 1, 0),
			TextScaled = false,
			TextSize = 15,
			TextXAlignment = Enum.TextXAlignment.Left,
			TextTruncate = Enum.TextTruncate.AtEnd,
			StrokeThickness = 1,
		}),
		label("Tag", {
			AnchorPoint = Vector2.new(1, 0),
			Position = UDim2.new(1, -6, 0, 0),
			Size = UDim2.new(0, 32, 1, 0),
			TextScaled = false,
			TextSize = 13,
			TextColor3 = Color3.fromRGB(255, 226, 92),
			TextXAlignment = Enum.TextXAlignment.Right,
			StrokeThickness = 1,
		}),
	})
	list.Parent = StarterGui
end

--------------------------------------------------------------------------------
-- UiEffectsGui y punto central
--------------------------------------------------------------------------------
local effects = screenGui("UiEffectsGui", { DisplayOrder = 50, IgnoreGuiInset = true })
if effects then
	make("Frame", { Name = "Overlay", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Active = false, Parent = effects })
	effects.Parent = StarterGui
end

local crosshair = screenGui("CustomMovementCrosshair", {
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
if not gameplay then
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
				Texture = "rbxassetid://" .. tostring(ids.vfxTextures[layer.texture]),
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

--------------------------------------------------------------------------------
-- Iconos de las armas (barra de herramientas)
--------------------------------------------------------------------------------
local weapons = ServerStorage:FindFirstChild("Weapons")
for toolName, icon in { Espada = "IconKatana", Baston = "IconStaff" } do
	local tool = weapons and weapons:FindFirstChild(toolName)
	if tool and tool:IsA("Tool") and tool.TextureId == "" then
		tool.TextureId = img(icon)
		table.insert(log, "ICON    ServerStorage.Weapons." .. toolName)
	end
end

return "ok\n" .. table.concat(log, "\n")
