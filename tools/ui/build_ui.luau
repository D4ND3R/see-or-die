--[[
	build_ui.luau
	Se ejecuta en Roblox Studio (execute_luau del MCP, modo Edit) con
	tools/studio_sync_server.py en marcha, a través de tools/ui/run.luau, que le pasa
	{ Kit = kit, Presets = vfx-presets.json }. Crea como INSTANCIAS editables:

	  StarterGui      HudGui, RoundGui, MenuGui (botones + panel MENÚ), InventoryGui,
	                  SoundIndicatorGui, PlayerListGui, UiEffectsGui, CustomMovementCrosshair
	  SoundService    SoundGroups Music, Ambience, SFX, UI
	  ReplicatedStorage > Assets > VFX > Gameplay   35 efectos de partículas (pack ECHO)

	Lo que ya existe NO se toca (para no perder cambios hechos en Studio), salvo lo que
	esté en la lista de regenerar. RoundGui y PlayerListGui se completan si les falta algo
	(el texto del modo y las victorias) sin rehacerlos. HudBars = true en la lista cambia
	solo las barras de vida y energía de un HudGui ya existente.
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

-- Barras inclinadas de vida y energía (imágenes propias: tools/assets/draw_hud_images.ps1).
-- Fill lleva un UIGradient "Cut" que corta el relleno; TrackStart/TrackEnd dicen dónde
-- empieza y acaba el relleno dentro de la imagen (lo usa HudClient).
local HEALTH_TRACK = { Start = 0.0571, End = 0.9526 }
local ENERGY_TRACK = { Start = 0.0572, End = 0.9213 }

local function slantBar(name: string, frameImage: string, fillImage: string, track: { Start: number, End: number }, props: { [string]: any }): Instance
	local base = { Name = name, BackgroundTransparency = 1 }
	for key, value in props do
		base[key] = value
	end
	local fill = make("ImageLabel", {
		Name = "Fill",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Image = img(fillImage),
		ZIndex = 2,
	}, {
		make("UIGradient", {
			Name = "Cut",
			Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 0),
				NumberSequenceKeypoint.new(0.5, 0),
				NumberSequenceKeypoint.new(0.5005, 1),
				NumberSequenceKeypoint.new(1, 1),
			}),
			Offset = Vector2.new(track.End - 0.5, 0),
		}),
	})
	fill:SetAttribute("TrackStart", track.Start)
	fill:SetAttribute("TrackEnd", track.End)
	return make("Frame", base, {
		make("ImageLabel", {
			Name = "Frame",
			Size = UDim2.fromScale(1, 1),
			BackgroundTransparency = 1,
			Image = img(frameImage),
			ZIndex = 1,
		}),
		fill,
	})
end

local function buildBars(parent: Instance)
	for _, name in { "HealthBar", "StaminaBar" } do
		local old = parent:FindFirstChild(name)
		if old then
			old:Destroy()
		end
	end
	-- Por encima de la barra de herramientas de Roblox (abajo en el centro)
	local health = slantBar("HealthBar", "HudHealthFrame", "HudHealthFill", HEALTH_TRACK, {
		AnchorPoint = Vector2.new(0.5, 1),
		-- Un poco a la izquierda: en pantallas estrechas no choca con la barra de habilidades
		Position = UDim2.new(0.5, -60, 1, -112),
		Size = UDim2.fromOffset(340, 66),
		Parent = parent,
	})
	kit.icon("Icon", "IconHeart", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0, 4, 0.48, 0),
		Size = UDim2.fromOffset(74, 74),
		Rotation = -10,
		ZIndex = 4,
	}).Parent = health
	label("Label", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.52, 0.45),
		Size = UDim2.fromScale(0.4, 0.5),
		Font = Enum.Font.LuckiestGuy,
		Text = "100",
		StrokeThickness = 2.5,
		ZIndex = 5,
	}).Parent = health

	local stamina = slantBar("StaminaBar", "HudEnergyFrame", "HudEnergyFill", ENERGY_TRACK, {
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, -76, 1, -70),
		Size = UDim2.fromOffset(300, 38),
		Parent = parent,
	})
	kit.icon("Icon", "IconLightning", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(1, -6, 0.5, 0),
		Size = UDim2.fromOffset(46, 46),
		Rotation = 12,
		ZIndex = 4,
	}).Parent = stamina
	label("Label", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.48, 0.47),
		Size = UDim2.fromScale(0.36, 0.56),
		Font = Enum.Font.LuckiestGuy,
		Text = "100",
		StrokeThickness = 2,
		ZIndex = 5,
	}).Parent = stamina
