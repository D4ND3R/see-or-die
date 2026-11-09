--!strict
--[[
	HudClient
	Tipo: LocalScript
	Ruta: StarterPlayer > StarterPlayerScripts > Client > HudClient

	Interfaz fija de la pantalla (StarterGui > HudGui, editable en Studio):
	  · Vida (HealthBar: Frame, Fill con UIGradient "Cut", Icon, Label) en lugar de la de
	    Roblox; aviso con poca vida. Fill tiene los atributos TrackStart/TrackEnd: la zona
	    de la imagen que ocupa el relleno (barras inclinadas).
	  · Monedas y victorias (Currency > Coins: Amount, Boost · Wins: Amount). Las monedas
	    solo las ves tú; las victorias salen también en la lista de jugadores.
	  · "+5" al recoger monedas (Templates > CoinPopup) y avisos (Toasts, Templates > Toast).
	  · Barra de estado (StatusBar: Fill, Label): aturdido o cargando la autodestrucción.
	  · La música (MusicController) arranca aquí; los botones del menú están en MenuClient
	    y el volumen en Ajustes (SettingsClient).
	  · Etiqueta [VIP] dorada en el chat.
	  · Efecto al tocar cualquier botón de la interfaz (UiVfxController.AutoBind).
]]

local Players = game:GetService("Players")
local StarterGui = game:GetService("StarterGui")
local TweenService = game:GetService("TweenService")
local RunService = game:GetService("RunService")
local TextChatService = game:GetService("TextChatService")
local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Modules = Shared:WaitForChild("Modules")
local Controllers = Shared:WaitForChild("Controllers")
local AssetIds = require(Modules:WaitForChild("AssetIds"))
local SfxController = require(Controllers:WaitForChild("SfxController"))
local MusicController = require(Controllers:WaitForChild("MusicController"))
local UiVfxController = require(Controllers:WaitForChild("UiVfxController"))
local DataController = require(Controllers:WaitForChild("DataController"))

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local LOW_HEALTH = 0.3
local TOAST_TIME = 3.5
local MAX_TOASTS = 5

UiVfxController.AutoBind(playerGui)

local function formatNumber(value: number): string
	local textValue = tostring(math.floor(value))
	local result = textValue:reverse():gsub("(%d%d%d)", "%1,"):reverse()
	return (result:gsub("^,", ""))
end

--------------------------------------------------------------------------------
-- Barra de vida
--------------------------------------------------------------------------------
task.spawn(function()
	for _ = 1, 20 do
		if pcall(function()
			StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Health, false)
		end) then
			return
		end
		task.wait(0.5)
	end
end)

local hud = playerGui:WaitForChild("HudGui", 30)
local healthBar = hud and hud:FindFirstChild("HealthBar")
local fill = healthBar and healthBar:FindFirstChild("Fill")
local healthLabel = healthBar and healthBar:FindFirstChild("Label")
local fullSize = if fill and fill:IsA("GuiObject") then fill.Size else UDim2.fromScale(1, 1)
local wasLow = false
local healthConnection: RBXScriptConnection? = nil

-- Llena una barra hasta ratio: con el UIGradient "Cut" se corta el relleno (barras
-- inclinadas); si no lo tiene, se encoge el tamaño de Fill (barras antiguas)
local function setFill(bar: Instance?, size: UDim2, ratio: number)
	if not bar or not bar:IsA("GuiObject") then
		return
	end
	local cut = bar:FindFirstChild("Cut")
	if cut and cut:IsA("UIGradient") then
		local start = bar:GetAttribute("TrackStart")
		local finish = bar:GetAttribute("TrackEnd")
		local from = if type(start) == "number" then start else 0
		local to = if type(finish) == "number" then finish else 1
		cut.Offset = Vector2.new(from + (to - from) * ratio - 0.5, 0)
	else
		bar.Size = UDim2.new(size.X.Scale * ratio, size.X.Offset * ratio, size.Y.Scale, size.Y.Offset)
	end
	bar.Visible = ratio > 0.002
end

