--[[
	build_ui_round.luau
	Se ejecuta a través de tools/ui/run.luau (recibe { Kit = kit }). Crea como instancias
	editables:

	  StarterGui > ModeVoteGui            votación del modo de juego
	  StarterGui > ResultsGui             cinemática de los ganadores y tabla de resultados
	  ReplicatedStorage > Assets > UI > NameTag   etiqueta sobre la cabeza (BillboardGui)

	Lo que ya existe no se toca salvo que esté en la lista de regenerar.
]]

local args = ...
local kit = args.Kit
local make, label, img = kit.make, kit.label, kit.img
local corner, border, aspect = kit.corner, kit.border, kit.aspect
local DARK, CREAM_TEXT = kit.DARK, kit.CREAM_TEXT
local log = kit.log

local StarterGui = game:GetService("StarterGui")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

--------------------------------------------------------------------------------
-- ModeVoteGui
--------------------------------------------------------------------------------
local vote = kit.screenGui("ModeVoteGui", { DisplayOrder = 25 })
if vote then
	-- Mismo estilo que los paneles de menú, sin Volver ni Cerrar (la votación se cierra sola)
	local panel = kit.menuPanel(vote, "CHOOSE THE MODE", Vector2.new(980, 653))
	panel:FindFirstChild("Close"):Destroy()
	panel:FindFirstChild("Back"):Destroy()
	kit.icon("Dice", "IconLuckyBlock", {
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.fromScale(0.02, 0.06),
		Size = UDim2.fromScale(0.09, 0.1),
		ZIndex = 4,
		Parent = panel,
	})
	make("Frame", {
		Name = "TimerBox",
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.fromScale(0.98, 0.06),
		Size = UDim2.fromScale(0.1, 0.1),
		BackgroundColor3 = DARK,
		ZIndex = 4,
		Parent = panel,
	}, {
		aspect(1),
		corner(1),
		border(kit.GOLD, 3),
		label("Timer", {
			Size = UDim2.fromScale(1, 1),
			Font = Enum.Font.LuckiestGuy,
			Text = "12",
			TextColor3 = kit.GOLD,
			ZIndex = 5,
		}),
	})
	kit.lightBox("OptionsBack", UDim2.fromScale(0.025, 0.15), UDim2.fromScale(0.95, 0.72), panel)
	make("Frame", {
		Name = "Options",
		Position = UDim2.fromScale(0.045, 0.18),
		Size = UDim2.fromScale(0.91, 0.66),
		BackgroundTransparency = 1,
		Parent = panel,
	}, { kit.list(Enum.FillDirection.Horizontal, 14) })
	label("Hint", {
		Position = UDim2.fromScale(0.025, 0.895),
		Size = UDim2.fromScale(0.95, 0.06),
		Text = "Choose a mode (VIP votes count double)",
		TextColor3 = kit.WHITE_TEXT,
		StrokeThickness = 1.5,
		Parent = panel,
	})
	local templates = make("Folder", { Name = "Templates", Parent = vote })
	-- Tarjeta lisa (las imágenes de tarjeta del pack se deforman al estirarlas)
	make("ImageButton", {
		Name = "ModeCard",
		Size = UDim2.fromScale(0.31, 1),
		BackgroundColor3 = Color3.fromRGB(255, 250, 238),
		Image = "",
		AutoButtonColor = false,
		Visible = false,
		Parent = templates,
	}, {
		corner(0.08),
		border(DARK, 3),
		kit.icon("Icon", nil, {
			AnchorPoint = Vector2.new(0.5, 0),
			Position = UDim2.fromScale(0.5, 0.06),
			Size = UDim2.fromScale(0.5, 0.28),
		}),
		label("Name", {
			AnchorPoint = Vector2.new(0.5, 0),
			Position = UDim2.fromScale(0.5, 0.35),
			Size = UDim2.fromScale(0.9, 0.11),
			Font = Enum.Font.LuckiestGuy,
			StrokeThickness = 2.5,
		}),
		label("Description", {
			AnchorPoint = Vector2.new(0.5, 0),
			Position = UDim2.fromScale(0.5, 0.48),
			Size = UDim2.fromScale(0.86, 0.32),
			TextColor3 = Color3.fromRGB(45, 50, 80),
			TextWrapped = true,
			TextYAlignment = Enum.TextYAlignment.Top,
			StrokeThickness = false,
			MaxTextSize = 15,
		}),
		label("Votes", {
			AnchorPoint = Vector2.new(0.5, 1),
			Position = UDim2.fromScale(0.5, 0.95),
			Size = UDim2.fromScale(0.7, 0.1),
			Font = Enum.Font.LuckiestGuy,
			Text = "0 votes",
			TextColor3 = CREAM_TEXT,
			StrokeThickness = false,
		}),
		make("Frame", {
			Name = "Selected",
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromScale(0.97, 0.98),
			BackgroundTransparency = 1,
			Visible = false,
			ZIndex = 3,
		}, { corner(0.08), make("UIStroke", { Color = kit.GOLD, Thickness = 5 }) }),
		kit.icon("Winner", "IconCrown", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.88, 0.06),
			Size = UDim2.fromScale(0.28, 0.2),
			Visible = false,
			ZIndex = 4,
		}),
	})
	vote.Parent = StarterGui
