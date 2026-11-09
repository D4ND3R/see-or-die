--[[
	build_ui_v4.luau
	Se ejecuta a través de tools/ui/run.luau (recibe { Kit = kit }), modo Edit, DESPUÉS de
	subir los scripts (lee Settings > ShopConfig, RarityConfig y LeaderboardsConfig).

	Crea (si no existe):
	  StarterGui > LeaderboardGui   tablas globales (LeaderboardClient)
	Y cambia lo que ya existe sin rehacerlo (atributo LayoutVersion = 4; bórralo para
	repetirlo):
	  HudGui        sin barra de energía; vida abajo en el centro; barra de habilidades en
	                vertical a la derecha; botón del arma (WeaponSlot, tecla C) abajo a la
	                izquierda; avisos en cuadrícula
	  RoundGui      reloj (Clock) en lugar de la barra del tiempo, donde estaba
	  HotbarGui     se borra (lo sustituye WeaponSlot)
	  MenuGui       MENU y SHOP dentro de una cuadrícula (crecen desde el centro); mosaicos
	                del MENÚ anclados al centro; STATS abre LEADERBOARDS
	  MainMenuGui   botones colocados sin lista (crecen desde el centro)
	  Pestañas, huecos equipados y cartas de modo: de lista a cuadrícula (al crecer no
	                empujan a los vecinos)
	  ShopGui       tarjetas fijas de giros, pases y paquetes (atributos SpinId, PassId,
	                ProductId): se editan aquí en Studio
	  Iconos        la tuerca de los ajustes pasa a ser un engranaje (IconGear)
	  VFX           fuera los emisores con la textura de remolino ("swirl")
]]

local args = ...
local kit = args.Kit
local make, label = kit.make, kit.label
local corner, border = kit.corner, kit.border
local DARK = kit.DARK
local log = kit.log

local StarterGui = game:GetService("StarterGui")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local VERSION = 4
local Settings = ReplicatedStorage:WaitForChild("Settings")
local ShopConfig = require(Settings:WaitForChild("ShopConfig"))
local RarityConfig = require(Settings:WaitForChild("RarityConfig"))
local LeaderboardsConfig = require(Settings:WaitForChild("LeaderboardsConfig"))

local function needsPatch(screen: Instance?): boolean
	return screen ~= nil and (screen:GetAttribute("LayoutVersion") or 1) < VERSION
end

local function done(screen: Instance, what: string)
	screen:SetAttribute("LayoutVersion", VERSION)
	table.insert(log, "PATCH   StarterGui." .. screen.Name .. " (" .. what .. ")")
end

local function setAnim(gui: Instance?, spec: string)
	if gui then
		gui:SetAttribute("Anim", spec)
	end
end

-- UIListLayout → UIGridLayout equivalente (todas las celdas del tamaño de cellSize).
-- En una cuadrícula, al crecer un botón crece desde el centro de su celda y no empuja.
local function listToGrid(container: Instance?, cellSize: UDim2?, maxCells: number?)
	if not container then
		return
	end
	local list = container:FindFirstChildOfClass("UIListLayout")
	if not list then
		return
	end
	local size = cellSize
	if not size then
		for _, child in container:GetChildren() do
			if child:IsA("GuiObject") then
				size = child.Size
				break
			end
		end
	end
	if not size then
		return
	end
	local horizontal = list.FillDirection == Enum.FillDirection.Horizontal
	local grid = make("UIGridLayout", {
		CellSize = size,
		CellPadding = if horizontal then UDim2.new(0, list.Padding.Offset, 0, 0) else UDim2.new(0, 0, 0, list.Padding.Offset),
		FillDirection = Enum.FillDirection.Horizontal,
		FillDirectionMaxCells = if horizontal then (maxCells or 0) else 1,
		HorizontalAlignment = list.HorizontalAlignment,
		VerticalAlignment = list.VerticalAlignment,
		SortOrder = list.SortOrder,
	})
	list:Destroy()
	grid.Parent = container
	table.insert(log, "GRID    " .. container:GetFullName())
end

