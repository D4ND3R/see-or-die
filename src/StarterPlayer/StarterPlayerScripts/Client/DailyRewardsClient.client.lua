--!strict
--[[
	DailyRewardsClient
	Tipo: LocalScript
	Ruta: StarterPlayer > StarterPlayerScripts > Client > DailyRewardsClient

	Panel de recompensas diarias (StarterGui > DailyRewardsGui) y botón "Daily" de la
	barra de la izquierda (MenuGui > Menu > Row > DailyButton, con el aviso "!" cuando hay
	premio). Los premios están en RewardsConfig.Daily; los entrega RewardService.

	Según el estado de tu racha, el botón principal hace una cosa:
	  · Toca reclamar          → CLAIM
	  · Racha rota (24 h desde que vuelves para salvarla) → SAVE STREAK (Robux, producto DailyRestore) y, al lado,
	                             START OVER (pulsar dos veces: vuelves al día 1)
	  · Pasó ese plazo         → CLAIM del día 1 (la racha se pierde)
	  · Ya reclamaste hoy      → SKIP DAY (Robux, producto DailySkip) y la cuenta atrás
	El panel se abre solo al entrar si hay premio (RewardsConfig.Daily.AutoOpen), salvo
	que te vayamos a ofrecer el tutorial.

	GUI: Panel > Days (cuadrícula) · Status · Claim (Label, Icon) · Secondary
	     Templates > DayCard (Day, Icon, Amount, Done > Check)
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SettingsFolder = ReplicatedStorage:WaitForChild("Settings")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Modules = Shared:WaitForChild("Modules")
local Controllers = Shared:WaitForChild("Controllers")
local RewardsConfig = require(SettingsFolder:WaitForChild("RewardsConfig"))
local ShopConfig = require(SettingsFolder:WaitForChild("ShopConfig"))
local AssetIds = require(Modules:WaitForChild("AssetIds"))
local DataController = require(Controllers:WaitForChild("DataController"))
local PanelController = require(Controllers:WaitForChild("PanelController"))
local SfxController = require(Controllers:WaitForChild("SfxController"))
local UiVfxController = require(Controllers:WaitForChild("UiVfxController"))
local RewardsRemote = Shared:WaitForChild("Remotes"):WaitForChild("RewardsRemote") :: RemoteFunction

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local gui = playerGui:WaitForChild("DailyRewardsGui", 30)
local menuGui = playerGui:WaitForChild("MenuGui", 30)
if not gui or not menuGui then
	warn("[DailyRewardsClient] Faltan StarterGui > DailyRewardsGui o MenuGui.")
	return
end

local CYCLE = #RewardsConfig.Daily.Days
local CONFIRM_TIME = 3
local AUTO_OPEN_DELAY = 3
local GRADIENTS = {
	green = ColorSequence.new(Color3.fromRGB(140, 245, 120), Color3.fromRGB(30, 176, 74)),
	red = ColorSequence.new(Color3.fromRGB(255, 120, 110), Color3.fromRGB(226, 40, 50)),
	gold = ColorSequence.new(Color3.fromRGB(255, 222, 92), Color3.fromRGB(240, 150, 20)),
	purple = ColorSequence.new(Color3.fromRGB(196, 140, 255), Color3.fromRGB(120, 60, 220)),
}
local NORMAL_STROKE = Color3.fromRGB(22, 26, 58)
local TODAY_STROKE = Color3.fromRGB(255, 196, 40)
local NORMAL_CARD = Color3.fromRGB(255, 248, 232)
local SPECIAL_CARD = Color3.fromRGB(255, 226, 140)

local panel = gui:WaitForChild("Panel") :: GuiObject
local daysFrame = panel:WaitForChild("Days")
local template = gui:WaitForChild("Templates"):WaitForChild("DayCard") :: GuiObject
local statusLabel = panel:WaitForChild("Status") :: TextLabel
local primary = panel:WaitForChild("Claim") :: GuiButton
local secondary = panel:WaitForChild("Secondary") :: GuiButton
local dailyButton = menuGui:FindFirstChild("DailyButton", true) :: GuiButton?
local badge = dailyButton and dailyButton:FindFirstChild("Badge") :: GuiObject?

local cards: { GuiObject } = {}
local busy = false
local confirmUntil = 0
local stopPulse: (() -> ())? = nil
local primaryAction = "claim"
local secondaryAction = ""
local autoOpened = false
local spinNames: { [string]: string } = {}
for key, spin in ShopConfig.Spins do
	spinNames[key] = spin.Name
end

template.Visible = false

local function today(): number
	return math.floor(workspace:GetServerTimeNow() / 86400)
end

-- "claim", "claimed" o "broken"; día del ciclo que toca; racha actual
local function getState(): (string, number, number)
	local rewards = DataController.Get().Rewards
	local daily = rewards and rewards.Daily or { Streak = 0, LastDay = -1 }
	local day = today()
	local nextDay = daily.Streak % CYCLE + 1
	if daily.LastDay >= day then
		return "claimed", nextDay, daily.Streak
	elseif daily.Streak > 0 and daily.LastDay < day - 1 and type(daily.RestoreUntil) == "number" and workspace:GetServerTimeNow() >= daily.RestoreUntil then
		-- Pasó el plazo para salvar la racha: se perdió, vuelves al día 1
		return "claim", 1, 0
	elseif daily.Streak > 0 and daily.LastDay < day - 1 then
		return "broken", nextDay, daily.Streak
	end
	return "claim", nextDay, daily.Streak
end

local function shortText(reward: RewardsConfig.Reward): string
	if reward.Spin then
		return if string.find(reward.Spin, "Premium") then "PREMIUM" else "SPIN"
	elseif reward.Boost then
		return ("x%d %dm"):format(reward.Boost.Multiplier, reward.Boost.Minutes)
	elseif reward.Coins then
		return ("+%d"):format(reward.Coins)
	end
	return "GIFT"
end

local function formatTime(seconds: number): string
	seconds = math.max(0, math.floor(seconds))
	return ("%02d:%02d:%02d"):format(seconds // 3600, (seconds % 3600) // 60, seconds % 60)
end

local function setButton(button: GuiButton, text: string, style: string, iconKey: string?)
	local label = button:FindFirstChild("Label")
	if label and label:IsA("TextLabel") then
		label.Text = text
	end
	local gradient = button:FindFirstChildOfClass("UIGradient")
	if gradient then
		gradient.Color = GRADIENTS[style] or GRADIENTS.green
	end
	local icon = button:FindFirstChild("Icon")
	if icon and icon:IsA("ImageLabel") and iconKey then
		icon.Image = AssetIds.Images[iconKey] or ""
	end
end

-- Texto de la racha rota con el tiempo que queda para salvarla
local function brokenText(streak: number): string
	local rewards = DataController.Get().Rewards
	local restoreUntil = rewards and rewards.Daily and rewards.Daily.RestoreUntil
	if type(restoreUntil) == "number" then
		return ("You lost your %d-day streak! Save it within %s or start over."):format(streak, formatTime(restoreUntil - workspace:GetServerTimeNow()))
	end
	return ("You lost your %d-day streak! Save it or start over."):format(streak)
end

local function robux(productKey: string): number
	local product = ShopConfig.Products[productKey]
	return if product then product.Robux else 0
end

--------------------------------------------------------------------------------
-- Render
--------------------------------------------------------------------------------
local function buildCards()
	if #cards > 0 then
		return
	end
	for index, reward in RewardsConfig.Daily.Days do
		local card = template:Clone()
		card.Name = "Day" .. index
		card.LayoutOrder = index
		card.Visible = true
		local dayLabel = card:FindFirstChild("Day")
		if dayLabel and dayLabel:IsA("TextLabel") then
			dayLabel.Text = ("DAY %d"):format(index)
		end
		local icon = card:FindFirstChild("Icon")
		if icon and icon:IsA("ImageLabel") then
			icon.Image = AssetIds.Images[RewardsConfig.IconOf(reward)] or ""
		end
		local amount = card:FindFirstChild("Amount")
		if amount and amount:IsA("TextLabel") then
			amount.Text = shortText(reward)
		end
		card.BackgroundColor3 = if RewardsConfig.Daily.Highlight[index] then SPECIAL_CARD else NORMAL_CARD
		card.Parent = daysFrame
		cards[index] = card
	end
end

local function renderBadge()
	if badge then
		badge.Visible = getState() ~= "claimed"
	end
end

local shownState = ""
local function render()
	buildCards()
	local state, nextDay, streak = getState()
	shownState = state
	if stopPulse then
		stopPulse()
		stopPulse = nil
	end
	-- Lo reclamado de este ciclo (si la racha se rompió, sigue marcado hasta reclamar); al
	-- empezar un ciclo nuevo el calendario sale vacío
	local shownStreak = if state ~= "claimed" and nextDay == 1 then 0 else streak
	for index, card in cards do
		local done = card:FindFirstChild("Done")
		if done and done:IsA("GuiObject") then
			done.Visible = index <= shownStreak
		end
		local stroke = card:FindFirstChildOfClass("UIStroke")
		local highlighted = index == nextDay and state ~= "claimed"
		if stroke then
			stroke.Color = if highlighted then TODAY_STROKE else NORMAL_STROKE
			-- El grosor va en Scale (StrokeSizingMode ScaledSize): el de la plantilla es el
			-- normal y el día de hoy lo lleva doble
			local base = stroke:GetAttribute("BaseThickness")
			if type(base) ~= "number" then
				base = stroke.Thickness
				stroke:SetAttribute("BaseThickness", base)
			end
			stroke.Thickness = if highlighted then base * 2 else base
		end
		if highlighted then
			stopPulse = UiVfxController.Pulse(card)
		end
	end
	local reward = RewardsConfig.Daily.Days[nextDay]
	local rewardText = if reward then RewardsConfig.Describe(reward, spinNames) else ""
	if state == "claim" then
		statusLabel.Text = ("Day %d is ready: %s"):format(nextDay, rewardText)
		primaryAction = "claim"
		setButton(primary, "CLAIM", "green", "IconGift")
		secondary.Visible = false
	elseif state == "broken" then
		statusLabel.Text = brokenText(streak)
		primaryAction = "save"
		setButton(primary, ("SAVE · R$%d"):format(robux(RewardsConfig.Daily.RestoreProduct)), "gold", "IconRobux")
		secondaryAction = "startover"
		setButton(secondary, if os.clock() < confirmUntil then "SURE?" else "START OVER", "red", "IconCancel")
		secondary.Visible = true
	else
		statusLabel.Text = ("Next reward in %s"):format(formatTime((today() + 1) * 86400 - workspace:GetServerTimeNow()))
		primaryAction = "skip"
		setButton(primary, ("SKIP DAY · R$%d"):format(robux(RewardsConfig.Daily.SkipProduct)), "purple", "IconSkip")
		secondary.Visible = false
	end
	renderBadge()
end

--------------------------------------------------------------------------------
-- Acciones
--------------------------------------------------------------------------------
local function invoke(action: string): (boolean, any)
	local ok, success, result = pcall(function()
		return RewardsRemote:InvokeServer(action)
	end)
	if not ok then
		return false, "Connection error"
	end
	return success == true, result
end

local function feedback(ok: boolean, message: any, at: GuiObject)
	if ok then
		SfxController.Play("Purchase", { Group = "Ui" })
		UiVfxController.Burst("PurchaseSuccess", at, { Scale = 28 })
	else
		SfxController.Play("UIDenied", { Group = "Ui" })
		UiVfxController.Shake(at)
		if type(message) == "string" then
			DataController.Notify("Toast", { Text = message, Icon = "IconWarning" })
		end
	end
end

local function run(action: string, button: GuiButton)
	if busy then
		return
	end
	busy = true
	local _, nextDay = getState()
	local target: GuiObject = cards[nextDay] or button
	if action == "claim" then
		local ok, result = invoke("ClaimDaily")
		feedback(ok, result, if ok then target else button)
	elseif action == "save" then
		local ok, result = invoke("RestoreDaily")
		if not ok then
			feedback(false, result, button)
		end
	elseif action == "skip" then
		local ok, result = invoke("SkipDaily")
		if not ok then
			feedback(false, result, button)
		end
	elseif action == "startover" then
		if os.clock() < confirmUntil then
			confirmUntil = 0
			local ok, result = invoke("ClaimDaily")
			feedback(ok, result, if ok then cards[1] or button else button)
		else
			confirmUntil = os.clock() + CONFIRM_TIME
			SfxController.Play("UIDenied", { Group = "Ui" })
			UiVfxController.Shake(button)
			task.delay(CONFIRM_TIME + 0.05, render)
		end
	end
	busy = false
	render()
end

--------------------------------------------------------------------------------
-- Conexiones
--------------------------------------------------------------------------------
PanelController.Register("DailyRewards", panel, render)

UiVfxController.BindButton(primary, { Sound = false })
primary.Activated:Connect(function()
	run(primaryAction, primary)
end)
UiVfxController.BindButton(secondary, { Sound = false })
secondary.Activated:Connect(function()
	run(secondaryAction, secondary)
end)
local closeButton = panel:FindFirstChild("Close")
if closeButton and closeButton:IsA("GuiButton") then
	UiVfxController.BindButton(closeButton, { Sound = false })
	closeButton.Activated:Connect(function()
		PanelController.Close("DailyRewards")
	end)
end
if dailyButton then
	UiVfxController.BindButton(dailyButton)
	dailyButton.Activated:Connect(function()
		PanelController.Toggle("DailyRewards")
	end)
end

DataController.Changed:Connect(function()
	if PanelController.IsOpen("DailyRewards") then
		render()
	else
		renderBadge()
	end
end)

-- Cuenta atrás (y el cambio de día con el juego abierto)
local elapsed = 0
RunService.Heartbeat:Connect(function(dt)
	elapsed += dt
	if elapsed < 1 then
		return
	end
	elapsed = 0
	if PanelController.IsOpen("DailyRewards") then
		local state, _, streak = getState()
		if state == "claimed" then
			statusLabel.Text = ("Next reward in %s"):format(formatTime((today() + 1) * 86400 - workspace:GetServerTimeNow()))
		elseif state == "broken" then
			statusLabel.Text = brokenText(streak)
		end
		-- Se acabó el plazo con el panel abierto: pasa a reclamar el día 1
		if state ~= shownState then
			render()
		end
	end
	renderBadge()
end)

-- Se abre solo al entrar (después del menú principal) si hay premio por reclamar, y solo
-- cuando no hay ninguna otra pantalla delante: ni el menú principal, ni pantallas de carga
-- o transición, ni la de muerte, ni otro panel, ni el tutorial
local BLOCKING_GUIS = { "MainMenuGui", "MatchLoadingGui", "TransitionGui", "DeathGui", "SpectateGui" }

local function screenClear(): boolean
	if player:GetAttribute("InMenu") ~= false or player:GetAttribute("InTutorial") == true then
		return false
	end
	local status = player:GetAttribute("Status")
	if status ~= nil and status ~= "lobby" and status ~= "noplay" then
		return false
	end
	if PanelController.AnyOpen() then
		return false
	end
	local playerGui = player:FindFirstChildOfClass("PlayerGui")
	for _, name in BLOCKING_GUIS do
		local gui = playerGui and playerGui:FindFirstChild(name)
		if gui and gui:IsA("ScreenGui") and gui.Enabled then
			return false
		end
	end
	return true
end

local function tryAutoOpen()
	if autoOpened or not RewardsConfig.Daily.AutoOpen then
		return
	end
	local profile = DataController.Get()
	if not profile.Loaded or player:GetAttribute("InMenu") ~= false then
		return
	end
	-- Al jugador nuevo primero se le ofrece el tutorial (TutorialClient): se abre cuando
	-- conteste o lo termine
	if profile.Rewards and profile.Rewards.Tutorial == "" or player:GetAttribute("InTutorial") == true then
		return
	end
	autoOpened = true
	task.spawn(function()
		-- Espera a que la pantalla lleve AUTO_OPEN_DELAY segundos seguidos libre
		local clearFor = 0
		while getState() ~= "claimed" do
			if screenClear() then
				clearFor += 0.25
				if clearFor >= AUTO_OPEN_DELAY then
					PanelController.Open("DailyRewards")
					return
				end
			else
				clearFor = 0
			end
			task.wait(0.25)
		end
	end)
end
player:GetAttributeChangedSignal("InMenu"):Connect(tryAutoOpen)
DataController.Changed:Connect(tryAutoOpen)
tryAutoOpen()
renderBadge()