local healthShown = Instance.new("NumberValue")
healthShown.Value = 1
healthShown.Changed:Connect(function(ratio)
	setFill(fill, fullSize, ratio)
end)
local healthTween: Tween? = nil

local function showHealth(humanoid: Humanoid)
	local ratio = math.clamp(humanoid.Health / math.max(humanoid.MaxHealth, 1), 0, 1)
	if healthTween then
		healthTween:Cancel()
	end
	local tween = TweenService:Create(healthShown, TweenInfo.new(0.2, Enum.EasingStyle.Quad), { Value = ratio })
	healthTween = tween
	tween:Play()
	if healthLabel and healthLabel:IsA("TextLabel") then
		healthLabel.Text = tostring(math.ceil(humanoid.Health))
	end
	local low = ratio > 0 and ratio <= LOW_HEALTH
	if low and not wasLow and healthBar and healthBar:IsA("GuiObject") then
		UiVfxController.Burst("HealthWarning", healthBar, { Scale = 26 })
		UiVfxController.Shake(healthBar)
		SfxController.Play("UIHealth", { Group = "Ui" })
	end
	wasLow = low
end

local function onCharacter(character: Model)
	if healthConnection then
		healthConnection:Disconnect()
	end
	local humanoid = character:WaitForChild("Humanoid", 10)
	if not humanoid or not humanoid:IsA("Humanoid") then
		return
	end
	wasLow = false
	healthConnection = humanoid.HealthChanged:Connect(function()
		showHealth(humanoid)
	end)
	humanoid:GetPropertyChangedSignal("MaxHealth"):Connect(function()
		showHealth(humanoid)
	end)
	showHealth(humanoid)
end

if healthBar then
	if player.Character then
		task.spawn(onCharacter, player.Character)
	end
	player.CharacterAdded:Connect(onCharacter)
end

--------------------------------------------------------------------------------
-- Barra de estado (aturdido, autodestrucción)
--------------------------------------------------------------------------------
local statusBar = hud and hud:FindFirstChild("StatusBar")
local statusFill = statusBar and statusBar:FindFirstChild("Fill")
local statusLabel = statusBar and statusBar:FindFirstChild("Label")
local statusSize = if statusFill and statusFill:IsA("GuiObject") then statusFill.Size else UDim2.fromScale(1, 1)

RunService.RenderStepped:Connect(function()
	if statusBar and statusBar:IsA("GuiObject") then
		local character = player.Character
		local now = workspace:GetServerTimeNow()
		local stunnedUntil = character and character:GetAttribute("StunnedUntil")
		local channelEnds = character and character:GetAttribute("ChannelEnds")
		local label, progress = nil, 0
		if type(stunnedUntil) == "number" and stunnedUntil > now then
			label = "STUNNED!"
			progress = math.clamp((stunnedUntil - now) / 2.5, 0, 1)
		elseif type(channelEnds) == "number" and channelEnds > now then
			label = ("SELF-DESTRUCT IN %d · INVULNERABLE"):format(math.ceil(channelEnds - now))
			progress = 1 - math.clamp((channelEnds - now) / 5, 0, 1)
		end
		statusBar.Visible = label ~= nil
		if label then
			if statusLabel and statusLabel:IsA("TextLabel") then
				statusLabel.Text = label
			end
			if statusFill and statusFill:IsA("GuiObject") then
				statusFill.Size = UDim2.new(statusSize.X.Scale * progress, statusSize.X.Offset * progress, statusSize.Y.Scale, statusSize.Y.Offset)
			end
		end
	end
end)

--------------------------------------------------------------------------------
-- Monedas, victorias y multiplicador
--------------------------------------------------------------------------------
local currency = hud and hud:FindFirstChild("Currency")
local coinsFrame = currency and currency:FindFirstChild("Coins")
local coinsAmount = coinsFrame and coinsFrame:FindFirstChild("Amount")
local boostLabel = coinsFrame and coinsFrame:FindFirstChild("Boost")
local winsFrame = currency and currency:FindFirstChild("Wins")
local winsAmount = winsFrame and winsFrame:FindFirstChild("Amount")
local shownCoins: number? = nil
local coinTween: Tween? = nil
local coinValue = Instance.new("NumberValue")