-- Re-ancla un elemento al centro sin moverlo (con Position y Size en escala)
local function anchorCenter(gui: Instance)
	if not gui:IsA("GuiObject") then
		return
	end
	local anchor = gui.AnchorPoint
	local offset = Vector2.new(0.5, 0.5) - anchor
	gui.Position = gui.Position + UDim2.new(gui.Size.X.Scale * offset.X, gui.Size.X.Offset * offset.X, gui.Size.Y.Scale * offset.Y, gui.Size.Y.Offset * offset.Y)
	gui.AnchorPoint = Vector2.new(0.5, 0.5)
end

--------------------------------------------------------------------------------
-- HudGui
--------------------------------------------------------------------------------
local hud = StarterGui:FindFirstChild("HudGui")
if needsPatch(hud) then
	local stamina = hud:FindFirstChild("StaminaBar")
	if stamina then
		stamina:Destroy()
	end
	local health = hud:FindFirstChild("HealthBar")
	if health and health:IsA("GuiObject") then
		health.Position = UDim2.new(0.5, -60, 1, -66)
	end
	local status = hud:FindFirstChild("StatusBar")
	if status and status:IsA("GuiObject") then
		status.Position = UDim2.new(0.5, 0, 1, -118)
	end
	local bar = hud:FindFirstChild("AbilityBar")
	if bar and bar:IsA("GuiObject") then
		bar.AnchorPoint = Vector2.new(1, 1)
		bar.Position = UDim2.new(1, -14, 1, -26)
		bar.Size = UDim2.fromOffset(96, 540)
		local list = bar:FindFirstChildOfClass("UIListLayout")
		if list then
			list:Destroy()
		end
		local grid = bar:FindFirstChildOfClass("UIGridLayout") or make("UIGridLayout", { Parent = bar })
		grid.CellSize = UDim2.fromOffset(78, 78)
		grid.CellPadding = UDim2.fromOffset(0, 28) -- deja sitio al nombre debajo de cada botón
		grid.FillDirection = Enum.FillDirection.Horizontal
		grid.FillDirectionMaxCells = 1
		grid.HorizontalAlignment = Enum.HorizontalAlignment.Center
		grid.VerticalAlignment = Enum.VerticalAlignment.Bottom
		grid.SortOrder = Enum.SortOrder.LayoutOrder
		-- El arma va aparte (abajo a la izquierda): copia del primer botón de habilidad
		local source = bar:FindFirstChild("Slot1")
		if source and not hud:FindFirstChild("WeaponSlot") then
			local weapon = source:Clone() :: any
			weapon.Name = "WeaponSlot"
			weapon.AnchorPoint = Vector2.new(0, 1)
			weapon.Position = UDim2.new(0, 18, 1, -30)
			weapon.Size = UDim2.fromOffset(78, 78)
			weapon.Visible = false
			weapon:SetAttribute("Entrance", "Left")
			local key = weapon:FindFirstChild("Key")
			if key and key:IsA("TextLabel") then
				key.Text = "C"
			end
			local name = weapon:FindFirstChild("Label")
			if name and name:IsA("TextLabel") then
				name.Text = "Weapon"
			end
			local icon = weapon:FindFirstChild("Icon")
			if icon and icon:IsA("ImageLabel") then
				icon.Image = kit.img("IconSword")
			end
			make("UIStroke", {
				Name = "Equipped",
				Color = DARK,
				Thickness = 3,
				ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
				Parent = weapon,
			})
			if not weapon:FindFirstChildOfClass("UICorner") then
				corner(0.2).Parent = weapon
			end
			weapon.Parent = hud
		end
	end
	local whistle = hud:FindFirstChild("ForcedWhistle")
	if whistle and whistle:IsA("GuiObject") then
		whistle.AnchorPoint = Vector2.new(1, 1)
		whistle.Position = UDim2.new(1, -124, 1, -34)
	end
	local toasts = hud:FindFirstChild("Toasts")
	listToGrid(toasts, UDim2.fromOffset(420, 54))
	done(hud, "sin energía, habilidades en vertical, botón del arma")
end

