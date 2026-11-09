--!strict
--[[
	ShopClient
	Tipo: LocalScript
	Ruta: StarterPlayer > StarterPlayerScripts > Client > ShopClient

	Tienda (botón "Tienda" de la izquierda o del MENÚ, solo en el lobby). Pestañas:
	  · Diaria: 6 ofertas que cambian cada día (00:00 UTC). Con monedas, con Robux o con
	    ambos según la rareza; lo que también se vende en otro sitio sale con descuento.
	  · Rolls: todos los giros, normal (monedas) y premium (Robux): habilidades de
	    superviviente y de ciego, armas, skins y emotes.
	  · Pases: VIP, 3 Habilidades, Doble capacidad de emotes, 3 packs de emotes, Monedas x2.
	  · Monedas: paquetes de monedas y multiplicadores temporales.

	Giro: sale un panel con una tira de premios que pasa rápido y se frena en lo que te
	tocó (el premio lo decide el servidor, ShopService). Si ya lo tenías, te devuelve
	monedas.

	GUI en StarterGui > ShopGui (editable en Studio):
	  Panel
	    Title (migas "TIENDA ▶ …") · Back · Close · Coins (Icon, Amount)
	    Tabs > Daily / Rolls / Passes / Currency (Label, Dim) · Q / E cambian
	    Pages > Daily (Timer, Grid)
	            Rolls / Passes > Grid (todo hace scroll): destacada + 3 arriba, el resto debajo
	            Currency > Grid: tarjetas de monedas + Boosts (multiplicadores)
	      Las tarjetas de giros, pases y paquetes están fijas en la UI (atributos SpinId,
	      PassId, ProductId): se editan en Studio; el precio sale de ShopConfig. La diaria
	      cambia cada día y la crea el script.
	  Spin (capa del giro)
	    Window > Reel · Marker · Title · Result (Icon, Name, Rarity, Extra, Ok > Label,
	    Reroll > Label, Icon, Amount: girar otra vez el mismo giro)
	    Blocker: botón invisible a pantalla completa que tapa los botones de detrás
	  Templates > DailyCard · SpinCard · PassCard · ProductCard · ReelCard
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SettingsFolder = game:GetService("ReplicatedStorage"):WaitForChild("Settings")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Modules = Shared:WaitForChild("Modules")
local Controllers = Shared:WaitForChild("Controllers")
local ShopConfig = require(SettingsFolder:WaitForChild("ShopConfig"))
local AbilitiesConfig = require(SettingsFolder:WaitForChild("AbilitiesConfig"))
local SkinsConfig = require(SettingsFolder:WaitForChild("SkinsConfig"))
local WeaponsConfig = require(SettingsFolder:WaitForChild("WeaponsConfig")) :: any
local EmotesConfig = require(SettingsFolder:WaitForChild("EmotesConfig")) :: any
local AssetIds = require(Modules:WaitForChild("AssetIds"))
local Rarity = require(SettingsFolder:WaitForChild("RarityConfig"))
local DataController = require(Controllers:WaitForChild("DataController"))
local PanelController = require(Controllers:WaitForChild("PanelController"))
local SfxController = require(Controllers:WaitForChild("SfxController"))
local UiVfxController = require(Controllers:WaitForChild("UiVfxController"))
local EmotePreviewController = require(Controllers:WaitForChild("EmotePreviewController"))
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
local coinsFrame = panel:FindFirstChild("Coins")
local closeButton = panel:FindFirstChild("Close")
local titleLabel = panel:FindFirstChild("Title")
-- Botones que abren la tienda: Tienda (izquierda y MENÚ), Pases y Monedas del MENÚ
local SHOP_BUTTONS = { ShopButton = "Daily", PassesButton = "Passes", CurrencyButton = "Currency" }

for _, template in templates:GetChildren() do
	if template:IsA("GuiObject") then
		template.Visible = false
	end
end
spinLayer.Visible = false

local TAB_ORDER = { "Daily", "Rolls", "Passes", "Currency" }
local TAB_TITLES = { Daily = "DAILY", Rolls = "ROLLS", Passes = "PASSES", Currency = "COINS" }
local OWNED_KIND = { Ability = "Abilities", Skin = "Skins", Emote = "Emotes", Weapon = "Weapons" }
local KIND_NAMES = { Ability = "Ability", Skin = "Skin", Emote = "Emote", Weapon = "Weapon" }
-- Colores de las tarjetas de la diaria según el tipo de objeto { claro, oscuro }
local KIND_COLORS = {
	Ability = { Color3.fromRGB(60, 205, 175), Color3.fromRGB(15, 115, 110) },
	Skin = { Color3.fromRGB(185, 110, 255), Color3.fromRGB(95, 35, 175) },
	Emote = { Color3.fromRGB(255, 165, 60), Color3.fromRGB(215, 75, 30) },
	Weapon = { Color3.fromRGB(95, 155, 255), Color3.fromRGB(40, 65, 190) },
}
local INVENTORY_NAMES = { Ability = "ability", Skin = "weapon", Emote = "emote", Weapon = "weapon" }
local REEL_LENGTH = 42
local REEL_RESULT = 36
local SPIN_TIME = 5

local currentTab = "Daily"
local shopData: { [string]: any }? = nil
local fetchedAt = 0
local spinning = false
local busy = false
-- Último giro hecho (para el botón Reroll del resultado)
local lastSpin: string? = nil

local function text(parent: Instance?, name: string): TextLabel?
	local found = parent and parent:FindFirstChild(name, true)
	return if found and found:IsA("TextLabel") then found else nil
end

local function image(parent: Instance?, name: string): ImageLabel?
	local found = parent and parent:FindFirstChild(name, true)
	return if found and (found:IsA("ImageLabel") or found:IsA("ImageButton")) then found :: any else nil
end

-- La tienda ya no tiene línea de avisos abajo: los errores salen como aviso flotante (toast)
-- y las compras correctas ya tienen su sonido y sus partículas
local function setNotice(message: string, isError: boolean)
	if isError then
		DataController.Notify("Toast", { Text = message, Icon = "IconWarning" })
	end
end

local function formatNumber(value: number): string
	local textValue = tostring(math.floor(value))
	local result = textValue:reverse():gsub("(%d%d%d)", "%1,"):reverse()
	return (result:gsub("^,", ""))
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
		setNotice(message or "Purchased!", false)
	else
		SfxController.Play("UIDenied", { Group = "Ui" })
		if at then
			UiVfxController.Burst("PurchaseDenied", at, { Scale = 22 })
			UiVfxController.Shake(at)
		end
		setNotice(message or "Couldn't buy it", true)
	end
end

local function invoke(...: any): (boolean, any)
	local ok, success, result = pcall(ShopRemote.InvokeServer, ShopRemote, ...)
	if not ok then
		return false, "Connection error"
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
	elseif kind == "Weapon" then
		local weapon = WeaponsConfig[id]
		if weapon then
			return { Id = id, Name = weapon.DisplayName, Rarity = weapon.Rarity, Icon = weapon.Icon }
		end
	elseif kind == "Emote" then
		local emote = EmotesConfig.Emotes[id]
		if emote then
			return { Id = id, Name = emote.Name, Rarity = emote.Rarity, Icon = emote.Icon or "IconEmote" }
		end
	end
	return nil
end

local function fillCard(card: GuiObject, item: ReelItem, kind: string)
	Rarity.StyleCard(card, item.Rarity)
	local icon = image(card, "Icon")
	if icon then
		icon.Image = AssetIds.Images[item.Icon] or ""
		icon.ImageColor3 = item.Swatch or Color3.new(1, 1, 1)
		-- Giro de emotes: cada carta es tu personaje haciendo ese baile
		if kind == "Emote" then
			EmotePreviewController.Attach(icon, item.Id)
		end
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
	-- Borde del panel y aro del icono del color de la rareza
	local border = resultFrame:FindFirstChildOfClass("UIStroke")
	if border then
		border.Color = rarity.Color
	end
	local circle = resultFrame:FindFirstChild("Circle")
	local ring = circle and circle:FindFirstChildOfClass("UIStroke")
	if ring then
		ring.Color = rarity.Color
	end
	local icon = image(resultFrame, "Icon")
	if icon then
		icon.Image = AssetIds.Images[result.Icon] or ""
		icon.ImageColor3 = result.Swatch or Color3.new(1, 1, 1)
		-- Emote: tu personaje haciendo el baile que te tocó
		if result.Kind == "Emote" then
			EmotePreviewController.Attach(icon, result.Id)
		else
			EmotePreviewController.Detach(icon)
		end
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
			then ("You already had it: +%d coins"):format(result.Refund or 0)
			else ("New! It's now in your %s inventory."):format(INVENTORY_NAMES[result.Kind] or "")
	end
	local reroll = resultFrame:FindFirstChild("Reroll", true)
	if reroll and reroll:IsA("GuiObject") then
		local spin = if type(result.Spin) == "string" then ShopConfig.Spins[result.Spin] else nil
		reroll.Visible = spin ~= nil
		if spin then
			lastSpin = result.Spin
			if spin.Coins then
				setPrice(reroll, "IconCoin", formatNumber(spin.Coins))
			else
				local product = if spin.Product then ShopConfig.Products[spin.Product] else nil
				setPrice(reroll, "IconRobux", tostring(product and product.Robux or 0))
			end
		end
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
		title.Text = if spin then string.upper(spin.Name) else "SPIN"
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
		fillCard(card, item, result.Kind)
		card.Parent = reel
	end
	task.wait() -- deja que el layout coloque las cartas
	-- El paso entre cartas (ancho + hueco) se mide en pantalla; la tira se mueve en Scale
	-- del ancho de Window
	local cards: { GuiObject } = {}
	for _, child in reel:GetChildren() do
		if child:IsA("GuiObject") then
			table.insert(cards, child)
		end
	end
	table.sort(cards, function(a, b)
		return a.LayoutOrder < b.LayoutOrder
	end)
	local cardWidth = if cards[1] then cards[1].AbsoluteSize.X else 0
	local step = if cards[2] then cards[2].AbsolutePosition.X - cards[1].AbsolutePosition.X else cardWidth
	step = math.max(step, 1)
	local padding = step - cardWidth
	local windowWidth = math.max(window.AbsoluteSize.X, 1)
	local center = windowWidth / 2
	local jitter = random:NextNumber(-0.3, 0.3) * cardWidth
	local finalX = center - (REEL_RESULT - 0.5) * step + padding / 2 + jitter
	local rowY = reel.Position.Y
	reel.Position = UDim2.new(center / windowWidth, 0, rowY.Scale, rowY.Offset)
	local tween = TweenService:Create(reel, TweenInfo.new(SPIN_TIME, Enum.EasingStyle.Quint, Enum.EasingDirection.Out), {
		Position = UDim2.new(finalX / windowWidth, 0, rowY.Scale, rowY.Offset),
	})
	local lastIndex = -1
	local connection = RunService.RenderStepped:Connect(function()
		local index = math.floor((center - reel.Position.X.Scale * windowWidth) / step)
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
		Rarity.StyleCard(card, item.Rarity)
		-- Color de la tarjeta según el tipo (fondo, franja y círculo)
		local colors = KIND_COLORS[item.Kind]
		if colors then
			local gradient = card:FindFirstChildOfClass("UIGradient")
			if gradient then
				gradient.Color = ColorSequence.new(colors[1], colors[2])
			end
			local accent = card:FindFirstChild("Accent")
			if accent and accent:IsA("GuiObject") then
				accent.BackgroundColor3 = colors[1]:Lerp(Color3.new(1, 1, 1), 0.5)
			end
			local circle = card:FindFirstChild("Circle")
			local circleGradient = circle and circle:FindFirstChildOfClass("UIGradient")
			if circleGradient then
				circleGradient.Color = ColorSequence.new(colors[1]:Lerp(Color3.new(1, 1, 1), 0.35), colors[2])
			end
		end
		local icon = image(card, "Icon")
		if icon then
			icon.Image = AssetIds.Images[item.Icon] or ""
			icon.ImageColor3 = item.Swatch or Color3.new(1, 1, 1)
			-- Emote: tu personaje haciendo el baile
			if item.Kind == "Emote" then
				EmotePreviewController.Attach(icon, item.Id)
			end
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
		local shade = card:FindFirstChild("OwnedShade")
		if shade and shade:IsA("GuiObject") then
			shade.Visible = owned
		end
		-- Etiqueta: la rareza si es épica o legendaria; si no, el descuento en monedas
		local deal = card:FindFirstChild("Deal")
		if deal and deal:IsA("GuiObject") then
			local label = text(deal, "Label")
			local discount = math.floor((1 - ShopConfig.Daily.CoinDiscount) * 100 + 0.5)
			if rarity.Order >= 4 then
				deal.Visible = not owned
				if label then
					label.Text = string.upper(rarity.Name) .. "!"
				end
				local dealGradient = deal:FindFirstChildOfClass("UIGradient")
				if dealGradient then
					dealGradient.Color = ColorSequence.new(rarity.Color:Lerp(Color3.new(1, 1, 1), 0.3), rarity.Color)
				end
			else
				deal.Visible = not owned and (item.Coins ~= nil or item.RobuxOriginal ~= nil) and discount > 0
				if label then
					label.Text = ("-%d%%"):format(discount)
				end
			end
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
				feedback(ok, if ok then ("%s is yours!"):format(item.Name) else reason, coinButton)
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
					setNotice(reason or "Finish the purchase in the Roblox window", false)
				else
					feedback(false, reason, robuxButton)
				end
			end)
		end
		card.Parent = grid
	end
end

-- Secciones fijas (pases, giros y paquetes): sus tarjetas están YA en la UI de Studio,
-- cada una con el atributo de su clave (PassId, SpinId o ProductId). Nombre, textos,
-- icono, colores y orden se editan en Studio; el script solo pone lo que depende del
-- jugador (comprado o no) y el precio, que sale de Settings > ShopConfig (es lo que se
-- cobra). Si falta la tarjeta de alguna clave, se crea desde la plantilla.
local boundCards: { [Instance]: boolean } = setmetatable({}, { __mode = "k" }) :: any

-- Busca en toda la página: Rolls y Passes tienen la tarjeta destacada (Featured) fuera de
-- la lista, y Currency tiene la barra de multiplicadores (Boosts) con sus opciones dentro
local function cardsIn(grid: Instance, idAttribute: string): { [string]: GuiObject }
	local cards: { [string]: GuiObject } = {}
	local page = grid.Parent or grid
	for _, child in page:GetDescendants() do
		local id = child:GetAttribute(idAttribute)
		if child:IsA("GuiObject") and type(id) == "string" then
			cards[id] = child
		end
	end
	return cards
end

-- Tarjeta de una clave: la de Studio o una nueva desde la plantilla (fill la rellena)
local function cardFor(grid: Instance, cards: { [string]: GuiObject }, idAttribute: string, id: string, templateName: string, order: number, fill: (GuiObject) -> ()): GuiObject?
	local card = cards[id]
	if card then
		return card
	end
	local template = templates:FindFirstChild(templateName)
	if not template or not template:IsA("GuiObject") then
		return nil
	end
	local created = template:Clone()
	created.Name = id
	created.LayoutOrder = order
	created.Visible = true
	created:SetAttribute(idAttribute, id)
	fill(created)
	created.Parent = grid
	cards[id] = created
	return created
end

local function bindBuy(card: GuiObject, onBuy: (buy: GuiButton) -> ())
	local buy = card:FindFirstChild("Buy", true)
	if not buy or not buy:IsA("GuiButton") or boundCards[buy] then
		return
	end
	boundCards[buy] = true
	UiVfxController.BindButton(buy, { Sound = false })
	buy.Activated:Connect(function()
		onBuy(buy)
	end)
end

local function oddsText(spin: any): string
	local odds = (ShopConfig.Odds :: any)[spin.Odds] or {}
	local parts = {}
	for _, rarityId in Rarity.Order do
		if (odds[rarityId] or 0) > 0 then
			table.insert(parts, ('<font color="#%s">%s %d%%</font>'):format(Rarity.Get(rarityId).Color:ToHex(), Rarity.Get(rarityId).Name, odds[rarityId]))
		end
	end
	return table.concat(parts, " · ")
end

-- Pide un giro al servidor y lo reproduce (tarjeta de la tienda o botón Reroll)
local function requestSpin(spinKey: string, button: GuiObject?): boolean
	local spin = ShopConfig.Spins[spinKey]
	if not spin or busy or spinning then
		return false
	end
	busy = true
	local ok, result = invoke("Spin", spinKey)
	busy = false
	if not ok then
		feedback(false, result, button)
		return false
	end
	if spin.Coins then
		SfxController.Play("Purchase", { Group = "Ui" })
		task.spawn(playSpin, result)
	else
		-- Premium: el resultado llega cuando se confirma la compra (SpinResult)
		setNotice(if type(result) == "string" then result else "Finish the purchase in the Roblox window", false)
	end
	return true
end

local function renderSpins(pageName: string, order: { string })
	local grid = pageGrid(pageName)
	if not grid then
		return
	end
	local cards = cardsIn(grid, "SpinId")
	for index, spinKey in order do
		local spin = ShopConfig.Spins[spinKey]
		if not spin then
			continue
		end
		local card = cardFor(grid, cards, "SpinId", spinKey, "SpinCard", index, function(created)
			if (created:IsA("ImageLabel") or created:IsA("ImageButton")) and created:GetAttribute("Styled") ~= true then
				(created :: ImageLabel).Image = AssetIds.Images[spin.Card] or ""
			end
			local icon = image(created, "Icon")
			if icon then
				icon.Image = AssetIds.Images[spin.Icon] or ""
			end
			local name = text(created, "Name")
			if name then
				name.Text = string.upper(spin.Name)
			end
			local odds = text(created, "Odds")
			if odds then
				odds.RichText = true
				odds.Text = oddsText(spin)
			end
		end)
		if not card then
			continue
		end
		local buy = card:FindFirstChild("Buy", true)
		if spin.Coins then
			setPrice(buy, "IconCoin", formatNumber(spin.Coins))
		else
			local product = if spin.Product then ShopConfig.Products[spin.Product] else nil
			setPrice(buy, "IconRobux", tostring(product and product.Robux or 0))
		end
		bindBuy(card, function(button)
			requestSpin(spinKey, button)
		end)
	end
end

local function renderPasses()
	local grid = pageGrid("Passes")
	if not grid then
		return
	end
	local cards = cardsIn(grid, "PassId")
	for index, passKey in ShopConfig.GamepassOrder do
		local pass = ShopConfig.Gamepasses[passKey]
		if not pass then
			continue
		end
		local card = cardFor(grid, cards, "PassId", passKey, "PassCard", index, function(created)
			local icon = image(created, "Icon")
			if icon then
				icon.Image = AssetIds.Images[pass.Icon] or ""
			end
			local name = text(created, "Name")
			if name then
				name.Text = string.upper(pass.Name)
			end
			local perks = text(created, "Perks")
			if perks then
				perks.Text = "• " .. table.concat(pass.Perks, "\n• ")
			end
		end)
		if not card then
			continue
		end
		local owned = DataController.HasPass(passKey)
		local ownedLabel = card:FindFirstChild("Owned", true)
		if ownedLabel and ownedLabel:IsA("GuiObject") then
			ownedLabel.Visible = owned
		end
		local buy = card:FindFirstChild("Buy", true)
		if buy and buy:IsA("GuiObject") then
			buy.Visible = not owned
		end
		setPrice(buy, "IconRobux", tostring(pass.Robux))
		bindBuy(card, function(button)
			if busy then
				return
			end
			busy = true
			local ok, reason = invoke("BuyPass", passKey)
			busy = false
			if ok then
				setNotice(reason or "Finish the purchase in the Roblox window", false)
				if reason then
					feedback(true, reason, button)
				end
			else
				feedback(false, reason, button)
			end
		end)
	end
end

local function renderCurrency()
	local grid = pageGrid("Currency")
	if not grid then
		return
	end
	local cards = cardsIn(grid, "ProductId")
	for index, productKey in ShopConfig.CurrencyOrder do
		local product = ShopConfig.Products[productKey]
		if not product then
			continue
		end
		local card = cardFor(grid, cards, "ProductId", productKey, "ProductCard", index, function(created)
			local icon = image(created, "Icon")
			if icon then
				icon.Image = AssetIds.Images[product.Icon] or ""
			end
			local name = text(created, "Name")
			if name then
				name.Text = string.upper(product.Name)
			end
		end)
		if not card then
			continue
		end
		setPrice(card:FindFirstChild("Buy", true), "IconRobux", tostring(product.Robux))
		bindBuy(card, function(button)
			if busy then
				return
			end
			busy = true
			local ok, reason = invoke("BuyProduct", productKey)
			busy = false
			if ok then
				setNotice(reason or "Finish the purchase in the Roblox window", false)
				if reason then
					feedback(true, reason, button)
				end
			else
				feedback(false, reason, button)
			end
		end)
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
		if tab then
			PanelController.SetTabSelected(tab, tabName == currentTab)
		end
	end
	if titleLabel and titleLabel:IsA("TextLabel") then
		titleLabel.Text = ('<font color="#8E97C9">SHOP ▶</font> %s'):format(TAB_TITLES[currentTab] or "")
	end
	if currentTab == "Daily" then
		renderDaily()
	elseif currentTab == "Rolls" then
		renderSpins("Rolls", ShopConfig.SpinOrder.Rolls)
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
PanelController.Register("Shop", panel, function(tab: any)
	-- Se puede abrir directamente en una pestaña (Pases, Monedas…)
	if type(tab) == "string" and TAB_TITLES[tab] then
		currentTab = tab
	end
	task.spawn(function()
		fetch()
		renderTab()
	end)
	renderTab()
end)
PanelController.LobbyOnly("Shop")

for _, descendant in menuGui:GetDescendants() do
	local tab = SHOP_BUTTONS[descendant.Name]
	if tab and descendant:IsA("GuiButton") then
		UiVfxController.BindButton(descendant)
		local inMenuBar = descendant:IsDescendantOf(menuGui:FindFirstChild("Menu") or menuGui)
		descendant.Activated:Connect(function()
			-- El botón TIENDA de la barra de la izquierda (tecla B) abre y cierra
			if inMenuBar and PanelController.IsOpen("Shop") then
				PanelController.Close("Shop")
			else
				PanelController.Open("Shop", tab)
			end
		end)
	end
end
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

-- Q / E (LB / RB con mando) cambian de pestaña con la tienda abierta
UserInputService.InputBegan:Connect(function(input, processed)
	if processed or spinning or not PanelController.IsOpen("Shop") or UserInputService:GetFocusedTextBox() then
		return
	end
	local key = input.KeyCode
	local step = if key == Enum.KeyCode.Q or key == Enum.KeyCode.ButtonL1 then -1 elseif key == Enum.KeyCode.E or key == Enum.KeyCode.ButtonR1 then 1 else 0
	if step == 0 then
		return
	end
	local index = table.find(TAB_ORDER, currentTab) or 1
	currentTab = TAB_ORDER[(index - 1 + step) % #TAB_ORDER + 1]
	SfxController.Play("UITab", { Group = "Ui" })
	local tab = tabs:FindFirstChild(currentTab)
	if tab and tab:IsA("GuiObject") then
		UiVfxController.Ring(tab)
		UiVfxController.Pop(tab, 0.15)
	end
	renderTab()
end)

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

-- Reroll: otra vez el mismo giro sin cerrar la ventana
local rerollButton = spinLayer:FindFirstChild("Reroll", true)
if rerollButton and rerollButton:IsA("GuiButton") then
	UiVfxController.BindButton(rerollButton)
	rerollButton.Activated:Connect(function()
		if spinning or busy or not lastSpin then
			return
		end
		local spin = ShopConfig.Spins[lastSpin]
		if spin and not spin.Coins then
			-- Premium: se cierra el resultado mientras está abierta la ventana de compra
			local resultFrame = spinLayer:FindFirstChild("Result", true)
			if resultFrame and resultFrame:IsA("GuiObject") then
				resultFrame.Visible = false
			end
			spinLayer.Visible = false
		end
		requestSpin(lastSpin, rerollButton)
	end)
end

-- Mientras se ve el giro o su resultado, los botones de detrás no se pueden pulsar
local blocker = spinLayer:FindFirstChild("Blocker")
if blocker and blocker:IsA("GuiButton") then
	blocker.AutoButtonColor = false
	blocker.Selectable = false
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
			timer.Text = "New shop in " .. formatTime(left)
		end
		if left <= 0 then
			fetch()
			renderTab()
		end
	end
end)
