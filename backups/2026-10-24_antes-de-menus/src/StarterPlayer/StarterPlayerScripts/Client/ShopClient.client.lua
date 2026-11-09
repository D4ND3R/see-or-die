--!strict
--[[
	ShopClient
	Tipo: LocalScript
	Ruta: StarterPlayer > StarterPlayerScripts > Client > ShopClient

	Tienda (botón "Tienda" del menú, solo en el lobby). Pestañas:
	  · Diaria: 6 ofertas que cambian cada día (00:00 UTC). Con monedas, con Robux o con
	    ambos según la rareza; lo que también se vende en otro sitio sale con descuento.
	  · Habilidades: giros normal (monedas) y premium (Robux) de superviviente y de ciego.
	  · Skins: giro normal y premium de skins.
	  · Pases: VIP, 3 Habilidades, Doble capacidad de emotes, Pack de emotes, Monedas x2.
	  · Monedas: paquetes de monedas y multiplicadores temporales.

	Giro: sale un panel con una tira de premios que pasa rápido y se frena en lo que te
	tocó (el premio lo decide el servidor, ShopService). Si ya lo tenías, te devuelve
	monedas.

	GUI en StarterGui > ShopGui (editable en Studio):
	  Panel
	    Title · Close · Coins (Icon, Amount) · Notice (Icon, Text)
	    Tabs > Daily / Abilities / Skins / Passes / Currency (con Label)
	    Pages > Daily (Timer, Grid) · Abilities (Grid) · Skins (Grid) · Passes (Grid) · Currency (Grid)
	  Spin (capa del giro)
	    Window > Reel · Marker · Title · Result (Icon, Name, Rarity, Extra, Ok > Label)
	  Templates > DailyCard · SpinCard · PassCard · ProductCard · ReelCard
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Modules = Shared:WaitForChild("Modules")
local Controllers = Shared:WaitForChild("Controllers")
local ShopConfig = require(Modules:WaitForChild("ShopConfig"))
local AbilitiesConfig = require(Modules:WaitForChild("AbilitiesConfig"))
local SkinsConfig = require(Modules:WaitForChild("SkinsConfig"))
local AssetIds = require(Modules:WaitForChild("AssetIds"))
local Rarity = require(Modules:WaitForChild("Rarity"))
local DataController = require(Controllers:WaitForChild("DataController"))
local PanelController = require(Controllers:WaitForChild("PanelController"))
local SfxController = require(Controllers:WaitForChild("SfxController"))
local UiVfxController = require(Controllers:WaitForChild("UiVfxController"))
local ShopRemote = Shared:WaitForChild("Remotes"):WaitForChild("ShopRemote") :: RemoteFunction

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

local shopGui = playerGui:WaitForChild("ShopGui", 30)
local menuGui = playerGui:WaitForChild("MenuGui", 30)
if not shopGui or not menuGui then
	warn("[ShopClient] Faltan StarterGui > ShopGui o MenuGui.")
	return
end

local panel = shopGui:WaitForChild("Panel") :: GuiObject
local spinLayer = shopGui:WaitForChild("Spin") :: GuiObject
local templates = shopGui:WaitForChild("Templates")
local tabs = panel:WaitForChild("Tabs")
local pages = panel:WaitForChild("Pages")
local notice = panel:FindFirstChild("Notice")
local coinsFrame = panel:FindFirstChild("Coins")
local closeButton = panel:FindFirstChild("Close")
local shopButton = menuGui:WaitForChild("Menu"):WaitForChild("ShopButton") :: GuiButton

for _, template in templates:GetChildren() do
	if template:IsA("GuiObject") then
		template.Visible = false
	end
end
spinLayer.Visible = false

local TAB_ORDER = { "Daily", "Abilities", "Skins", "Passes", "Currency" }
local OWNED_KIND = { Ability = "Abilities", Skin = "Skins", Emote = "Emotes", Weapon = "Weapons" }
local KIND_NAMES = { Ability = "Habilidad", Skin = "Skin", Emote = "Emote", Weapon = "Arma" }
local REEL_LENGTH = 42
local REEL_RESULT = 36
local SPIN_TIME = 5

local currentTab = "Daily"
local shopData: { [string]: any }? = nil
local fetchedAt = 0
local spinning = false
local busy = false

local function text(parent: Instance?, name: string): TextLabel?
	local found = parent and parent:FindFirstChild(name, true)
	return if found and found:IsA("TextLabel") then found else nil
end

local function image(parent: Instance?, name: string): ImageLabel?
	local found = parent and parent:FindFirstChild(name, true)
	return if found and (found:IsA("ImageLabel") or found:IsA("ImageButton")) then found :: any else nil
end

local function setNotice(message: string, isError: boolean)
	if not notice or not notice:IsA("GuiObject") then
		return
	end
	local label = text(notice, "Text")
	if label then
		label.Text = message
		label.TextColor3 = if isError then Color3.fromRGB(200, 60, 60) else Color3.fromRGB(60, 70, 115)
	end
	local icon = image(notice, "Icon")
	if icon then
		icon.Image = AssetIds.Images[if isError then "IconWarning" else "IconInfo"] or ""
	end
end

local function formatNumber(value: number): string
	local textValue = tostring(math.floor(value))
	local result = textValue:reverse():gsub("(%d%d%d)", "%1."):reverse()
	return (result:gsub("^%.", ""))
end

local function formatTime(seconds: number): string
	seconds = math.max(0, math.floor(seconds))
	return ("%02d:%02d:%02d"):format(seconds // 3600, (seconds % 3600) // 60, seconds % 60)
end

local function clearGrid(grid: Instance)
	for _, child in grid:GetChildren() do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end
end

local function feedback(ok: boolean, message: string?, at: GuiObject?)
	if ok then
		SfxController.Play("Purchase", { Group = "Ui" })
		if at then
			UiVfxController.Burst("PurchaseSuccess", at, { Scale = 26 })
		end
		setNotice(message or "¡Comprado!", false)
	else
		SfxController.Play("UIDenied", { Group = "Ui" })
		if at then
			UiVfxController.Burst("PurchaseDenied", at, { Scale = 22 })
			UiVfxController.Shake(at)
		end
		setNotice(message or "No se pudo comprar", true)
	end
end

local function invoke(...: any): (boolean, any)
	local ok, success, result = pcall(ShopRemote.InvokeServer, ShopRemote, ...)
	if not ok then
		return false, "Error de conexión"
	end
	return success == true, result
end

local function setPrice(button: Instance?, iconKey: string, amount: string)
	local icon = image(button, "Icon")
	if icon then
		icon.Image = AssetIds.Images[iconKey] or ""
	end
	local label = text(button, "Amount")
	if label then
		label.Text = amount
	end
end

--------------------------------------------------------------------------------
-- Giro (animación)
--------------------------------------------------------------------------------
type ReelItem = { Id: string, Name: string, Rarity: string, Icon: string, Swatch: Color3? }

local function reelInfo(kind: string, id: string): ReelItem?
	if kind == "Ability" then
		local ability = AbilitiesConfig.Abilities[id]
		if ability then
			return { Id = id, Name = ability.Name, Rarity = ability.Rarity, Icon = ability.Icon }
		end
	elseif kind == "Skin" then
		local skin = SkinsConfig[id]
		if skin then
			return { Id = id, Name = skin.Name, Rarity = skin.Rarity, Icon = "IconTrail", Swatch = skin.Swatch }
		end
	end
	return nil
end

local function fillCard(card: GuiObject, item: ReelItem)
	local rarity = Rarity.Get(item.Rarity)
	if card:IsA("ImageLabel") or card:IsA("ImageButton") then
		(card :: ImageLabel).Image = AssetIds.Images[rarity.Card] or ""
	end
	local icon = image(card, "Icon")
	if icon then
		icon.Image = AssetIds.Images[item.Icon] or ""
		icon.ImageColor3 = item.Swatch or Color3.new(1, 1, 1)
	end
	local name = text(card, "Name")
	if name then
		name.Text = item.Name
	end
end

local function showResult(result: { [string]: any })
	local resultFrame = spinLayer:FindFirstChild("Result", true)
	if not resultFrame or not resultFrame:IsA("GuiObject") then
		return
	end
	local rarity = Rarity.Get(result.Rarity)
	local icon = image(resultFrame, "Icon")
	if icon then
		icon.Image = AssetIds.Images[result.Icon] or ""
		icon.ImageColor3 = result.Swatch or Color3.new(1, 1, 1)
	end
	local name = text(resultFrame, "Name")
	if name then
		name.Text = result.Name or ""
	end
	local rarityLabel = text(resultFrame, "Rarity")
	if rarityLabel then
		rarityLabel.Text = string.upper(rarity.Name)
		rarityLabel.TextColor3 = rarity.Color
	end
	local extra = text(resultFrame, "Extra")
	if extra then
		extra.Text = if result.Duplicate
			then ("Ya lo tenías: +%d monedas"):format(result.Refund or 0)
			else ("¡Nuevo! Ya está en tu inventario de %s."):format(if result.Kind == "Skin" then "armas" else "habilidades")
	end
	UiVfxController.OpenPanel(resultFrame)
	UiVfxController.Burst("RewardReveal", resultFrame, { Scale = 40 })
	if rarity.Order >= 4 then
		UiVfxController.Burst("CoinGain", resultFrame, { Scale = 34 })
	end
	SfxController.Play("SpinReveal", { Group = "Ui" })
end

local function playSpin(result: { [string]: any })
	if spinning then
		return
	end
	spinning = true
	local window = spinLayer:FindFirstChild("Window", true)
	local reel = window and window:FindFirstChild("Reel")
	local reelTemplate = templates:FindFirstChild("ReelCard")
	local resultFrame = spinLayer:FindFirstChild("Result", true)
	if resultFrame and resultFrame:IsA("GuiObject") then
		resultFrame.Visible = false
	end
	local title = text(spinLayer, "Title")
	if title then
		local spin = ShopConfig.Spins[result.Spin]
		title.Text = if spin then string.upper(spin.Name) else "GIRO"
	end
	spinLayer.Visible = true
	if not window or not reel or not reel:IsA("GuiObject") or not reelTemplate or not reelTemplate:IsA("GuiObject") or not window:IsA("GuiObject") then
		showResult(result)
		spinning = false
		return
	end
	clearGrid(reel)
	local pool: { string } = result.Pool or { result.Id }
	local random = Random.new()
	local cardWidth = reelTemplate.AbsoluteSize.X
	local cardSize = reelTemplate.Size
	for index = 1, REEL_LENGTH do
		local id = if index == REEL_RESULT then result.Id else pool[random:NextInteger(1, #pool)]
		local item = reelInfo(result.Kind, id)
		if not item then
			continue
		end
		local card = reelTemplate:Clone()
		card.Visible = true
		card.LayoutOrder = index
		card.Size = cardSize
		fillCard(card, item)
		card.Parent = reel
	end
	task.wait() -- deja que el layout calcule los tamaños
	local first = reel:FindFirstChildWhichIsA("GuiObject")
	if first then
		cardWidth = first.AbsoluteSize.X
	end
	local layout = reel:FindFirstChildOfClass("UIListLayout")
	local padding = if layout then layout.Padding.Offset else 0
	local step = cardWidth + padding
	local center = window.AbsoluteSize.X / 2
	local jitter = random:NextNumber(-0.3, 0.3) * cardWidth
	local finalX = center - (REEL_RESULT - 0.5) * step + padding / 2 + jitter
	reel.Position = UDim2.new(0, center, reel.Position.Y.Scale, reel.Position.Y.Offset)
	local tween = TweenService:Create(reel, TweenInfo.new(SPIN_TIME, Enum.EasingStyle.Quint, Enum.EasingDirection.Out), {
		Position = UDim2.new(0, finalX, reel.Position.Y.Scale, reel.Position.Y.Offset),
	})
	local lastIndex = -1
	local connection = RunService.RenderStepped:Connect(function()
		local index = math.floor((center - reel.Position.X.Offset) / step)
		if index ~= lastIndex then
			lastIndex = index
			SfxController.Play("SpinTick", { Group = "Ui" })
		end
	end)
	tween:Play()
	tween.Completed:Wait()
	connection:Disconnect()
	showResult(result)
	spinning = false
end

--------------------------------------------------------------------------------
-- Páginas
--------------------------------------------------------------------------------
local function pageGrid(pageName: string): Instance?
	local page = pages:FindFirstChild(pageName)
	return page and page:FindFirstChild("Grid")
end

local function renderDaily()
	local grid = pageGrid("Daily")
	local template = templates:FindFirstChild("DailyCard")
	if not grid or not template or not shopData then
		return
	end
	clearGrid(grid)
	local profile = DataController.Get()
	for _, item in shopData.Daily or {} do
		local card = template:Clone() :: GuiObject
		card.Name = "Daily" .. item.Slot
		card.LayoutOrder = item.Slot
		card.Visible = true
		local rarity = Rarity.Get(item.Rarity)
		if card:IsA("ImageLabel") or card:IsA("ImageButton") then
			(card :: ImageLabel).Image = AssetIds.Images[rarity.Card] or ""
		end
		local icon = image(card, "Icon")
		if icon then
			icon.Image = AssetIds.Images[item.Icon] or ""
			icon.ImageColor3 = item.Swatch or Color3.new(1, 1, 1)
		end
		local name = text(card, "Name")
		if name then
			name.Text = item.Name
		end
		local kind = text(card, "Kind")
		if kind then
			kind.Text = ("%s · %s"):format(KIND_NAMES[item.Kind] or item.Kind, rarity.Name)
			kind.TextColor3 = rarity.Color
		end
		local owned = DataController.Owns(OWNED_KIND[item.Kind], item.Id)
		local ownedLabel = card:FindFirstChild("Owned")
		if ownedLabel and ownedLabel:IsA("GuiObject") then
			ownedLabel.Visible = owned
		end
		local coinButton = card:FindFirstChild("CoinButton")
		if coinButton and coinButton:IsA("GuiButton") then
			coinButton.Visible = item.Coins ~= nil and not owned
			if item.Coins then
				setPrice(coinButton, "IconCoin", formatNumber(item.Coins))
				local canAfford = (profile.Coins or 0) >= item.Coins
				if coinButton:IsA("ImageButton") then
					coinButton.ImageTransparency = if canAfford then 0 else 0.4
				end
			end
			UiVfxController.BindButton(coinButton, { Sound = false })
			coinButton.Activated:Connect(function()
				if busy then
					return
				end
				busy = true
				local ok, reason = invoke("BuyDaily", item.Slot, "Coins")
				busy = false
				feedback(ok, if ok then ("¡%s es tuyo!"):format(item.Name) else reason, coinButton)
			end)
		end
		local robuxButton = card:FindFirstChild("RobuxButton")
		if robuxButton and robuxButton:IsA("GuiButton") then
			robuxButton.Visible = item.Robux ~= nil and not owned
			if item.Robux then
				setPrice(robuxButton, "IconRobux", tostring(item.Robux))
				local original = text(robuxButton, "Original")
				if original then
					original.Visible = item.RobuxOriginal ~= nil
					original.Text = if item.RobuxOriginal then ("<s>%d</s>"):format(item.RobuxOriginal) else ""
				end
			end
			UiVfxController.BindButton(robuxButton, { Sound = false })
			robuxButton.Activated:Connect(function()
				if busy then
					return
				end
				busy = true
				local ok, reason = invoke("BuyDaily", item.Slot, "Robux")
				busy = false
				if ok then
					setNotice(reason or "Completa la compra en la ventana de Roblox", false)
				else
					feedback(false, reason, robuxButton)
				end
			end)
		end
		card.Parent = grid
	end
end

local function renderSpins(pageName: string, order: { string })
	local grid = pageGrid(pageName)
	local template = templates:FindFirstChild("SpinCard")
	if not grid or not template then
		return
	end
	clearGrid(grid)
	for index, spinKey in order do
		local spin = ShopConfig.Spins[spinKey]
		local card = template:Clone() :: GuiObject
		card.Name = spinKey
		card.LayoutOrder = index
		card.Visible = true
		if card:IsA("ImageLabel") or card:IsA("ImageButton") then
			(card :: ImageLabel).Image = AssetIds.Images[spin.Card] or ""
		end
		local icon = image(card, "Icon")
		if icon then
			icon.Image = AssetIds.Images[spin.Icon] or ""
		end
		local name = text(card, "Name")
		if name then
			name.Text = string.upper(spin.Name)
		end
		local odds = text(card, "Odds")
		if odds then
			local table_ = (ShopConfig.Odds :: any)[spin.Odds]
			local parts = {}
			for _, rarityId in Rarity.Order do
				if (table_[rarityId] or 0) > 0 then
					table.insert(parts, ('<font color="#%s">%s %d%%</font>'):format(Rarity.Get(rarityId).Color:ToHex(), Rarity.Get(rarityId).Name, table_[rarityId]))
				end
			end
			odds.RichText = true
			odds.Text = table.concat(parts, " · ")
		end
		local buy = card:FindFirstChild("Buy")
		if buy and buy:IsA("GuiButton") then
			if spin.Coins then
				setPrice(buy, "IconCoin", formatNumber(spin.Coins))
			else
				local product = if spin.Product then ShopConfig.Products[spin.Product] else nil
				setPrice(buy, "IconRobux", tostring(product and product.Robux or 0))
			end
			UiVfxController.BindButton(buy, { Sound = false })
			buy.Activated:Connect(function()
				if busy or spinning then
					return
				end
				busy = true
				local ok, result = invoke("Spin", spinKey)
				busy = false
				if not ok then
					feedback(false, result, buy)
					return
				end
				if spin.Coins then
					SfxController.Play("Purchase", { Group = "Ui" })
					task.spawn(playSpin, result)
				else
					-- Premium: el resultado llega cuando se confirma la compra (SpinResult)
					setNotice(if type(result) == "string" then result else "Completa la compra en la ventana de Roblox", false)
				end
			end)
		end
		card.Parent = grid
	end
end

local function renderPasses()
	local grid = pageGrid("Passes")
	local template = templates:FindFirstChild("PassCard")
	if not grid or not template then
		return
	end
	clearGrid(grid)
	for index, passKey in ShopConfig.GamepassOrder do
		local pass = ShopConfig.Gamepasses[passKey]
		local card = template:Clone() :: GuiObject
		card.Name = passKey
		card.LayoutOrder = index
		card.Visible = true
		local icon = image(card, "Icon")
		if icon then
			icon.Image = AssetIds.Images[pass.Icon] or ""
		end
		local name = text(card, "Name")
		if name then
			name.Text = string.upper(pass.Name)
		end
		local perks = text(card, "Perks")
		if perks then
			perks.Text = "• " .. table.concat(pass.Perks, "\n• ")
		end
		local owned = DataController.HasPass(passKey)
		local ownedLabel = card:FindFirstChild("Owned")
		if ownedLabel and ownedLabel:IsA("GuiObject") then
			ownedLabel.Visible = owned
		end
		local buy = card:FindFirstChild("Buy")
		if buy and buy:IsA("GuiButton") then
			buy.Visible = not owned
			setPrice(buy, "IconRobux", tostring(pass.Robux))
			UiVfxController.BindButton(buy, { Sound = false })
			buy.Activated:Connect(function()
				if busy then
					return
				end
				busy = true
				local ok, reason = invoke("BuyPass", passKey)
				busy = false
				if ok then
					setNotice(reason or "Completa la compra en la ventana de Roblox", false)
					if reason then
						feedback(true, reason, buy)
					end
				else
					feedback(false, reason, buy)
				end
			end)
		end
		card.Parent = grid
	end
end

local function renderCurrency()
	local grid = pageGrid("Currency")
	local template = templates:FindFirstChild("ProductCard")
	if not grid or not template then
		return
	end
	clearGrid(grid)
	for index, productKey in ShopConfig.CurrencyOrder do
		local product = ShopConfig.Products[productKey]
		local card = template:Clone() :: GuiObject
		card.Name = productKey
		card.LayoutOrder = index
		card.Visible = true
		local icon = image(card, "Icon")
		if icon then
			icon.Image = AssetIds.Images[product.Icon] or ""
		end
		local name = text(card, "Name")
		if name then
			name.Text = string.upper(product.Name)
		end
		local buy = card:FindFirstChild("Buy")
		if buy and buy:IsA("GuiButton") then
			setPrice(buy, "IconRobux", tostring(product.Robux))
			UiVfxController.BindButton(buy, { Sound = false })
			buy.Activated:Connect(function()
				if busy then
					return
				end
				busy = true
				local ok, reason = invoke("BuyProduct", productKey)
				busy = false
				if ok then
					setNotice(reason or "Completa la compra en la ventana de Roblox", false)
					if reason then
						feedback(true, reason, buy)
					end
				else
					feedback(false, reason, buy)
				end
			end)
		end
		card.Parent = grid
	end
end

local function renderCoins()
	local amount = text(coinsFrame, "Amount")
	if amount then
		amount.Text = formatNumber(DataController.Get().Coins or 0)
	end
end

local function renderTab()
	for _, tabName in TAB_ORDER do
		local page = pages:FindFirstChild(tabName)
		if page and page:IsA("GuiObject") then
			page.Visible = tabName == currentTab
		end
		local tab = tabs:FindFirstChild(tabName)
		if tab and tab:IsA("ImageButton") then
			tab.ImageTransparency = if tabName == currentTab then 0 else 0.45
		end
	end
	if currentTab == "Daily" then
		renderDaily()
	elseif currentTab == "Abilities" then
		renderSpins("Abilities", ShopConfig.SpinOrder.Abilities)
	elseif currentTab == "Skins" then
		renderSpins("Skins", ShopConfig.SpinOrder.Skins)
	elseif currentTab == "Passes" then
		renderPasses()
	elseif currentTab == "Currency" then
		renderCurrency()
	end
	renderCoins()
end

local function fetch()
	local ok, data = invoke("GetShop")
	if ok and type(data) == "table" then
		shopData = data
		fetchedAt = os.clock()
	end
end

--------------------------------------------------------------------------------
-- Conexiones
--------------------------------------------------------------------------------
PanelController.Register("Shop", panel, function()
	setNotice("Las compras con Robux se confirman en la ventana de Roblox.", false)
	task.spawn(function()
		fetch()
		renderTab()
	end)
	renderTab()
end)
PanelController.LobbyOnly("Shop")

UiVfxController.BindButton(shopButton)
shopButton.Activated:Connect(function()
	PanelController.Toggle("Shop")
end)
if closeButton and closeButton:IsA("GuiButton") then
	UiVfxController.BindButton(closeButton, { Sound = false })
	closeButton.Activated:Connect(function()
		PanelController.Close("Shop")
	end)
end
for _, tabName in TAB_ORDER do
	local tab = tabs:FindFirstChild(tabName)
	if tab and tab:IsA("GuiButton") then
		UiVfxController.BindButton(tab, { Sound = false })
		tab.Activated:Connect(function()
			if tabName == currentTab then
				return
			end
			currentTab = tabName
			SfxController.Play("UITab", { Group = "Ui" })
			UiVfxController.Burst("TabSwitch", tab, { Scale = 26 })
			renderTab()
		end)
	end
end

local resultOk = spinLayer:FindFirstChild("Ok", true)
if resultOk and resultOk:IsA("GuiButton") then
	UiVfxController.BindButton(resultOk)
	resultOk.Activated:Connect(function()
		if spinning then
			return
		end
		local resultFrame = spinLayer:FindFirstChild("Result", true)
		if resultFrame and resultFrame:IsA("GuiObject") then
			resultFrame.Visible = false
		end
		spinLayer.Visible = false
		renderTab()
	end)
end

DataController.On("SpinResult", function(result)
	if type(result) == "table" then
		task.spawn(playSpin, result)
	end
end)

DataController.Changed:Connect(function()
	if PanelController.IsOpen("Shop") and not spinning then
		renderTab()
	end
end)

-- Reloj de la tienda diaria
task.spawn(function()
	while true do
		task.wait(1)
		if not PanelController.IsOpen("Shop") or not shopData then
			continue
		end
		local left = (shopData.ResetIn or 0) - (os.clock() - fetchedAt)
		local daily = pages:FindFirstChild("Daily")
		local timer = text(daily, "Timer")
		if timer then
			timer.Text = "Nueva tienda en " .. formatTime(left)
		end
		if left <= 0 then
			fetch()
			renderTab()
		end
	end
end)