local hotbar = StarterGui:FindFirstChild("HotbarGui")
if hotbar then
	hotbar:Destroy()
	table.insert(log, "DELETED StarterGui.HotbarGui (lo sustituye HudGui > WeaponSlot)")
end

--------------------------------------------------------------------------------
-- RoundGui: reloj
--------------------------------------------------------------------------------
local round = StarterGui:FindFirstChild("RoundGui")
if needsPatch(round) then
	local timer = round:FindFirstChild("Timer", true)
	if timer and timer:IsA("GuiObject") and not timer:FindFirstChild("Clock") then
		local frame = timer:FindFirstChild("Frame")
		local fill = timer:FindFirstChild("Fill")
		local timeLabel = timer:FindFirstChild("TimeLabel")
		-- El reloj ocupa el sitio del principio de la barra vieja (que se oculta)
		local base = if frame and frame:IsA("GuiObject") then frame else timer
		local position = if base ~= timer then (base :: GuiObject).Position else UDim2.new()
		local heightScale = if base ~= timer then (base :: GuiObject).Size.Y.Scale else 1
		local widthScale = heightScale * timer.AbsoluteSize.Y / math.max(timer.AbsoluteSize.X, 1)
		for _, old in { frame, fill } do
			if old and old:IsA("GuiObject") then
				old.Visible = false
			end
		end
		local clock = make("Frame", {
			Name = "Clock",
			Position = position,
			Size = UDim2.fromScale(widthScale, heightScale),
			BackgroundTransparency = 1,
			ZIndex = 2,
			Parent = timer,
		}, { make("UIAspectRatioConstraint", { AspectRatio = 1 }) })
		kit.icon("Face", "ClockFace", { Size = UDim2.fromScale(1, 1), ZIndex = 2, Parent = clock })
		local sector = make("Frame", {
			Name = "Sector",
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromScale(0.7, 0.7),
			BackgroundTransparency = 1,
			ZIndex = 3,
			Parent = clock,
		})
		local cut = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(0.5, 1),
			NumberSequenceKeypoint.new(0.501, 0),
			NumberSequenceKeypoint.new(1, 0),
		})
		for _, info in { { "Left", 0, 0 }, { "Right", 0.5, -1 } } do
			local half = make("Frame", {
				Name = info[1],
				Position = UDim2.fromScale(info[2], 0),
				Size = UDim2.fromScale(0.5, 1),
				BackgroundTransparency = 1,
				ClipsDescendants = true,
				ZIndex = 3,
				Parent = sector,
			})
			make("Frame", {
				Name = "Disc",
				Position = UDim2.fromScale(info[3], 0),
				Size = UDim2.fromScale(2, 1),
				BackgroundColor3 = Color3.fromRGB(110, 220, 140),
				BackgroundTransparency = 0.12,
				BorderSizePixel = 0,
				ZIndex = 3,
				Parent = half,
			}, { corner(1), make("UIGradient", { Name = "Cut", Transparency = cut, Rotation = 0 }) })
		end
		kit.icon("Ticks", "ClockTicks", { Size = UDim2.fromScale(1, 1), ZIndex = 4, Parent = clock })
		local pivot = make("Frame", {
			Name = "HandPivot",
			Size = UDim2.fromScale(1, 1),
			BackgroundTransparency = 1,
			ZIndex = 5,
			Parent = clock,
		})
		make("Frame", {
			Name = "Hand",
			AnchorPoint = Vector2.new(0.5, 1),
			Position = UDim2.fromScale(0.5, 0.52),
			Size = UDim2.fromScale(0.075, 0.36),
			BackgroundColor3 = DARK,
			BorderSizePixel = 0,
			ZIndex = 5,
			Parent = pivot,
		}, { corner(1), make("UIStroke", { Color = kit.CREAM, Thickness = 1.5, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }) })
		make("Frame", {
			Name = "Cap",
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromScale(0.16, 0.16),
			BackgroundColor3 = Color3.fromRGB(255, 128, 40),
			ZIndex = 6,
			Parent = clock,
		}, { corner(1), border(DARK, 3) })
		-- El texto del tiempo, a la derecha del reloj
		if timeLabel and timeLabel:IsA("GuiObject") then
			timeLabel.Position = UDim2.new(position.X.Scale + widthScale * 1.08, position.X.Offset, position.Y.Scale + heightScale * 0.24, position.Y.Offset)
			timeLabel.Size = UDim2.fromScale(widthScale * 1.5, heightScale * 0.52)
			timeLabel.ZIndex = 3
		end
	end
	done(round, "reloj en lugar de la barra del tiempo")
