--!strict
--[[
	PlatformControlsClient
	Tipo: LocalScript
	Ruta: StarterPlayer > StarterPlayerScripts > Client > PlatformControlsClient

	Controles para móvil y consola (además de teclado y ratón), según el dispositivo que
	estés usando (InputController):

	  Táctil (móvil / tablet)
	    · Todo lo de la derecha son botones táctiles de Roblox, iguales que el de correr:
	      correr, Shift Lock, dash, slide, arma, habilidades (con su icono y la cuenta
	      atrás) y los del combate cuerpo a cuerpo. Se colocan en arcos alrededor del
	      botón de saltar (TOUCH_RINGS), del tamaño de ese botón. Lo de la izquierda
	      (MENÚ, TIENDA, joystick...) no se toca. Las letras de las teclas se ocultan.
	    · Primera persona: pellizco (abrir del todo entra, cerrar sale).
	  Mando (consola)
	    · Las insignias de tecla de toda la interfaz enseñan el icono del botón del mando
	      que estás usando (Xbox, PlayStation...): InputController.ApplyBadge.
	    · Combate: manteniendo LT (bloquear), RT = contraataque, RB = patada, LB = patada
	      fuerte (MeleeClient). R3 dos veces = primera persona (CameraController).
	    · Cruceta arriba: MENÚ · cruceta derecha: TIENDA · cruceta abajo: emotes ·
	      cruceta izquierda: arma. En los paneles se navega con la cruceta, A pulsa y B
	      vuelve (PanelController).
	    · En el menú principal y en la pantalla de muerte se selecciona su botón principal.

	Insignias de tecla que actualiza: MENU (M), SHOP (B), emotes (G), las pestañas de la
	tienda (Q / E) y las ranuras del inventario (Q / R / T). Las del HUD (habilidades y
	arma) las pone su script.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local GuiService = game:GetService("GuiService")
local ContextActionService = game:GetService("ContextActionService")
local SettingsFolder = ReplicatedStorage:WaitForChild("Settings")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Controllers = Shared:WaitForChild("Controllers")
local EmotesConfig = require(SettingsFolder:WaitForChild("EmotesConfig"))
local InputController = require(Controllers:WaitForChild("InputController"))
local PanelController = require(Controllers:WaitForChild("PanelController"))
local UiVfxController = require(Controllers:WaitForChild("UiVfxController"))
local SfxController = require(Controllers:WaitForChild("SfxController"))
local AbilitiesConfig = require(SettingsFolder:WaitForChild("AbilitiesConfig"))

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local hud = playerGui:WaitForChild("HudGui", 30)
local menuGui = playerGui:WaitForChild("MenuGui", 30)
if not hud or not menuGui then
	warn("[PlatformControlsClient] Faltan HudGui o MenuGui.")
	return
end

local GAMEPAD_MENU_ACTION = "GamepadMenu"

type Badge = { Gui: string, Path: { string }, Key: Enum.KeyCode, Pad: Enum.KeyCode }
local BADGES: { Badge } = {
	{ Gui = "MenuGui", Path = { "Menu", "MenuButton", "Key" }, Key = Enum.KeyCode.M, Pad = Enum.KeyCode.DPadUp },
	{ Gui = "MenuGui", Path = { "Menu", "ShopButton", "Key" }, Key = Enum.KeyCode.B, Pad = Enum.KeyCode.DPadRight },
	{ Gui = "MenuGui", Path = { "Menu", "Row2", "EmotesButton", "Key" }, Key = EmotesConfig.ToggleKey, Pad = EmotesConfig.GamepadKey },
	{ Gui = "ShopGui", Path = { "Panel", "Tabs", "Daily", "Key" }, Key = Enum.KeyCode.Q, Pad = Enum.KeyCode.ButtonL1 },
	{ Gui = "ShopGui", Path = { "Panel", "Tabs", "Currency", "Key" }, Key = Enum.KeyCode.E, Pad = Enum.KeyCode.ButtonR1 },
}
-- Ranuras del inventario (las mismas teclas que en partida)
for _, section in { "Survivor", "Blind" } do
	for index, keys in AbilitiesConfig.SlotKeys do
		table.insert(BADGES, {
			Gui = "InventoryGui",
			Path = { "Panel", "Sections", section, "Equipped", "Slot" .. index, "Key" },
			Key = keys.Key,
			Pad = keys.Gamepad,
		})
	end
end

-- El botón de emotes vive en la barra de la izquierda (MenuGui > Menu > Row2) y solo abre la rueda.
-- Se busca dentro de Menu: en Hub hay otro EmotesButton (el del inventario)
local emoteButton = menuGui:WaitForChild("Menu"):FindFirstChild("EmotesButton", true) :: GuiButton?
local menuButton = menuGui:FindFirstChild("MenuButton", true) :: GuiObject?
local shopButton = menuGui:FindFirstChild("ShopButton", true) :: GuiObject?

--------------------------------------------------------------------------------
-- Insignias de tecla
--------------------------------------------------------------------------------
local function find(badge: Badge): TextLabel?
	local current: Instance? = playerGui:FindFirstChild(badge.Gui)
	for _, name in badge.Path do
		current = current and current:FindFirstChild(name)
	end
	return if current and current:IsA("TextLabel") then current else nil
end

local function renderBadges()
	for _, badge in BADGES do
		local label = find(badge)
		if label then
			InputController.ApplyBadge(label, badge.Key, badge.Pad)
		end
	end
end

--------------------------------------------------------------------------------
-- Disposición táctil: botones de Roblox (como el de correr) en arcos junto a saltar
--------------------------------------------------------------------------------
-- Cada arco: distancia al centro de saltar (en tamaños del botón de saltar) y las acciones
-- de ContextActionService que van en él, de izquierda a arriba. Las que no existan en ese
-- momento (p. ej. combate sin arma cuerpo a cuerpo) dejan su hueco a la siguiente.
local TOUCH_RINGS = {
	{ Radius = 1.3, Actions = { "MovementDash", "MovementSlide", "EquipWeapon", "SprintAction", "CustomShiftLock" } },
	{ Radius = 2.35, Actions = { "AbilitySlot1", "AbilitySlot2", "AbilitySlot3", "GameWhistle" } },
	{ Radius = 3.4, Actions = { "MeleeBlock", "MeleeCounter", "MeleeKick", "MeleeHeavyKick" } },
}
local BUTTON_SCALE = 0.78 -- tamaño de cada botón respecto al de saltar
local ARC_FROM, ARC_TO = 180, 275 -- grados: 180 = a la izquierda de saltar, 270 = encima

-- Nombres de acción reales de los botones de correr y Shift Lock (CustomMovementController)
local ACTION_ALIASES = {
	SprintAction = { "CustomMovementSprint" },
	CustomShiftLock = { "CustomShiftLockToggle" },
}

local abilityBar = hud:FindFirstChild("AbilityBar") :: GuiObject?

local function jumpButton(): GuiObject?
	local touchGui = playerGui:FindFirstChild("TouchGui")
	local frame = touchGui and touchGui:FindFirstChild("TouchControlFrame")
	local jump = frame and frame:FindFirstChild("JumpButton")
	return if jump and jump:IsA("GuiObject") then jump else nil
end

local function actionButton(actionName: string): GuiObject?
	for _, name in ACTION_ALIASES[actionName] or { actionName } do
		local ok, button = pcall(function()
			return ContextActionService:GetButton(name)
		end)
		if ok and button and button:IsA("GuiObject") then
			return button
		end
	end
	return nil
end

local function layoutTouch()
	local jump = jumpButton()
	if not jump or jump.AbsoluteSize.X <= 0 then
		return
	end
	local jumpSize = jump.AbsoluteSize.X
	local center = jump.AbsolutePosition + jump.AbsoluteSize / 2
	local size = math.floor(jumpSize * BUTTON_SCALE)
	for _, ring in TOUCH_RINGS do
		local present = {}
		for _, actionName in ring.Actions do
			local button = actionButton(actionName)
			if button and button.Parent then
				table.insert(present, button)
			end
		end
		local count = #present
		for index, button in present do
			local t = if count > 1 then (index - 1) / (count - 1) else 0.5
			local angle = math.rad(ARC_FROM + (ARC_TO - ARC_FROM) * t)
			local point = center + Vector2.new(math.cos(angle), math.sin(angle)) * jumpSize * ring.Radius
			local parent = button.Parent :: GuiObject
			local origin = if parent:IsA("GuiObject") then parent.AbsolutePosition else Vector2.zero
			button.AnchorPoint = Vector2.new(0.5, 0.5)
			button.Size = UDim2.fromOffset(size, size)
			button.Position = UDim2.fromOffset(point.X - origin.X, point.Y - origin.Y)
		end
	end
end

local function applyLayout()
	local touch = InputController.GetMode() == "Touch"
	-- En táctil la barra de habilidades del HUD la sustituyen los botones de Roblox
	if abilityBar then
		abilityBar.Visible = not touch
	end
	if touch then
		layoutTouch()
	end
end

-- Los botones aparecen y desaparecen (arma, combate, habilidades): se recolocan solos
task.spawn(function()
	while true do
		task.wait(0.3)
		if InputController.GetMode() == "Touch" then
			applyLayout()
		end
	end
end)

--------------------------------------------------------------------------------
-- Mando: cruceta arriba = MENÚ, derecha = TIENDA
--------------------------------------------------------------------------------
ContextActionService:BindAction(GAMEPAD_MENU_ACTION, function(_, state, input)
	-- Mientras se navega por un panel, la cruceta mueve la selección
	if state ~= Enum.UserInputState.Begin or not menuGui.Enabled or GuiService.SelectedObject ~= nil then
		return Enum.ContextActionResult.Pass
	end
	if input.KeyCode == Enum.KeyCode.DPadUp and menuButton and menuButton.Visible then
		SfxController.Play("UIPress", { Group = "Ui" })
		UiVfxController.Ring(menuButton)
		PanelController.Toggle("Hub")
		return Enum.ContextActionResult.Sink
	elseif input.KeyCode == Enum.KeyCode.DPadRight and shopButton and shopButton.Visible then
		SfxController.Play("UIPress", { Group = "Ui" })
		UiVfxController.Ring(shopButton)
		if PanelController.IsOpen("Shop") then
			PanelController.Close("Shop")
		else
			PanelController.Open("Shop", "Daily")
		end
		return Enum.ContextActionResult.Sink
	end
	return Enum.ContextActionResult.Pass
end, false, Enum.KeyCode.DPadUp, Enum.KeyCode.DPadRight)

-- Pantallas que no son paneles: se selecciona su botón principal con mando
local function focusScreens()
	if InputController.GetMode() ~= "Gamepad" or PanelController.AnyOpen() then
		return
	end
	local selected = GuiService.SelectedObject
	if selected and selected:IsDescendantOf(playerGui) and selected.Visible then
		return
	end
	local mainMenu = playerGui:FindFirstChild("MainMenuGui")
	local play = mainMenu and mainMenu:FindFirstChild("Play", true)
	local death = playerGui:FindFirstChild("DeathGui")
	local revive = death and death:FindFirstChild("Revive")
	if mainMenu and mainMenu:IsA("ScreenGui") and mainMenu.Enabled and play and play:IsA("GuiButton") then
		GuiService.SelectedObject = play
	elseif death and death:IsA("ScreenGui") and death.Enabled and revive and revive:IsA("GuiButton") and revive.Visible then
		GuiService.SelectedObject = revive
	end
end

for _, name in { "MainMenuGui", "DeathGui" } do
	local screen = playerGui:WaitForChild(name, 30)
	if screen and screen:IsA("ScreenGui") then
		screen:GetPropertyChangedSignal("Enabled"):Connect(function()
			if screen.Enabled then
				task.defer(focusScreens)
			elseif GuiService.SelectedObject and GuiService.SelectedObject:IsDescendantOf(screen) then
				GuiService.SelectedObject = nil
			end
		end)
	end
end

--------------------------------------------------------------------------------
-- Botón de emotes de la barra de la izquierda (para quien no tiene tecla G)
--------------------------------------------------------------------------------
if emoteButton then
	UiVfxController.BindButton(emoteButton)
	emoteButton.Activated:Connect(function()
		PanelController.Toggle("EmoteWheel")
	end)
end

--------------------------------------------------------------------------------
-- Conexiones
--------------------------------------------------------------------------------
InputController.Changed:Connect(function()
	renderBadges()
	applyLayout()
	focusScreens()
end)
hud:GetPropertyChangedSignal("AbsoluteSize"):Connect(applyLayout)
-- El botón de saltar de Roblox aparece cuando el personaje carga
playerGui.ChildAdded:Connect(function(child)
	if child.Name == "TouchGui" then
		task.delay(0.5, applyLayout)
	end
end)
player.CharacterAdded:Connect(function()
	task.delay(1, applyLayout)
end)
local shopGui = playerGui:WaitForChild("ShopGui", 30)
if shopGui then
	renderBadges()
end
renderBadges()
applyLayout()
focusScreens()