end

--------------------------------------------------------------------------------
-- ResultsGui
--------------------------------------------------------------------------------
local results = kit.screenGui("ResultsGui", { DisplayOrder = 60, IgnoreGuiInset = true })
if results then
	make("Frame", {
		Name = "Transition",
		Size = UDim2.fromScale(1.1, 1),
		Position = UDim2.fromScale(-1.1, 0),
		BackgroundColor3 = DARK,
		BorderSizePixel = 0,
		Visible = false,
		ZIndex = 20,
		Parent = results,
	}, {
		kit.icon("Logo", "IconBlindfold", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromScale(0.16, 0.16),
			ZIndex = 21,
		}),
	})
	aspect(1).Parent = results.Transition.Logo
	make("Frame", {
		Name = "Letterbox",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Visible = false,
		ZIndex = 10,
		Parent = results,
	}, {
		make("Frame", {
			Name = "Top",
			Size = UDim2.fromScale(1, 0.12),
			BackgroundColor3 = Color3.new(0, 0, 0),
			BorderSizePixel = 0,
			ZIndex = 10,
		}),
		make("Frame", {
			Name = "Bottom",
			AnchorPoint = Vector2.new(0, 1),
			Position = UDim2.fromScale(0, 1),
			Size = UDim2.fromScale(1, 0.2),
			BackgroundColor3 = Color3.new(0, 0, 0),
			BorderSizePixel = 0,
			ZIndex = 10,
		}),
		label("Title", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.06),
			Size = UDim2.fromScale(0.8, 0.08),
			Font = Enum.Font.LuckiestGuy,
			Text = "SURVIVORS WIN!",
			StrokeThickness = 3,
			ZIndex = 11,
		}),
		label("Subtitle", {
			AnchorPoint = Vector2.new(0.5, 0),
			Position = UDim2.fromScale(0.5, 0.82),
			Size = UDim2.fromScale(0.7, 0.05),
			Text = "",
			ZIndex = 11,
		}),
		label("Names", {
			AnchorPoint = Vector2.new(0.5, 0),
			Position = UDim2.fromScale(0.5, 0.88),
			Size = UDim2.fromScale(0.8, 0.06),
			Font = Enum.Font.LuckiestGuy,
			Text = "",
			TextColor3 = kit.GOLD,
			ZIndex = 11,
		}),
	})

	local summary = make("ImageLabel", {
		Name = "Summary",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.52),
		Size = UDim2.fromScale(0.62, 0.74),
		BackgroundTransparency = 1,
		Image = img("PanelResults"),
		Visible = false,
		ZIndex = 5,
		Parent = results,
	}, {
		aspect(4 / 3, Enum.DominantAxis.Height),
		make("UISizeConstraint", { MaxSize = Vector2.new(820, 615), MinSize = Vector2.new(420, 315) }),
		label("Title", {
			Position = UDim2.fromScale(0.27, 0.15),
			Size = UDim2.fromScale(0.5, 0.14),
			Font = Enum.Font.LuckiestGuy,
			Text = "RESULTS",
			TextXAlignment = Enum.TextXAlignment.Left,
			StrokeThickness = 3,
		}),
		label("Result", {
			Position = UDim2.fromScale(0.06, 0.365),
			Size = UDim2.fromScale(0.5, 0.1),
			Font = Enum.Font.LuckiestGuy,
			Text = "VICTORY!",
			TextXAlignment = Enum.TextXAlignment.Left,
			StrokeThickness = 3,
		}),
		label("Mode", {
			Position = UDim2.fromScale(0.56, 0.38),
			Size = UDim2.fromScale(0.38, 0.07),
			Text = "Classic · Survivor",
			TextColor3 = CREAM_TEXT,
			TextXAlignment = Enum.TextXAlignment.Right,
			StrokeThickness = false,
		}),
		make("Frame", {
			Name = "Stats",
			Position = UDim2.fromScale(0.06, 0.48),
			Size = UDim2.fromScale(0.42, 0.3),
			BackgroundTransparency = 1,
		}, { kit.list(Enum.FillDirection.Vertical, 4, Enum.HorizontalAlignment.Left, Enum.VerticalAlignment.Top) }),
		make("Frame", {
			Name = "Rewards",
			Position = UDim2.fromScale(0.52, 0.48),
			Size = UDim2.fromScale(0.42, 0.3),
			BackgroundColor3 = Color3.new(1, 1, 1),
			BackgroundTransparency = 0.4,
		}, {
			corner(0.08),
			kit.padding(6),
			kit.list(Enum.FillDirection.Vertical, 3, Enum.HorizontalAlignment.Left, Enum.VerticalAlignment.Top),
		}),
		make("Frame", {
			Name = "Total",
			Position = UDim2.fromScale(0.06, 0.8),
			Size = UDim2.fromScale(0.45, 0.09),
			BackgroundColor3 = DARK,
			BackgroundTransparency = 0.1,
		}, {
			corner(0.5),
			border(Color3.new(1, 1, 1), 2),
			kit.icon("Icon", "IconCoin", { Position = UDim2.fromScale(0.03, 0.08), Size = UDim2.fromScale(0.18, 0.84) }),
			label("Amount", {
				Position = UDim2.fromScale(0.24, 0.12),
				Size = UDim2.fromScale(0.5, 0.76),
				Font = Enum.Font.LuckiestGuy,
				Text = "+0",
				TextColor3 = kit.GOLD,
				TextXAlignment = Enum.TextXAlignment.Left,
			}),
			label("Multiplier", {
				Position = UDim2.fromScale(0.74, 0.2),
				Size = UDim2.fromScale(0.22, 0.6),
				Font = Enum.Font.LuckiestGuy,
				Text = "x2",
				TextColor3 = Color3.fromRGB(140, 255, 160),
				Visible = false,
			}),
		}),
		kit.stripButton("Continue", "ButtonConfirm", nil, "CONTINUE", {
			LabelLeft = 0.3,
			AnchorPoint = Vector2.new(1, 0),
			Position = UDim2.fromScale(0.94, 0.795),
			Size = UDim2.fromScale(0.36, 0.1),
		}),
	})
	for _, item in summary:GetDescendants() do
		if item:IsA("GuiObject") then
			item.ZIndex = math.max(item.ZIndex, 6)
		end
	end

	local templates = make("Folder", { Name = "Templates", Parent = results })
	make("Frame", {
		Name = "StatRow",
		Size = UDim2.new(1, 0, 0, 30),
		BackgroundColor3 = Color3.new(1, 1, 1),
		BackgroundTransparency = 0.4,
		Visible = false,
		ZIndex = 6,
		Parent = templates,
	}, {
		corner(0.3),
		kit.icon("Icon", nil, { Position = UDim2.fromOffset(4, 3), Size = UDim2.fromOffset(24, 24), ZIndex = 7 }),
		label("Label", {
			Position = UDim2.fromOffset(34, 0),
			Size = UDim2.new(0.6, -34, 1, 0),
			TextColor3 = CREAM_TEXT,
			TextXAlignment = Enum.TextXAlignment.Left,
			StrokeThickness = false,
			MaxTextSize = 18,
			ZIndex = 7,
		}),
		label("Value", {
			AnchorPoint = Vector2.new(1, 0),
			Position = UDim2.new(1, -8, 0, 0),
			Size = UDim2.new(0.4, 0, 1, 0),
			Font = Enum.Font.LuckiestGuy,
			TextColor3 = CREAM_TEXT,
			TextXAlignment = Enum.TextXAlignment.Right,
			StrokeThickness = false,
			MaxTextSize = 20,
			ZIndex = 7,
		}),
	})
	make("Frame", {
		Name = "RewardRow",
		Size = UDim2.new(1, 0, 0, 24),
		BackgroundTransparency = 1,
		Visible = false,
		ZIndex = 6,
		Parent = templates,
	}, {
		label("Label", {
			Size = UDim2.fromScale(0.7, 1),
			TextColor3 = CREAM_TEXT,
			TextXAlignment = Enum.TextXAlignment.Left,
			StrokeThickness = false,
			MaxTextSize = 16,
			ZIndex = 7,
		}),
		label("Value", {
			AnchorPoint = Vector2.new(1, 0),
			Position = UDim2.fromScale(1, 0),
			Size = UDim2.fromScale(0.3, 1),
			Font = Enum.Font.LuckiestGuy,
			TextColor3 = Color3.fromRGB(60, 160, 70),
			TextXAlignment = Enum.TextXAlignment.Right,
			StrokeThickness = false,
			MaxTextSize = 18,
			ZIndex = 7,
		}),
	})
	results.Parent = StarterGui