end

--------------------------------------------------------------------------------
-- MenuGui
--------------------------------------------------------------------------------
local menuGui = StarterGui:FindFirstChild("MenuGui")
if needsPatch(menuGui) then
	local menu = menuGui:FindFirstChild("Menu")
	if menu and menu:IsA("GuiObject") then
		menu.Position = UDim2.new(0, 10, 0.5, -20)
		local big = menu:FindFirstChild("Big") or make("Frame", {
			Name = "Big",
			LayoutOrder = 1,
			Size = UDim2.fromOffset(128, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			BackgroundTransparency = 1,
			Parent = menu,
		}, {
			make("UIGridLayout", {
				CellSize = UDim2.fromOffset(124, 124),
				CellPadding = UDim2.fromOffset(0, 10),
				FillDirection = Enum.FillDirection.Horizontal,
				FillDirectionMaxCells = 1,
				HorizontalAlignment = Enum.HorizontalAlignment.Left,
				SortOrder = Enum.SortOrder.LayoutOrder,
			}),
		})
		for order, name in { "MenuButton", "ShopButton" } do
			local button = menu:FindFirstChild(name)
			if button and button:IsA("GuiObject") then
				button.LayoutOrder = order
				button.Parent = big
			end
		end
		local row = menu:FindFirstChild("Row")
		if row and row:IsA("GuiObject") then
			row.LayoutOrder = 2
		end
	end
	local hub = menuGui:FindFirstChild("Hub")
	local tiles = hub and hub:FindFirstChild("Tiles")
	if tiles then
		for _, tile in tiles:GetChildren() do
			anchorCenter(tile)
		end
		local stats = tiles:FindFirstChild("StatsTile")
		if stats then
			stats:SetAttribute("OpensPanel", "Leaderboards")
		end
	end
	done(menuGui, "MENU/SHOP en cuadrícula, mosaicos centrados, STATS abre LEADERBOARDS")
end

--------------------------------------------------------------------------------
-- MainMenuGui: botones sin lista (anclados al centro)
--------------------------------------------------------------------------------
local mainMenu = StarterGui:FindFirstChild("MainMenuGui")
if needsPatch(mainMenu) then
	local buttons = mainMenu:FindFirstChild("Buttons", true)
	if buttons then
		local list = buttons:FindFirstChildOfClass("UIListLayout")
		if list then
			list:Destroy()
		end
		local y = 0
		for _, name in { "Play", "Settings", "Credits" } do
			local button = buttons:FindFirstChild(name)
			if button and button:IsA("GuiObject") then
				local height = button.Size.Y.Scale
				button.AnchorPoint = Vector2.new(0.5, 0.5)
				button.Position = UDim2.fromScale(0.5, y + height / 2)
				y += height + 0.05
			end
		end
	end
	done(mainMenu, "botones anclados al centro")
end

--------------------------------------------------------------------------------
-- Listas de botones → cuadrículas
--------------------------------------------------------------------------------
local function patchLists(screenName: string, paths: { { string } }, maxCells: number?)
	local screen = StarterGui:FindFirstChild(screenName)
	if not screen or (screen:GetAttribute("GridVersion") or 1) >= VERSION then
		return
	end
	for _, path in paths do
		local current: Instance? = screen
		for _, name in path do
			current = current and current:FindFirstChild(name)
		end
		listToGrid(current, nil, maxCells)
	end
	screen:SetAttribute("GridVersion", VERSION)
end
patchLists("InventoryGui", { { "Panel", "Tabs" }, { "Panel", "Sections", "Survivor", "Equipped" }, { "Panel", "Sections", "Blind", "Equipped" } })
patchLists("ArmoryGui", { { "Panel", "Tabs" } })
patchLists("ShopGui", { { "Panel", "Tabs" } })
-- Cartas de modo (se crean desde la plantilla, con Size 0.29 × 1)
do
	local vote = StarterGui:FindFirstChild("ModeVoteGui")
	if vote and (vote:GetAttribute("GridVersion") or 1) < VERSION then
		local options = vote:FindFirstChild("Options", true)
		local card = vote:FindFirstChild("ModeCard", true)
		listToGrid(options, if card and card:IsA("GuiObject") then card.Size else UDim2.fromScale(0.29, 1))
		local grid = options and options:FindFirstChildOfClass("UIGridLayout")
		if grid then
			grid.HorizontalAlignment = Enum.HorizontalAlignment.Center
			grid.VerticalAlignment = Enum.VerticalAlignment.Center
		end
		vote:SetAttribute("GridVersion", VERSION)
	end
end

--------------------------------------------------------------------------------
-- ShopGui: tarjetas fijas de giros, pases y paquetes
--------------------------------------------------------------------------------
local function text(parent: Instance, name: string): TextLabel?
	local found = parent:FindFirstChild(name, true)
	return if found and found:IsA("TextLabel") then found else nil
end

local function image(parent: Instance, name: string): ImageLabel?
	local found = parent:FindFirstChild(name, true)
	return if found and found:IsA("ImageLabel") then found else nil
end

local function imageKey(key: string?): string
	return if key and pcall(kit.img, key) then kit.img(key) else ""
end

local function oddsText(spin: any): string
	local odds = (ShopConfig.Odds :: any)[spin.Odds] or {}
	local parts = {}
	for _, rarityId in RarityConfig.Order do
		if (odds[rarityId] or 0) > 0 then
			local info = RarityConfig.Get(rarityId)
			table.insert(parts, ('<font color="#%s">%s %d%%</font>'):format(info.Color:ToHex(), info.Name, odds[rarityId]))
		end
	end
	return table.concat(parts, " · ")
end

local shopGui = StarterGui:FindFirstChild("ShopGui")
if shopGui and (shopGui:GetAttribute("StaticVersion") or 1) < VERSION then
	local templates = shopGui:FindFirstChild("Templates")
	local pages = shopGui:FindFirstChild("Pages", true)
	local function place(pageName: string, idAttribute: string, id: string, templateName: string, order: number, fill: (Instance) -> ())
		local page = pages and pages:FindFirstChild(pageName)
		local grid = page and page:FindFirstChild("Grid")
		local template = templates and templates:FindFirstChild(templateName)
		if not grid or not template then
			return
		end
		for _, child in grid:GetChildren() do
			if child:GetAttribute(idAttribute) == id then
				return
			end
		end
		local card = template:Clone() :: any
		card.Name = id
		card.LayoutOrder = order
		card.Visible = true
		card:SetAttribute(idAttribute, id)
		fill(card)
		card.Parent = grid
	end
	for pageName, order in ShopConfig.SpinOrder do
		for index, spinKey in order do
			local spin = ShopConfig.Spins[spinKey]
			place(pageName, "SpinId", spinKey, "SpinCard", index, function(card)
				if (card:IsA("ImageLabel") or card:IsA("ImageButton")) and card:GetAttribute("Styled") ~= true then
					card.Image = imageKey(spin.Card)
				end
				local icon = image(card, "Icon")
				if icon then
					icon.Image = imageKey(spin.Icon)
				end
				local name = text(card, "Name")
				if name then
					name.Text = string.upper(spin.Name)
				end
				local odds = text(card, "Odds")
				if odds then
					odds.RichText = true
					odds.Text = oddsText(spin)
				end
			end)
		end
	end
	for index, passKey in ShopConfig.GamepassOrder do
		local pass = ShopConfig.Gamepasses[passKey]
		place("Passes", "PassId", passKey, "PassCard", index, function(card)
			local icon = image(card, "Icon")
			if icon then
				icon.Image = imageKey(pass.Icon)
			end
			local name = text(card, "Name")
			if name then
				name.Text = string.upper(pass.Name)
			end
			local perks = text(card, "Perks")
			if perks then
				perks.Text = "• " .. table.concat(pass.Perks, "\n• ")
			end
		end)
	end
	for index, productKey in ShopConfig.CurrencyOrder do
		local product = ShopConfig.Products[productKey]
		place("Currency", "ProductId", productKey, "ProductCard", index, function(card)
			local icon = image(card, "Icon")
			if icon then
				icon.Image = imageKey(product.Icon)
			end
			local name = text(card, "Name")
			if name then
				name.Text = string.upper(product.Name)
			end
		end)
	end
	shopGui:SetAttribute("StaticVersion", VERSION)
	table.insert(log, "PATCH   StarterGui.ShopGui (tarjetas fijas de giros, pases y paquetes)")
end

--------------------------------------------------------------------------------
-- LeaderboardGui
--------------------------------------------------------------------------------
local leaderboard = kit.screenGui("LeaderboardGui", { DisplayOrder = 23 })
if leaderboard then
	local panel = kit.menuPanel(leaderboard, kit.crumb("MENU", "LEADERBOARDS"))
	local tabs = make("Frame", {
		Name = "Tabs",
		Position = UDim2.fromScale(0.025, 0.14),
		Size = UDim2.fromScale(0.95, 0.085),
		BackgroundTransparency = 1,
		Parent = panel,
	}, {
		make("UIGridLayout", {
			CellSize = UDim2.new(0.235, 0, 1, 0),
			CellPadding = UDim2.new(0.02, 0, 0, 0),
			HorizontalAlignment = Enum.HorizontalAlignment.Center,
			SortOrder = Enum.SortOrder.LayoutOrder,
		}),
	})
	local colors = { "Gold", "Red", "Orange", "Sky" }
	for index, board in LeaderboardsConfig.Boards do
		local tab = kit.menuTab(board.Id, index, colors[(index - 1) % #colors + 1], board.Title, board.Icon)
		tab:SetAttribute("BoardId", board.Id)
		tab.Parent = tabs
	end
	kit.lightBox("ListBack", UDim2.fromScale(0.025, 0.25), UDim2.fromScale(0.95, 0.6), panel)
	make("ScrollingFrame", {
		Name = "List",
		Position = UDim2.fromScale(0.035, 0.265),
		Size = UDim2.fromScale(0.93, 0.57),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollBarThickness = 6,
		ScrollBarImageColor3 = DARK,
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		ScrollingDirection = Enum.ScrollingDirection.Y,
		Parent = panel,
	}, {
		make("UIGridLayout", {
			CellSize = UDim2.new(1, -14, 0, 46),
			CellPadding = UDim2.fromOffset(0, 6),
			FillDirectionMaxCells = 1,
			HorizontalAlignment = Enum.HorizontalAlignment.Center,
			SortOrder = Enum.SortOrder.LayoutOrder,
		}),
		make("UIPadding", { PaddingTop = UDim.new(0, 6), PaddingBottom = UDim.new(0, 8) }),
	})
	local footer = make("Frame", {
		Name = "Footer",
		Position = UDim2.fromScale(0.025, 0.87),
		Size = UDim2.fromScale(0.95, 0.1),
		BackgroundTransparency = 1,
		Parent = panel,
	})
	label("Status", {
		Size = UDim2.fromScale(0.45, 1),
		Text = "Loading…",
		TextColor3 = kit.WHITE_TEXT,
		TextXAlignment = Enum.TextXAlignment.Left,
		StrokeThickness = 1.5,
		Parent = footer,
	})
	local mine = make("Frame", {
		Name = "Mine",
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.fromScale(1, 0.5),
		Size = UDim2.fromScale(0.5, 0.9),
		BackgroundColor3 = DARK,
		BackgroundTransparency = 0.25,
		Parent = footer,
	}, { corner(1), border(kit.GOLD, 2) })
	kit.icon("Icon", "IconTrophy", {
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 6, 0.5, 0),
		Size = UDim2.fromScale(0.16, 1),
		Parent = mine,
	})
	make("UIAspectRatioConstraint", { AspectRatio = 1, Parent = mine:FindFirstChild("Icon") })
	label("Text", {
		Position = UDim2.fromScale(0.2, 0.15),
		Size = UDim2.fromScale(0.76, 0.7),
		Font = Enum.Font.LuckiestGuy,
		Text = "YOUR WINS: 0",
		TextColor3 = kit.GOLD,
		StrokeThickness = 2,
		Parent = mine,
	})
	local templates = make("Folder", { Name = "Templates", Parent = leaderboard })
	local row = make("Frame", {
		Name = "Row",
		Size = UDim2.new(1, -14, 0, 46),
		BackgroundColor3 = Color3.new(1, 1, 1),
		Visible = false,
		Parent = templates,
	}, {
		kit.gradient(Color3.fromRGB(255, 250, 240), Color3.fromRGB(255, 228, 196)),
		corner(0.3),
		border(Color3.fromRGB(255, 196, 140), 2),
	})
	make("Frame", {
		Name = "Highlight",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Visible = false,
		ZIndex = 3,
		Parent = row,
	}, { corner(0.3), make("UIStroke", { Color = kit.GOLD, Thickness = 3 }) })
	label("Rank", {
		Position = UDim2.fromScale(0.02, 0.15),
		Size = UDim2.fromScale(0.12, 0.7),
		Font = Enum.Font.LuckiestGuy,
		Text = "#1",
		StrokeThickness = 2,
		ZIndex = 2,
		Parent = row,
	})
	make("ImageLabel", {
		Name = "Avatar",
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.fromScale(0.15, 0.5),
		Size = UDim2.fromScale(0.8, 0.8),
		BackgroundColor3 = Color3.fromRGB(220, 228, 255),
		ZIndex = 2,
		Parent = row,
	}, { make("UIAspectRatioConstraint", { AspectRatio = 1, DominantAxis = Enum.DominantAxis.Height }), corner(1), border(DARK, 2) })
	label("Name", {
		Position = UDim2.fromScale(0.25, 0.15),
		Size = UDim2.fromScale(0.5, 0.7),
		Text = "Player",
		TextColor3 = kit.CREAM_TEXT,
		TextXAlignment = Enum.TextXAlignment.Left,
		StrokeThickness = false,
		ZIndex = 2,
		Parent = row,
	})
	label("Value", {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.fromScale(0.97, 0.15),
		Size = UDim2.fromScale(0.22, 0.7),
		Font = Enum.Font.LuckiestGuy,
		Text = "0",
		TextXAlignment = Enum.TextXAlignment.Right,
		StrokeThickness = 2,
		ZIndex = 2,
		Parent = row,
	})
	leaderboard.Parent = StarterGui
end

--------------------------------------------------------------------------------
-- Engranaje en vez de tuerca
--------------------------------------------------------------------------------
do
	local nut = kit.img("IconNut")
	local gear = kit.img("IconGear")
	local count = 0
	for _, root in { StarterGui, game:GetService("ReplicatedFirst"), ReplicatedStorage, workspace } do
		for _, item in root:GetDescendants() do
			if (item:IsA("ImageLabel") or item:IsA("ImageButton")) and item.Image == nut then
				item.Image = gear
				count += 1
			end
		end
	end
	if count > 0 then
		table.insert(log, ("PATCH   %d imágenes de la tuerca → engranaje"):format(count))
	end
end

--------------------------------------------------------------------------------
-- Sin remolinos
--------------------------------------------------------------------------------
do
	local swirl = "rbxassetid://" .. tostring(kit.vfxTexture("swirl"))
	local count = 0
	local vfx = ReplicatedStorage:FindFirstChild("Assets")
	for _, item in (if vfx then vfx:GetDescendants() else {}) do
		if (item:IsA("ParticleEmitter") or item:IsA("Beam") or item:IsA("Trail")) and string.find(item.Texture, tostring(kit.vfxTexture("swirl")), 1, true) then
			item:Destroy()
			count += 1
		end
	end
	if count > 0 then
		table.insert(log, ("PATCH   %d emisores de remolino borrados (%s)"):format(count, swirl))
	end
end