end

local hud = kit.screenGui("HudGui", { DisplayOrder = 5 })
if hud then
	local abilityBar = make("Frame", {
		Name = "AbilityBar",
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(1, -18, 1, -30),
		Size = UDim2.fromOffset(450, 78),
		BackgroundTransparency = 1,
		Parent = hud,
	}, { kit.list(Enum.FillDirection.Horizontal, 12, Enum.HorizontalAlignment.Right, Enum.VerticalAlignment.Bottom) })
	abilitySlot("DashSlot", 1, "E", "Dash", "IconDash").Parent = abilityBar
	abilitySlot("Slot1", 2, "Q", "Ability 1", "IconBoombox").Parent = abilityBar
	abilitySlot("Slot2", 3, "R", "Ability 2", "IconSpring").Parent = abilityBar
	abilitySlot("Slot3", 4, "T", "Ability 3", "IconShield").Parent = abilityBar
	abilitySlot("WhistleSlot", 5, "F", "Whistle", "IconWhistle").Parent = abilityBar

	make("ImageLabel", {
		Name = "ForcedWhistle",
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(1, -14, 1, -138),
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
			Text = "WHISTLE IN 10s",
			TextColor3 = kit.GOLD,
			TextXAlignment = Enum.TextXAlignment.Left,
		}),
	})

	buildBars(hud)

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
			Text = "STUNNED!",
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
			Text = "Notice",
			TextXAlignment = Enum.TextXAlignment.Left,
		}),
	})
	hud.Parent = StarterGui
