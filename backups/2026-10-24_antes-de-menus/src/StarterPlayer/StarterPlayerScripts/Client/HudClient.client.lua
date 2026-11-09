--!strict
--[[
	HudClient
	Tipo: LocalScript
	Ruta: StarterPlayer > StarterPlayerScripts > Client > HudClient

	Interfaz fija de la pantalla (StarterGui > HudGui y MenuGui, editables en Studio):
	  · Vida (HealthBar: Fill, Frame, Label) en lugar de la de Roblox; aviso con poca vida.
	  · Energía (StaminaBar: Fill, Frame, Label): se gasta al esprintar y con el dash.
	  · Monedas y victorias (Currency > Coins: Amount, Boost · Wins: Amount). Las monedas
	    solo las ves tú; las victorias salen también en la lista de jugadores.
	  · "+5" al recoger monedas (Templates > CoinPopup) y avisos (Toasts, Templates > Toast).
	  · Barra de estado (StatusBar: Fill, Label): aturdido o cargando la autodestrucción.
	  · Menú (MenuGui > Menu): Habilidades, Armas, Emotes y Tienda solo en el lobby;
	    música y sonido siempre (se guardan con el jugador).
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
local LoadoutRemote = Shared:WaitForChild("Remotes"):WaitForChild("LoadoutRemote") :: RemoteFunction

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local LOW_HEALTH = 0.3
local LOBBY_BUTTONS = { "InventoryButton", "WeaponsButton", "EmotesButton", "ShopButton" }
local TOAST_TIME = 3.5
local MAX_TOASTS = 4

UiVfxController.AutoBind(playerGui)

-- Módulo de movimiento (energía)
local movementController: any = nil
task.spawn(function()
	local playerScripts = player:WaitForChild("PlayerScripts")
	local controller = playerScripts:WaitForChild("CustomMovementController", 30)
	local movementModules = controller and controller:WaitForChild("Modules", 10)
	local module = movementModules and movementModules:WaitForChild("MovementController", 10)
	if module and module:IsA("ModuleScript") then
		movementController = require(module) :: any
	end
end)

local function formatNumber(value: number): string
	local textValue = tostring(math.floor(value))
	local result = textValue:reverse():gsub("(%d%d%d)", "%1."):reverse()
	return (result:gsub("^%.", ""))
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

local function showHealth(humanoid: Humanoid)
	local ratio = math.clamp(humanoid.Health / math.max(humanoid.MaxHealth, 1), 0, 1)
	if fill and fill:IsA("GuiObject") then
		local goal = UDim2.new(fullSize.X.Scale * ratio, fullSize.X.Offset * ratio, fullSize.Y.Scale, fullSize.Y.Offset)
		TweenService:Create(fill, TweenInfo.new(0.2, Enum.EasingStyle.Quad), { Size = goal }):Play()
		fill.Visible = ratio > 0.001
	end
	if healthLabel and healthLabel:IsA("TextLabel") then
		healthLabel.Text = ("%d / %d"):format(math.ceil(humanoid.Health), math.ceil(humanoid.MaxHealth))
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
-- Energía y barra de estado
--------------------------------------------------------------------------------
local staminaBar = hud and hud:FindFirstChild("StaminaBar")
local staminaFill = staminaBar and staminaBar:FindFirstChild("Fill")
local staminaLabel = staminaBar and staminaBar:FindFirstChild("Label")
local staminaSize = if staminaFill and staminaFill:IsA("GuiObject") then staminaFill.Size else UDim2.fromScale(1, 1)
local statusBar = hud and hud:FindFirstChild("StatusBar")
local statusFill = statusBar and statusBar:FindFirstChild("Fill")
local statusLabel = statusBar and statusBar:FindFirstChild("Label")
local statusSize = if statusFill and statusFill:IsA("GuiObject") then statusFill.Size else UDim2.fromScale(1, 1)
local wasExhausted = false

RunService.RenderStepped:Connect(function()
	if movementController and staminaFill and staminaFill:IsA("GuiObject") then
		local value, max, exhausted = movementController.GetStamina()
		local ratio = math.clamp(value / math.max(max, 1), 0, 1)
		staminaFill.Size = UDim2.new(staminaSize.X.Scale * ratio, staminaSize.X.Offset * ratio, staminaSize.Y.Scale, staminaSize.Y.Offset)
		staminaFill.Visible = ratio > 0.005
		if staminaFill:IsA("ImageLabel") then
			staminaFill.ImageColor3 = if exhausted then Color3.fromRGB(255, 120, 120) else Color3.new(1, 1, 1)
		end
		if staminaLabel and staminaLabel:IsA("TextLabel") then
			staminaLabel.Text = ("%d / %d"):format(math.floor(value), max)
		end
		if exhausted and not wasExhausted and staminaBar and staminaBar:IsA("GuiObject") then
			UiVfxController.Shake(staminaBar)
		elseif not exhausted and wasExhausted and staminaBar and staminaBar:IsA("GuiObject") then
			UiVfxController.Burst("EnergyReady", staminaBar, { Scale = 22 })
		end
		wasExhausted = exhausted
	end

	if statusBar and statusBar:IsA("GuiObject") then
		local character = player.Character
		local now = workspace:GetServerTimeNow()
		local stunnedUntil = character and character:GetAttribute("StunnedUntil")
		local channelEnds = character and character:GetAttribute("ChannelEnds")
		local label, progress = nil, 0
		if type(stunnedUntil) == "number" and stunnedUntil > now then
			label = "¡ATURDIDO!"
			progress = math.clamp((stunnedUntil - now) / 2.5, 0, 1)
		elseif type(channelEnds) == "number" and channelEnds > now then
			label = "AUTODESTRUCCIÓN… NO SUELTES"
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
		if boostLabel and boostLabel:IsA("TextLabel") then
			boostLabel.Visible = left > 0 and (boost.Multiplier or 1) > 1
			if left > 0 then
				boostLabel.Text = ("x%d · %d:%02d"):format(boost.Multiplier, left // 60, left % 60)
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
	-- HudGui no ignora la barra superior: se pasa a sus coordenadas
	screen -= GuiService:GetGuiInset()
	local popup = popupTemplate:Clone()
	popup.Visible = true
	popup.Position = UDim2.fromOffset(screen.X, screen.Y)
	local label = popup:FindFirstChild("Text", true)
	if label and label:IsA("TextLabel") then
		label.Text = ("+%d"):format(payload.Amount or 0)
	elseif popup:IsA("TextLabel") then
		popup.Text = ("+%d"):format(payload.Amount or 0)
	end
	popup.Parent = popups
	local tween = TweenService:Create(popup, TweenInfo.new(0.9, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Position = UDim2.fromOffset(screen.X, screen.Y - 70),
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
	local icon = toast:FindFirstChild("Icon", true)
	if icon and icon:IsA("ImageLabel") then
		icon.Image = if iconKey then AssetIds.Images[iconKey] or "" else AssetIds.Images.IconInfo or ""
	end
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
	UiVfxController.Pop(toast, 0.2)
	SfxController.Play("UIReady", { Group = "Ui" })
	task.delay(TOAST_TIME, function()
		if toast.Parent then
			toast:Destroy()
		end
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
-- Menú: botones del lobby, música y sonido
--------------------------------------------------------------------------------
MusicController.Start()

local menuGui = playerGui:WaitForChild("MenuGui", 30)
local menu = menuGui and menuGui:FindFirstChild("Menu")

local function updateMenu()
	local status = player:GetAttribute("Status")
	local inLobby = status == nil or status == "lobby" or status == "noplay"
	for _, name in LOBBY_BUTTONS do
		local button = menu and menu:FindFirstChild(name)
		if button and button:IsA("GuiObject") then
			button.Visible = inLobby
		end
	end
end
player:GetAttributeChangedSignal("Status"):Connect(updateMenu)
updateMenu()

type Toggle = {
	Setting: string,
	OnIcon: string,
	OffIcon: string,
	Apply: (enabled: boolean) -> (),
}

local TOGGLES: { [string]: Toggle } = {
	MusicButton = {
		Setting = "Music",
		OnIcon = "IconMusicOn",
		OffIcon = "IconMusicOff",
		Apply = function(enabled)
			MusicController.SetEnabled(enabled)
		end,
	},
	SoundButton = {
		Setting = "Sfx",
		OnIcon = "IconSoundOn",
		OffIcon = "IconSoundOff",
		Apply = function(enabled)
			SfxController.SetGroupEnabled("Sfx", enabled)
			SfxController.SetGroupEnabled("Ui", enabled)
			SfxController.SetGroupEnabled("Ambience", enabled)
		end,
	},
}

local function isEnabled(setting: string): boolean
	return player:GetAttribute("Setting_" .. setting) ~= false
end

for buttonName, toggle in TOGGLES do
	local button = menu and menu:FindFirstChild(buttonName, true)
	local icon = button and button:FindFirstChild("Icon")
	local function apply()
		local enabled = isEnabled(toggle.Setting)
		toggle.Apply(enabled)
		if icon and (icon:IsA("ImageLabel") or icon:IsA("ImageButton")) then
			(icon :: ImageLabel).Image = AssetIds.Images[if enabled then toggle.OnIcon else toggle.OffIcon]
		end
	end
	player:GetAttributeChangedSignal("Setting_" .. toggle.Setting):Connect(apply)
	apply()
	if button and button:IsA("GuiButton") then
		UiVfxController.BindButton(button)
		button.Activated:Connect(function()
			local value = not isEnabled(toggle.Setting)
			-- Se aplica al instante; el servidor lo guarda y confirma con el atributo
			player:SetAttribute("Setting_" .. toggle.Setting, value)
			task.spawn(function()
				pcall(function()
					LoadoutRemote:InvokeServer("Setting", toggle.Setting, value)
				end)
			end)
		end)
	end
end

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