coinValue.Changed:Connect(function(value)
	if coinsAmount and coinsAmount:IsA("TextLabel") then
		coinsAmount.Text = formatNumber(value)
	end
end)

local function renderCurrency()
	local profile = DataController.Get()
	local coins = profile.Coins or 0
	if shownCoins == nil then
		coinValue.Value = coins
	elseif coins ~= shownCoins then
		if coinTween then
			coinTween:Cancel()
		end
		local tween = TweenService:Create(coinValue, TweenInfo.new(0.6, Enum.EasingStyle.Quad), { Value = coins })
		coinTween = tween
		tween:Play()
		if coins > shownCoins and coinsFrame and coinsFrame:IsA("GuiObject") then
			UiVfxController.Pop(coinsFrame, 0.12)
		end
	end
	shownCoins = coins
	if winsAmount and winsAmount:IsA("TextLabel") then
		winsAmount.Text = formatNumber(profile.Wins or 0)
	end
end

task.spawn(function()
	while true do
		local profile = DataController.Get()
		local boost = profile.Boost
		local left = if boost then (boost.Until or 0) - os.time() else 0
		-- Multiplicador global (comando globalcoinmultiplier, todos los servidores)
		local globalValue = workspace:GetAttribute("GlobalCoinMultiplier")
		local globalEnds = workspace:GetAttribute("GlobalCoinMultiplierEndsAt")
		local globalLeft = if type(globalEnds) == "number" then math.floor(globalEnds - workspace:GetServerTimeNow()) else 0
		if boostLabel and boostLabel:IsA("TextLabel") then
			local parts = {}
			if left > 0 and (boost.Multiplier or 1) > 1 then
				table.insert(parts, ("x%d · %d:%02d"):format(boost.Multiplier, left // 60, left % 60))
			end
			if globalLeft > 0 and type(globalValue) == "number" then
				table.insert(parts, ("GLOBAL x%g · %d:%02d"):format(globalValue, globalLeft // 60, globalLeft % 60))
			end
			boostLabel.Visible = #parts > 0
			if #parts > 0 then
				boostLabel.Text = table.concat(parts, "  ")
			end
		end
		task.wait(1)
	end
end)

DataController.Changed:Connect(renderCurrency)
renderCurrency()

-- "+5" que sube desde donde estaba la moneda
local popups = hud and hud:FindFirstChild("Popups")
local templates = hud and hud:FindFirstChild("Templates")
local popupTemplate = templates and templates:FindFirstChild("CoinPopup")
if popupTemplate and popupTemplate:IsA("GuiObject") then
	popupTemplate.Visible = false
end
DataController.On("CoinGain", function(payload)
	if type(payload) ~= "table" then
		return
	end
	local camera = workspace.CurrentCamera
	if not popups or not popupTemplate or not popupTemplate:IsA("GuiObject") or not camera then
		return
	end
	local position = if typeof(payload.Position) == "Vector3" then payload.Position else nil
	local screen = Vector2.new(camera.ViewportSize.X / 2, camera.ViewportSize.Y / 2)
	if position then
		local point, onScreen = camera:WorldToViewportPoint(position)
		if onScreen then
			screen = Vector2.new(point.X, point.Y)
		end
	end
	-- HudGui no ignora la barra superior: se pasa a sus coordenadas, y de ahí a Scale
	screen -= GuiService:GetGuiInset()
	local area = (popups :: GuiObject).AbsoluteSize
	if area.X <= 0 or area.Y <= 0 then
		return
	end
	local popup = popupTemplate:Clone()
	popup.Visible = true
	popup.Position = UDim2.fromScale(screen.X / area.X, screen.Y / area.Y)
	local label = popup:FindFirstChild("Text", true)
	if label and label:IsA("TextLabel") then
		label.Text = ("+%d"):format(payload.Amount or 0)
	elseif popup:IsA("TextLabel") then
		popup.Text = ("+%d"):format(payload.Amount or 0)
	end
	popup.Parent = popups
	-- Sube casi dos veces su propio alto
	local rise = 1.75 * popup.AbsoluteSize.Y / area.Y
	local tween = TweenService:Create(popup, TweenInfo.new(0.9, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Position = UDim2.fromScale(screen.X / area.X, screen.Y / area.Y - rise),
	})
	tween:Play()
	task.delay(0.9, function()
		popup:Destroy()
	end)
	if coinsFrame and coinsFrame:IsA("GuiObject") then
		UiVfxController.Burst("CoinGain", coinsFrame, { Scale = 22 })
	end
end)

--------------------------------------------------------------------------------
-- Avisos
--------------------------------------------------------------------------------
local toasts = hud and hud:FindFirstChild("Toasts")
local toastTemplate = templates and templates:FindFirstChild("Toast")
if toastTemplate and toastTemplate:IsA("GuiObject") then
	toastTemplate.Visible = false
end
local toastCount = 0

local function showToast(message: string, iconKey: string?)
	if not toasts or not toastTemplate or not toastTemplate:IsA("GuiObject") then
		return
	end
	toastCount += 1
	local toast = toastTemplate:Clone()
	toast.Visible = true
	toast.LayoutOrder = toastCount
	local label = toast:FindFirstChild("Text", true)
	if label and label:IsA("TextLabel") then
		label.Text = message
	end
	-- Aviso sencillo: solo texto (iconKey se ignora; se mantiene para no romper llamadas)
	local _ = iconKey
	toast.Parent = toasts
	local items = {}
	for _, child in toasts:GetChildren() do
		if child:IsA("GuiObject") then
			table.insert(items, child)
		end
	end
	if #items > MAX_TOASTS then
		table.sort(items, function(a, b)
			return a.LayoutOrder < b.LayoutOrder
		end)
		items[1]:Destroy()
	end
	-- Aparece y, pasado TOAST_TIME, se desvanece (los demás bajan solos con el layout)
	local fadeIn = TweenInfo.new(0.15)
	local fadeOut = TweenInfo.new(0.4)
	local background = toast.BackgroundTransparency
	toast.BackgroundTransparency = 1
	if label and label:IsA("TextLabel") then
		label.TextTransparency = 1
		TweenService:Create(label, fadeIn, { TextTransparency = 0 }):Play()
	end
	TweenService:Create(toast, fadeIn, { BackgroundTransparency = background }):Play()
	task.delay(TOAST_TIME, function()
		if not toast.Parent then
			return
		end
		if label and label:IsA("TextLabel") then
			TweenService:Create(label, fadeOut, { TextTransparency = 1 }):Play()
		end
		local tween = TweenService:Create(toast, fadeOut, { BackgroundTransparency = 1 })
		tween.Completed:Connect(function()
			toast:Destroy()
		end)
		tween:Play()
	end)
end

DataController.On("Toast", function(payload)
	if type(payload) == "table" and type(payload.Text) == "string" then
		showToast(payload.Text, payload.Icon)
	end
end)
local roundRemote = Shared:WaitForChild("Remotes"):WaitForChild("RoundRemote") :: RemoteEvent
roundRemote.OnClientEvent:Connect(function(kind: string, payload: any)
	if kind == "Announce" and type(payload) == "table" and type(payload.Text) == "string" then
		showToast(payload.Text, payload.Icon)
	end
end)

--------------------------------------------------------------------------------
-- Música (el volumen lo pone SettingsClient)
--------------------------------------------------------------------------------
MusicController.Start()

--------------------------------------------------------------------------------
-- Etiqueta [VIP] en el chat
--------------------------------------------------------------------------------
pcall(function()
	TextChatService.OnIncomingMessage = function(message: TextChatMessage)
		local properties = Instance.new("TextChatMessageProperties")
		local source = message.TextSource
		local sender = source and Players:GetPlayerByUserId(source.UserId)
		if sender and sender:GetAttribute("VIP") == true then
			properties.PrefixText = '<font color="#FFD24A">[VIP]</font> ' .. message.PrefixText
		end
		return properties
	end
end)
