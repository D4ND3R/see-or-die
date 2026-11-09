--!strict
--[[
	MenuClient
	Tipo: LocalScript
	Ruta: StarterPlayer > StarterPlayerScripts > Client > MenuClient

	Botones de la izquierda (MenuGui > Menu) y panel MENÚ (MenuGui > Hub):
	  · Menú: abre el panel MENÚ (siempre; en partida, las secciones del lobby salen con
	    candado y solo se pueden abrir Ajustes y Códigos; los créditos solo
	    salen en el menú principal).
	  · Tienda: solo en el lobby (la abre ShopClient).
	  · Jugando / No juego: solo en el lobby. Con "No juego" no entras en las rondas ni
	    votas (ChangeStateRemote cambia el estado lobby ↔ noplay en el servidor). Enseña
	    el hijo Playing o Resting según el estado.
	  · Espectear: solo en el lobby mientras se juega una ronda (SpectateClient).
	  · Ir al lobby: solo en partida. Hay que pulsarlo dos veces seguidas (para no salir
	    sin querer); quedas eliminado y vuelves al lobby (RoundRemote "LeaveMatch").
	  · Ajustes: siempre (lobby, partida y mirando); abre o cierra el panel AJUSTES.
	La barra va a la izquierda, centrada: mosaicos grandes MENU (tecla M) y SHOP (tecla B)
	y debajo una cuadrícula (Row) con los botones pequeños. Si no cabe en pantallas bajas
	(móviles), se encoge con un UIScale "FitScale".
	Encima de la barra hay un botón pequeño (MenuGui > MenuToggle, flecha ◀/▶) que la
	esconde por la izquierda y la vuelve a sacar.
	El botón + de las monedas (HudGui > Currency > Coins > Plus) abre la tienda de monedas.
	"Back to lobby" tapa la pantalla con la cortina de transición antes de salir.

	Mosaicos del MENÚ: Habilidades, Armas, Emotes, Tienda, Pases y Monedas los abren sus
	propios scripts; aquí se conectan Ajustes y Códigos (canjear un código
	dentro de la partida; el panel es CodesGui, de CodesClient) y se rellenan los contadores
	(Badge) y las estadísticas.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local SettingsFolder = game:GetService("ReplicatedStorage"):WaitForChild("Settings")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Controllers = Shared:WaitForChild("Controllers")
local AbilitiesConfig = require(SettingsFolder:WaitForChild("AbilitiesConfig"))
local WeaponsConfig = require(SettingsFolder:WaitForChild("WeaponsConfig"))
local DataController = require(Controllers:WaitForChild("DataController"))
local PanelController = require(Controllers:WaitForChild("PanelController"))
local SfxController = require(Controllers:WaitForChild("SfxController"))
local UiVfxController = require(Controllers:WaitForChild("UiVfxController"))
local TransitionController = require(Controllers:WaitForChild("TransitionController"))
local UICorrectionController = require(Controllers:WaitForChild("UICorrectionController"))
local Remotes = Shared:WaitForChild("Remotes")
local RoundRemote = Remotes:WaitForChild("RoundRemote") :: RemoteEvent
local ChangeStateRemote = Remotes:WaitForChild("ChangeStateRemote") :: RemoteFunction

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local menuGui = playerGui:WaitForChild("MenuGui", 30)
if not menuGui then
	warn("[MenuClient] Falta StarterGui > MenuGui.")
	return
end

local CONFIRM_TIME = 3
local COLLAPSE_TIME = 0.35
local COLLAPSED_ANCHOR = 1.1 -- con la X anclada a la derecha, la barra queda fuera de la pantalla
local TOGGLE_GAP = 8 -- px entre el botón de plegar y el primer botón de la barra
local FIT_MARGIN = 100 -- px libres arriba y abajo de la barra (abajo está el botón del arma)
local MIN_FIT_SCALE = 0.55
local LOBBY_TILES = { "InventoryButton", "WeaponsButton", "EmotesButton", "ShopButton", "PassesButton", "CurrencyButton" }

local menu = menuGui:WaitForChild("Menu")
local hub = menuGui:FindFirstChild("Hub")
-- Emotes también va en Menu > Row (lo conecta PlatformControlsClient)
-- Los botones pequeños van dentro de Menu > Row: se buscan en toda la barra
local menuButton = menu:FindFirstChild("MenuButton", true)
local shopButton = menu:FindFirstChild("ShopButton", true)
local lobbyButton = menu:FindFirstChild("LobbyButton", true)
local participateButton = menu:FindFirstChild("ParticipateButton", true)
local settingsButton = menu:FindFirstChild("SettingsButton", true)
local menuToggle = menuGui:FindFirstChild("MenuToggle")
local confirmUntil = 0
local changingState = false
local collapsed = false

local function text(parent: Instance?, name: string): TextLabel?
	local found = parent and parent:FindFirstChild(name, true)
	return if found and found:IsA("TextLabel") then found else nil
end

local function inLobby(): boolean
	local status = player:GetAttribute("Status")
	return status == nil or status == "lobby" or status == "noplay" or status == "spectator"
end

local function inMatch(): boolean
	local round = workspace:GetAttribute("RoundStatus")
	return player:GetAttribute("Status") == "game" and (round == "loading" or round == "ingame")
end

local function formatNumber(value: number): string
	local textValue = tostring(math.floor(value))
	local result = textValue:reverse():gsub("(%d%d%d)", "%1,"):reverse()
	return (result:gsub("^,", ""))
end

local fitScale = menu:FindFirstChild("FitScale")
if not fitScale then
	fitScale = Instance.new("UIScale")
	fitScale.Name = "FitScale"
	fitScale.Parent = menu
end

-- Encoge la barra si sus botones visibles no caben en la pantalla
local function fitMenu()
	if not menu:IsA("GuiObject") or not fitScale or not fitScale:IsA("UIScale") then
		return
	end
	local layout = menu:FindFirstChildOfClass("UIListLayout")
	if not layout then
		return
	end
	-- AbsoluteContentSize ya viene escalado por FitScale
	local needed = layout.AbsoluteContentSize.Y / math.max(fitScale.Scale, 0.01)
	local available = (menuGui :: ScreenGui).AbsoluteSize.Y - FIT_MARGIN * 2
	fitScale.Scale = math.clamp(available / math.max(needed, 1), MIN_FIT_SCALE, 1)
end

-- El botón de plegar va justo encima del primer botón visible de la barra (los botones
-- están centrados en vertical dentro de Menu)
local function placeToggle()
	if not menuToggle or not menuToggle:IsA("GuiObject") or not menu:IsA("GuiObject") then
		return
	end
	local layout = menu:FindFirstChildOfClass("UIListLayout")
	local contentHeight = if layout then layout.AbsoluteContentSize.Y else menu.AbsoluteSize.Y
	local top = menu.AbsolutePosition.Y + (menu.AbsoluteSize.Y - contentHeight) / 2 - (menuGui :: ScreenGui).AbsolutePosition.Y
	local canvasTop = UICorrectionController.ToCanvas(menuGui, Vector2.new(0, top)).Y
	menuToggle.Position = UDim2.new(0, 10, 0, canvasTop - TOGGLE_GAP)
end

-- Plegada: la barra sale por la izquierda (se mueve el AnchorPoint para no pelear con la
-- animación de entrada, que usa Position) y la flecha apunta hacia fuera
local function setCollapsed(value: boolean, instant: boolean?)
	collapsed = value
	if not menu:IsA("GuiObject") then
		return
	end
	local goal = Vector2.new(if value then COLLAPSED_ANCHOR else 0, menu.AnchorPoint.Y)
	if instant then
		menu.AnchorPoint = goal
	else
		TweenService:Create(menu, TweenInfo.new(COLLAPSE_TIME, Enum.EasingStyle.Back, if value then Enum.EasingDirection.In else Enum.EasingDirection.Out), {
			AnchorPoint = goal,
		}):Play()
	end
	local glyph = menuToggle and menuToggle:FindFirstChild("Glyph")
	if glyph and glyph:IsA("TextLabel") then
		glyph.Text = if value then "▶" else "◀"
	end
	if value then
		PanelController.Close("Hub")
	end
end

local function updateButtons()
	local lobby = inLobby()
	if shopButton and shopButton:IsA("GuiObject") then
		shopButton.Visible = lobby
	end
	if participateButton and participateButton:IsA("GuiObject") then
		local status = player:GetAttribute("Status")
		participateButton.Visible = status == "lobby" or status == "noplay"
		local playing = participateButton:FindFirstChild("Playing")
		local resting = participateButton:FindFirstChild("Resting")
		if playing and playing:IsA("GuiObject") then
			playing.Visible = status ~= "noplay"
		end
		if resting and resting:IsA("GuiObject") then
			resting.Visible = status == "noplay"
		end
	end
	if lobbyButton and lobbyButton:IsA("GuiObject") then
		lobbyButton.Visible = inMatch()
		local label = text(lobbyButton, "Label")
		if label then
			label.Text = if os.clock() < confirmUntil then "Sure?" else "Go to lobby"
		end
	end
	if hub then
		for _, name in LOBBY_TILES do
			local tile = hub:FindFirstChild(name, true)
			local lock = tile and tile:FindFirstChild("Lock")
			if lock and lock:IsA("GuiObject") then
				lock.Visible = not lobby
			end
		end
	end
	fitMenu()
end

local function updateHub()
	if not hub then
		return
	end
	local profile = DataController.Get()
	local abilities = hub:FindFirstChild("InventoryButton", true)
	local abilitiesBadge = abilities and text(abilities:FindFirstChild("Badge"), "Text")
	if abilitiesBadge then
		-- Cuántas tienes de todas las que se pueden conseguir (sin las propias de los modos)
		local owned, total = 0, 0
		for id, ability in AbilitiesConfig.Abilities do
			if AbilitiesConfig.Slots[ability.Category] then
				total += 1
				if profile.Owned and profile.Owned.Abilities and profile.Owned.Abilities[id] then
					owned += 1
				end
			end
		end
		abilitiesBadge.Text = ("%d/%d"):format(owned, total)
	end
	local weapons = hub:FindFirstChild("WeaponsButton", true)
	local weaponBadge = weapons and text(weapons:FindFirstChild("Badge"), "Text")
	if weaponBadge then
		local weapon = WeaponsConfig[profile.Weapon or ""]
		weaponBadge.Text = if weapon then string.upper(weapon.DisplayName) else "—"
	end
	local stats = hub:FindFirstChild("StatsTile", true)
	local statsValue = stats and text(stats, "Value")
	if statsValue then
		local kills = profile.Stats and profile.Stats.Kills or 0
		statsValue.Text = ("%s WINS · %s KOs"):format(formatNumber(profile.Wins or 0), formatNumber(kills))
	end
end

--------------------------------------------------------------------------------
-- Conexiones
--------------------------------------------------------------------------------
if hub and hub:IsA("GuiObject") then
	PanelController.Register("Hub", hub, updateHub)
	local closeButton = hub:FindFirstChild("Close")
	if closeButton and closeButton:IsA("GuiButton") then
		UiVfxController.BindButton(closeButton, { Sound = false })
		closeButton.Activated:Connect(function()
			PanelController.Close("Hub")
		end)
	end
	local hubPanels: { [string]: string } = { SettingsButton = "Settings", CodesButton = "Codes" }
	for name, panelName in hubPanels do
		local tile = hub:FindFirstChild(name, true)
		if tile and tile:IsA("GuiButton") then
			UiVfxController.BindButton(tile, { Hover = true })
			tile.Activated:Connect(function()
				PanelController.Open(panelName)
			end)
		end
	end
	-- Mosaicos con candado (en partida): avisan en vez de abrir
	for _, name in LOBBY_TILES do
		local tile = hub:FindFirstChild(name, true)
		if tile and tile:IsA("GuiButton") then
			UiVfxController.BindButton(tile, { Hover = true })
			tile.Activated:Connect(function()
				if not inLobby() then
					SfxController.Play("UIDenied", { Group = "Ui" })
					UiVfxController.Shake(tile)
				end
			end)
		end
	end
end

if menuToggle and menuToggle:IsA("GuiButton") then
	UiVfxController.BindButton(menuToggle)
	menuToggle.Activated:Connect(function()
		setCollapsed(not collapsed)
	end)
end

if menuButton and menuButton:IsA("GuiButton") then
	UiVfxController.BindButton(menuButton)
	menuButton.Activated:Connect(function()
		PanelController.Toggle("Hub")
	end)
end

if settingsButton and settingsButton:IsA("GuiButton") then
	UiVfxController.BindButton(settingsButton)
	settingsButton.Activated:Connect(function()
		PanelController.Toggle("Settings")
	end)
end

if lobbyButton and lobbyButton:IsA("GuiButton") then
	UiVfxController.BindButton(lobbyButton)
	lobbyButton.Activated:Connect(function()
		if not inMatch() then
			return
		end
		if os.clock() < confirmUntil then
			confirmUntil = 0
			SfxController.Play("UIEquip", { Group = "Ui" })
			-- La cortina tapa la pantalla y luego se sale (se destapa con el personaje nuevo)
			task.spawn(function()
				TransitionController.Cover({ Text = "BACK TO THE LOBBY", Hold = 8 })
				RoundRemote:FireServer("LeaveMatch")
			end)
		else
			confirmUntil = os.clock() + CONFIRM_TIME
			UiVfxController.Shake(lobbyButton)
			SfxController.Play("UIDenied", { Group = "Ui" })
			task.delay(CONFIRM_TIME + 0.05, updateButtons)
		end
		updateButtons()
	end)
end

if participateButton and participateButton:IsA("GuiButton") then
	UiVfxController.BindButton(participateButton)
	participateButton.Activated:Connect(function()
		if changingState then
			return
		end
		changingState = true
		local ok, result = pcall(function()
			return ChangeStateRemote:InvokeServer()
		end)
		changingState = false
		if ok and (result == "lobby" or result == "noplay") then
			local resting = result == "noplay"
			UiVfxController.Pop(participateButton, 0.15)
			UiVfxController.Burst(if resting then "TabSwitch" else "PurchaseSuccess", participateButton, { Scale = 22 })
			DataController.Notify("Toast", {
				Text = if resting then "You won't join rounds anymore. Press the button again to play." else "You're back in! You'll join the next round.",
				Icon = if resting then "IconNoPlay" else "IconPlayers",
			})
		else
			SfxController.Play("UIDenied", { Group = "Ui" })
			UiVfxController.Shake(participateButton)
		end
		updateButtons()
	end)
end

player:GetAttributeChangedSignal("Status"):Connect(updateButtons)
workspace:GetAttributeChangedSignal("RoundStatus"):Connect(updateButtons)
menuGui:GetPropertyChangedSignal("AbsoluteSize"):Connect(fitMenu)
if menu:IsA("GuiObject") then
	menu:GetPropertyChangedSignal("AbsolutePosition"):Connect(placeToggle)
	menu:GetPropertyChangedSignal("AbsoluteSize"):Connect(placeToggle)
end
UICorrectionController.Changed:Connect(placeToggle)
-- SpectateClient enseña u oculta su botón por su cuenta: el layout cambia de tamaño
local menuLayout = menu:FindFirstChildOfClass("UIListLayout")
if menuLayout then
	menuLayout:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(fitMenu)
	menuLayout:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(placeToggle)
end

-- Teclas: M abre el MENÚ y B la tienda (como las letras de los mosaicos)
UserInputService.InputBegan:Connect(function(input, processed)
	if processed or UserInputService:GetFocusedTextBox() then
		return
	end
	if input.KeyCode == Enum.KeyCode.M and menuButton and menuButton:IsA("GuiObject") and menuButton.Visible then
		UiVfxController.Ring(menuButton)
		SfxController.Play("UIPress", { Group = "Ui" })
		PanelController.Toggle("Hub")
	elseif input.KeyCode == Enum.KeyCode.B and shopButton and shopButton:IsA("GuiObject") and shopButton.Visible then
		UiVfxController.Ring(shopButton)
		SfxController.Play("UIPress", { Group = "Ui" })
		if PanelController.IsOpen("Shop") then
			PanelController.Close("Shop")
		else
			PanelController.Open("Shop", "Daily")
		end
	end
end)

-- Botón + de las monedas: tienda de monedas (solo en el lobby)
local hudGui = playerGui:WaitForChild("HudGui", 10)
local plusButton = hudGui and hudGui:FindFirstChild("Plus", true)
if plusButton and plusButton:IsA("GuiButton") then
	UiVfxController.BindButton(plusButton)
	plusButton.Activated:Connect(function()
		if inLobby() then
			PanelController.Open("Shop", "Currency")
		else
			SfxController.Play("UIDenied", { Group = "Ui" })
			UiVfxController.Shake(plusButton)
		end
	end)
end
DataController.Changed:Connect(function()
	if PanelController.IsOpen("Hub") then
		updateHub()
	end
end)
updateButtons()
updateHub()
placeToggle()