end
if not hud and REBUILD.HudBars then
	local existing = StarterGui:FindFirstChild("HudGui")
	if existing then
		buildBars(existing)
		table.insert(log, "PATCH   StarterGui.HudGui (barras de vida y energía)")
	end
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
			Text = "WAITING FOR PLAYERS",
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
			Text = "YOU'RE THE BLIND!",
			TextColor3 = kit.GOLD,
			StrokeThickness = 4,
		}),
		label("Subtitle", {
			AnchorPoint = Vector2.new(0.5, 0),
			Position = UDim2.new(0.5, 0, 0, 262),
			Size = UDim2.new(0.92, 0, 0, 54),
			TextWrapped = true,
			Text = "You can't see anything: follow the sounds.",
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
			Text = "MODE: CLASSIC",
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
-- MenuGui: botones de la izquierda y panel MENÚ (Hub) con los mosaicos de cada sección
--------------------------------------------------------------------------------
local function menuButton(name: string, order: number, image: string, text: string, overlay: string?): Instance
	local children: { Instance } = {
		label("Label", {
			AnchorPoint = Vector2.new(0.5, 0),
			Position = UDim2.new(0.5, 0, 1, -10),
			Size = UDim2.new(1.6, 0, 0, 20),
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

-- Mosaico ancho: icono a la izquierda y título a la derecha
local function wideTile(name: string, colorKey: string, title: string, iconKey: string, position: UDim2, size: UDim2, parent: Instance): Instance
	local tile = kit.tile(name, colorKey, title, iconKey, { Position = position, Size = size, Parent = parent })
	local icon = tile:FindFirstChild("Icon") :: any
	icon.AnchorPoint = Vector2.new(0, 0.5)
	icon.Position = UDim2.fromScale(0.04, 0.5)
	icon.Size = UDim2.fromScale(0.3, 0.84)
	local titleLabel = tile:FindFirstChild("Title") :: any
	titleLabel.AnchorPoint = Vector2.new(1, 0)
	titleLabel.Position = UDim2.fromScale(0.96, 0.12)
	titleLabel.Size = UDim2.fromScale(0.62, 0.42)
	titleLabel.TextXAlignment = Enum.TextXAlignment.Right
	return tile
end

-- Candado de los mosaicos que solo funcionan en el lobby
local function lobbyLock(tile: Instance)
	make("Frame", {
		Name = "Lock",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = DARK,
		BackgroundTransparency = 0.35,
		Visible = false,
		ZIndex = 8,
		Parent = tile,
	}, {
		kit.corner(0, 14),
		kit.icon("Icon", "IconLock", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.42),
			Size = UDim2.fromScale(0.4, 0.4),
			ZIndex = 9,
		}),
		label("Text", {
			AnchorPoint = Vector2.new(0.5, 0),
			Position = UDim2.fromScale(0.5, 0.66),
			Size = UDim2.fromScale(0.9, 0.14),
			Font = Enum.Font.LuckiestGuy,
			Text = "LOBBY ONLY",
			ZIndex = 9,
		}),
	})
end

-- Por encima de RoundGui (10) para que el panel MENÚ no quede debajo del texto del modo
local menuGui = kit.screenGui("MenuGui", { DisplayOrder = 19 })
if menuGui then
	-- Abajo a la izquierda, debajo de las monedas y las victorias
	local menu = make("Frame", {
		Name = "Menu",
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 14, 1, -14),
		Size = UDim2.fromOffset(100, 480),
		BackgroundTransparency = 1,
		Parent = menuGui,
	}, { kit.list(Enum.FillDirection.Vertical, 22, Enum.HorizontalAlignment.Center, Enum.VerticalAlignment.Bottom) })
	menuButton("MenuButton", 1, "ButtonInventory", "Menu").Parent = menu
	menuButton("ShopButton", 2, "ButtonStore", "Shop").Parent = menu
	-- Jugar / No jugar (en el lobby): dos estados editables; MenuClient enseña uno u otro
	local participate = make("ImageButton", {
		Name = "ParticipateButton",
		LayoutOrder = 3,
		Size = UDim2.fromOffset(66, 66),
		BackgroundTransparency = 1,
		Image = "",
		AutoButtonColor = false,
		Parent = menu,
	})
	for _, info in {
		{ "Playing", "CardEmerald", Color3.new(1, 1, 1), "IconCheck", "Playing", true },
		{ "Resting", "CardSlate", Color3.fromRGB(170, 176, 200), "IconNoPlay", "Not playing", false },
	} do
		make("Frame", {
			Name = info[1],
			Size = UDim2.fromScale(1, 1),
			BackgroundTransparency = 1,
			Visible = info[6],
			Parent = participate,
		}, {
			make("ImageLabel", {
				Name = "Card",
				Size = UDim2.fromScale(1, 1),
				BackgroundTransparency = 1,
				Image = img(info[2]),
			}),
			kit.icon("Icon", "IconPlayer", {
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(0.5, 0.46),
				Size = UDim2.fromScale(0.62, 0.62),
				ImageColor3 = info[3],
				ZIndex = 2,
			}),
			kit.icon("Badge", info[4], {
				AnchorPoint = Vector2.new(1, 0),
				Position = UDim2.fromScale(1.1, -0.1),
				Size = UDim2.fromScale(0.42, 0.42),
				ZIndex = 3,
			}),
			label("Label", {
				AnchorPoint = Vector2.new(0.5, 0),
				Position = UDim2.new(0.5, 0, 1, -10),
				Size = UDim2.new(1.6, 0, 0, 20),
				Text = info[5],
				ZIndex = 3,
			}),
		})
	end
	menuButton("SpectateButton", 4, "CardSky", "Spectate", "IconCamera").Parent = menu
	menuButton("LobbyButton", 5, "CardRed", "Go to lobby", "IconHouse").Parent = menu
	menu.SpectateButton.Visible = false
	menu.LobbyButton.Visible = false

	-- Panel MENÚ (como el de las referencias)
	local hub = kit.menuPanel(menuGui, "MENU")
	hub.Name = "Hub"
	hub:FindFirstChild("Back"):Destroy()
	local tiles = make("Frame", {
		Name = "Tiles",
		Position = UDim2.fromScale(0.025, 0.15),
		Size = UDim2.fromScale(0.95, 0.82),
		BackgroundTransparency = 1,
		Parent = hub,
	})
	local abilities = kit.tile("InventoryButton", "Orange", "ABILITIES", "IconAbilitiesStar", {
		Position = UDim2.fromScale(0, 0),
		Size = UDim2.fromScale(0.32, 0.74),
		Parent = tiles,
	})
	kit.badge(abilities, UDim2.fromScale(0.5, 0.88), UDim2.fromScale(0.42, 0.12), "0/2")
	lobbyLock(abilities)
	local weapons = kit.tile("WeaponsButton", "Blue", "WEAPONS", "IconSword", {
		Position = UDim2.fromScale(0.34, 0),
		Size = UDim2.fromScale(0.32, 0.74),
		Parent = tiles,
	})
	kit.badge(weapons, UDim2.fromScale(0.5, 0.88), UDim2.fromScale(0.6, 0.12), "SWORD")
	lobbyLock(weapons)
	local emotesTile = wideTile("EmotesButton", "Teal", "EMOTES", "IconEmote", UDim2.fromScale(0.68, 0), UDim2.fromScale(0.32, 0.22), tiles)
	lobbyLock(emotesTile)
	local stats = wideTile("StatsTile", "Purple", "STATS", "IconTrophy", UDim2.fromScale(0.68, 0.26), UDim2.fromScale(0.32, 0.22), tiles)
	label("Value", {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.fromScale(0.96, 0.56),
		Size = UDim2.fromScale(0.62, 0.3),
		Font = Enum.Font.LuckiestGuy,
		Text = "0 WINS",
		TextColor3 = kit.GOLD,
		TextXAlignment = Enum.TextXAlignment.Right,
		ZIndex = 3,
		Parent = stats,
	})
	local settingsTile = kit.tile("SettingsButton", "Slate", "SETTINGS", "IconSettings", {
		Position = UDim2.fromScale(0.68, 0.52),
		Size = UDim2.fromScale(0.155, 0.22),
		Parent = tiles,
	})
	settingsTile.Title.Size = UDim2.fromScale(0.94, 0.24)
	local credits = kit.tile("CreditsButton", "Pink", "CREDITS", "IconStar", {
		Position = UDim2.fromScale(0.845, 0.52),
		Size = UDim2.fromScale(0.155, 0.22),
		Parent = tiles,
	})
	credits.Title.Size = UDim2.fromScale(0.94, 0.24)
	local shopTile = kit.colorButton("ShopButton", "Green", "SHOP", "IconCart", {
		Position = UDim2.fromScale(0, 0.79),
		Size = UDim2.fromScale(0.32, 0.21),
		Parent = tiles,
	})
	lobbyLock(shopTile)
	local passes = kit.colorButton("PassesButton", "Gold", "PASSES", "IconVip", {
		Position = UDim2.fromScale(0.34, 0.79),
		Size = UDim2.fromScale(0.32, 0.21),
		Parent = tiles,
	})
	lobbyLock(passes)
	local currencyTile = kit.colorButton("CurrencyButton", "Purple", "COINS", "IconCoins", {
		Position = UDim2.fromScale(0.68, 0.79),
		Size = UDim2.fromScale(0.32, 0.21),
		Parent = tiles,
	})
	lobbyLock(currencyTile)
	-- Candado en horizontal en los botones y mosaicos bajos
	for _, button in { shopTile, passes, currencyTile, emotesTile } do
		local lock = button:FindFirstChild("Lock") :: any
		if button ~= emotesTile then
			lock:FindFirstChildOfClass("UICorner").CornerRadius = UDim.new(0.22, 0)
		end
		lock.Icon.Size = UDim2.fromScale(0.3, 0.6)
		lock.Icon.Position = UDim2.fromScale(0.2, 0.5)
		lock.Icon.AnchorPoint = Vector2.new(0.5, 0.5)
		lock.Text.Position = UDim2.fromScale(0.62, 0.5)
		lock.Text.AnchorPoint = Vector2.new(0.5, 0.5)
		lock.Text.Size = UDim2.fromScale(0.6, 0.4)
	end
	menuGui.Parent = StarterGui
end
-- Parche: botón Ajustes siempre visible abajo del todo (también en un MenuGui ya existente)
do
	local existing = StarterGui:FindFirstChild("MenuGui")
	local menu = existing and existing:FindFirstChild("Menu")
	if menu and not menu:FindFirstChild("SettingsButton") then
		menuButton("SettingsButton", 6, "CardSlate", "Settings", "IconSettings").Parent = menu
		if menu:IsA("GuiObject") and menu.Size.Y.Offset < 480 then
			menu.Size = UDim2.new(menu.Size.X.Scale, menu.Size.X.Offset, menu.Size.Y.Scale, 480)
		end
		table.insert(log, "PATCH   StarterGui.MenuGui.Menu.SettingsButton")
	end
end

--------------------------------------------------------------------------------
-- InventoryGui: habilidades de superviviente y de ciego (pestañas)
--------------------------------------------------------------------------------
local function inventorySection(name: string, title: string, icon: string, color: Color3, visible: boolean): Instance
	local section = kit.lightBox(name, UDim2.fromScale(0, 0), UDim2.fromScale(1, 1))
	section.Visible = visible
	make("Frame", {
		Name = "Header",
		Position = UDim2.fromScale(0.03, 0.02),
		Size = UDim2.fromScale(0.94, 0.09),
		BackgroundTransparency = 1,
		Parent = section,
	}, {
		kit.icon("Icon", icon, { Size = UDim2.fromScale(0.08, 1) }),
		label("Title", {
			Position = UDim2.fromScale(0.1, 0.05),
			Size = UDim2.fromScale(0.55, 0.9),
			Font = Enum.Font.LuckiestGuy,
			Text = title,
			TextColor3 = color,
			TextXAlignment = Enum.TextXAlignment.Left,
		}),
		label("Count", {
			AnchorPoint = Vector2.new(1, 0),
			Position = UDim2.fromScale(1, 0.1),
			Size = UDim2.fromScale(0.34, 0.8),
			Text = "2/2",
			TextColor3 = CREAM_TEXT,
			TextXAlignment = Enum.TextXAlignment.Right,
			StrokeThickness = false,
		}),
	})
	local equipped = make("Frame", {
		Name = "Equipped",
		Position = UDim2.fromScale(0.03, 0.12),
		Size = UDim2.fromScale(0.94, 0.22),
		BackgroundTransparency = 1,
		Parent = section,
	}, { kit.list(Enum.FillDirection.Horizontal, 12, Enum.HorizontalAlignment.Left) })
	for index, key in { "Q", "R", "T" } do
		local slot = kit.menuCard("Slot" .. index)
		slot.LayoutOrder = index
		slot.Visible = true
		slot.Size = UDim2.fromScale(0.2, 1)
		slot:SetAttribute("Styled", true)
		aspect(1, Enum.DominantAxis.Height).Parent = slot
		slot:FindFirstChild("Name"):Destroy()
		slot:FindFirstChild("Tag"):Destroy()
		slot:FindFirstChild("Equipped"):Destroy()
		slot:FindFirstChild("Selection"):Destroy()
		local key = kit.keyBadge(key, 24)
		key.Parent = slot
		kit.finishKey(key)
		kit.icon("Lock", "IconLock", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromScale(0.5, 0.5),
			Visible = false,
			ZIndex = 6,
		}).Parent = slot
		slot.Parent = equipped
	end
	label("Hint", {
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.fromScale(0.97, 0.23),
		Size = UDim2.fromScale(0.3, 0.08),
		Text = "Equipped for the match",
		TextColor3 = kit.MUTED_TEXT,
		TextXAlignment = Enum.TextXAlignment.Right,
		StrokeThickness = false,
		Parent = section,
	})
	make("Frame", {
		Name = "Divider",
		Position = UDim2.fromScale(0.03, 0.365),
		Size = UDim2.new(0.94, 0, 0, 3),
		BackgroundColor3 = Color3.fromRGB(230, 170, 120),
		BorderSizePixel = 0,
		Parent = section,
	}, { kit.corner(1) })
	make("ScrollingFrame", {
		Name = "List",
		Position = UDim2.fromScale(0.02, 0.39),
		Size = UDim2.fromScale(0.96, 0.59),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollBarThickness = 6,
		ScrollBarImageColor3 = CREAM_TEXT,
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		ScrollingDirection = Enum.ScrollingDirection.Y,
		Parent = section,
	}, {
		kit.grid(UDim2.fromOffset(96, 96), UDim2.fromOffset(10, 10)),
		make("UIPadding", {
			PaddingTop = UDim.new(0, 8),
			PaddingBottom = UDim.new(0, 8),
			PaddingLeft = UDim.new(0, 4),
			PaddingRight = UDim.new(0, 10),
		}),
	})
	return section
end

-- Botones de abajo para saltar a otra sección (como SHOP / PERKS de las referencias)
local function shortcut(parent: Instance, name: string, colorKey: string, text: string, iconKey: string, x: number, target: string)
	local button = kit.colorButton(name, colorKey, text, iconKey, {
		Position = UDim2.fromScale(x, 0.855),
		Size = UDim2.fromScale(0.29, 0.115),
		Parent = parent,
	})
	button:SetAttribute("OpensPanel", target)
	return button
end

local inventory = kit.screenGui("InventoryGui", { DisplayOrder = 20 })
if inventory then
	local panel = kit.menuPanel(inventory, kit.crumb("MENU", "ABILITIES"))
	make("Frame", {
		Name = "Tabs",
		Position = UDim2.fromScale(0.025, 0.145),
		Size = UDim2.fromScale(0.6, 0.075),
		BackgroundTransparency = 1,
		Parent = panel,
	}, {
		kit.list(Enum.FillDirection.Horizontal, 12, Enum.HorizontalAlignment.Left),
		kit.menuTab("Survivor", 1, "Green", "SURVIVOR", "IconSurvivorShoe"),
		kit.menuTab("Blind", 2, "Red", "BLIND", "IconBlindfold"),
	})
	for _, tab in panel.Tabs:GetChildren() do
		if tab:IsA("GuiObject") then
			tab.Size = UDim2.new(0.5, -6, 1, 0)
		end
	end
	local sections = make("Frame", {
		Name = "Sections",
		Position = UDim2.fromScale(0.025, 0.235),
		Size = UDim2.fromScale(0.6, 0.555),
		BackgroundTransparency = 1,
		Parent = panel,
	})
	inventorySection("Survivor", "SURVIVOR", "IconSurvivorShoe", Color3.fromRGB(60, 170, 80), true).Parent = sections
	inventorySection("Blind", "BLIND", "IconBlindfold", Color3.fromRGB(220, 70, 70), false).Parent = sections
	local details = kit.menuDetails(panel, UDim2.fromScale(0.645, 0.145), UDim2.fromScale(0.33, 0.69))
	details.Visible = false
	kit.menuNotice(panel, UDim2.fromScale(0.025, 0.8), UDim2.fromScale(0.6, 0.04))
	shortcut(panel, "ShopShortcut", "Green", "SHOP", "IconCart", 0.025, "Shop")
	shortcut(panel, "WeaponsShortcut", "Blue", "WEAPONS", "IconSword", 0.335, "Armory")
	-- Anuncio del pase de 3 habilidades (como "Second Skill Slot" de las referencias)
	local promo = kit.colorButton("PassPromo", "Red", "3 ABILITIES", "IconAbilitiesStar", {
		Position = UDim2.fromScale(0.645, 0.855),
		Size = UDim2.fromScale(0.33, 0.115),
		Parent = panel,
	})
	local promoLabel = promo:FindFirstChild("Label") :: any
	promoLabel.Position = UDim2.fromScale(0.3, 0.32)
	promoLabel.Size = UDim2.fromScale(0.66, 0.42)
	label("Price", {
		AnchorPoint = Vector2.new(0, 0),
		Position = UDim2.fromScale(0.3, 0.6),
		Size = UDim2.fromScale(0.66, 0.3),
		Font = Enum.Font.LuckiestGuy,
		Text = "VIEW PASS",
		TextColor3 = Color3.fromRGB(150, 255, 150),
		ZIndex = 2,
		Parent = promo,
	})
	promo:SetAttribute("OpensPanel", "Shop")
	promo:SetAttribute("ShopTab", "Passes")

	local templates = make("Folder", { Name = "Templates", Parent = inventory })
	local card = kit.menuCard("AbilityCard")
	card:SetAttribute("Styled", true)
	card.Parent = templates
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