end

--------------------------------------------------------------------------------
-- NameTag (ReplicatedStorage > Assets > UI > NameTag)
--------------------------------------------------------------------------------
local assets = ReplicatedStorage:FindFirstChild("Assets") or make("Folder", { Name = "Assets", Parent = ReplicatedStorage })
local ui = assets:FindFirstChild("UI") or make("Folder", { Name = "UI", Parent = assets })
local existingTag = ui:FindFirstChild("NameTag")
if existingTag and kit.rebuild.NameTag then
	existingTag:Destroy()
	existingTag = nil
end
if not existingTag then
	make("BillboardGui", {
		Name = "NameTag",
		Size = UDim2.fromOffset(240, 62),
		StudsOffset = Vector3.new(0, 2.6, 0),
		MaxDistance = 100,
		LightInfluence = 0,
		AlwaysOnTop = false,
		ResetOnSpawn = false,
		Parent = ui,
	}, {
		make("Frame", {
			Name = "Container",
			Size = UDim2.fromScale(1, 1),
			BackgroundTransparency = 1,
		}, {
			kit.icon("TeamIcon", "IconHouse", {
				AnchorPoint = Vector2.new(0, 0.5),
				Position = UDim2.fromScale(0, 0.42),
				Size = UDim2.fromOffset(28, 28),
			}),
			label("PlayerName", {
				Position = UDim2.fromOffset(32, 2),
				Size = UDim2.new(1, -86, 0, 30),
				Font = Enum.Font.LuckiestGuy,
				Text = "Player",
				TextXAlignment = Enum.TextXAlignment.Left,
				StrokeThickness = 2.5,
			}),
			label("TeamLabel", {
				Position = UDim2.fromOffset(32, 32),
				Size = UDim2.new(1, -86, 0, 18),
				Text = "LOBBY",
				TextXAlignment = Enum.TextXAlignment.Left,
				StrokeThickness = 1.5,
			}),
			kit.icon("VipBadge", "IconVip", {
				AnchorPoint = Vector2.new(1, 0),
				Position = UDim2.new(1, 0, 0, 0),
				Size = UDim2.fromOffset(30, 30),
				Visible = false,
			}),
			make("Frame", {
				Name = "Wins",
				AnchorPoint = Vector2.new(1, 0),
				Position = UDim2.new(1, 0, 0, 32),
				Size = UDim2.fromOffset(52, 20),
				BackgroundTransparency = 1,
			}, {
				kit.icon("Icon", "IconTrophy", { Size = UDim2.fromOffset(20, 20) }),
				label("Amount", {
					Position = UDim2.fromOffset(22, 0),
					Size = UDim2.new(1, -22, 1, 0),
					Font = Enum.Font.LuckiestGuy,
					Text = "0",
					TextColor3 = kit.GOLD,
					TextXAlignment = Enum.TextXAlignment.Left,
					StrokeThickness = 1.5,
				}),
			}),
		}),
	})
	table.insert(log, "CREATED ReplicatedStorage.Assets.UI.NameTag")
end

return "ok"
