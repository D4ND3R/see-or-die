--!strict
--[[
	PlatformControlsClient
	Tipo: LocalScript
	Ruta: StarterPlayer > StarterPlayerScripts > Client > PlatformControlsClient

	Controles para móvil y consola (además de teclado y ratón), según el dispositivo que
	estés usando (InputController):

	  Táctil (móvil / tablet)
	    · Las ranuras de habilidades y el arma se tocan; se colocan a la
	      derecha junto al botón de saltar de Roblox (lejos del joystick de la izquierda)
	      para manejarlas con el pulgar. Las letras de las teclas se ocultan.
	    · El movimiento, saltar, correr y la cámara son los táctiles de Roblox (sprint y
	      Shift Lock tienen su botón propio).
	  Mando (consola)
	    · Las letras de las teclas se cambian por botones del mando (X, RB, LB, B, Y...).
	    · Cruceta arriba: MENÚ · cruceta derecha: TIENDA · cruceta abajo: emotes ·
	      cruceta izquierda: arma. En los paneles se navega con la cruceta, A pulsa y B
	      vuelve (PanelController).
	    · En el menú principal y en la pantalla de muerte se selecciona su botón principal.

	Insignias de tecla que actualiza: MENU (M), SHOP (B), arma (C), emotes (G) y las
	pestañas de la tienda (Q / E).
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

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local hud = playerGui:WaitForChild("HudGui", 30)
local menuGui = playerGui:WaitForChild("MenuGui", 30)
if not hud or not menuGui then
	warn("[PlatformControlsClient] Faltan HudGui o MenuGui.")
	return
end

local GAMEPAD_MENU_ACTION = "GamepadMenu"
local TOUCH_GAP = 0.18 -- hueco entre los botones táctiles y el de saltar (fracción del botón de saltar)
-- Si aún no existe el botón de saltar de Roblox: su tamaño y su margen con la esquina, como
-- fracción del lado menor de la pantalla
local DEFAULT_JUMP = 0.15
local DEFAULT_MARGIN = 0.04

type Badge = { Gui: string, Path: { string }, Key: Enum.KeyCode, Pad: Enum.KeyCode }
local BADGES: { Badge } = {
	{ Gui = "MenuGui", Path = { "Menu", "MenuButton", "Key" }, Key = Enum.KeyCode.M, Pad = Enum.KeyCode.DPadUp },
	{ Gui = "MenuGui", Path = { "Menu", "ShopButton", "Key" }, Key = Enum.KeyCode.B, Pad = Enum.KeyCode.DPadRight },
	{ Gui = "HudGui", Path = { "WeaponSlot", "Key" }, Key = Enum.KeyCode.F, Pad = Enum.KeyCode.DPadLeft },
	{ Gui = "MenuGui", Path = { "Menu", "Row2", "EmotesButton", "Key" }, Key = EmotesConfig.ToggleKey, Pad = EmotesConfig.GamepadKey },
	{ Gui = "ShopGui", Path = { "Panel", "Tabs", "Daily", "Key" }, Key = Enum.KeyCode.Q, Pad = Enum.KeyCode.ButtonL1 },
	{ Gui = "ShopGui", Path = { "Panel", "Tabs", "Currency", "Key" }, Key = Enum.KeyCode.E, Pad = Enum.KeyCode.ButtonR1 },
}

local abilityBar = hud:FindFirstChild("AbilityBar") :: GuiObject?
local weaponSlot = hud:FindFirstChild("WeaponSlot") :: GuiObject?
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
			local text = InputController.KeyLabel(badge.Key, badge.Pad)
			label.Text = text
			label.Visible = text ~= ""
		end
	end
end

--------------------------------------------------------------------------------
-- Disposición táctil: todo lo que se pulsa con el pulgar derecho, junto a saltar
--------------------------------------------------------------------------------
type Saved = { Position: UDim2, Anchor: Vector2 }
local moved: { [GuiObject]: Saved } = {}

-- Mueve un elemento; la animación de entrada (UiAnimator) entra hasta la posición nueva
local function place(gui: GuiObject, position: UDim2, anchor: Vector2)
	if not moved[gui] then
		local origin = gui:GetAttribute("EntranceOrigin")
		moved[gui] = { Position = if typeof(origin) == "UDim2" then origin else gui.Position, Anchor = gui.AnchorPoint }
	end
	gui.AnchorPoint = anchor
	gui.Position = position
	if gui:GetAttribute("Entrance") ~= nil then
		gui:SetAttribute("EntranceOrigin", position)
	end
end

local function restoreLayout()
	for gui, saved in moved do
		gui.AnchorPoint = saved.Anchor
		gui.Position = saved.Position
		if gui:GetAttribute("Entrance") ~= nil then
			gui:SetAttribute("EntranceOrigin", saved.Position)
		end
	end
	table.clear(moved)
end

local function jumpButton(): GuiObject?
	local touchGui = playerGui:FindFirstChild("TouchGui")
	local frame = touchGui and touchGui:FindFirstChild("TouchControlFrame")
	local jump = frame and frame:FindFirstChild("JumpButton")
	return if jump and jump:IsA("GuiObject") then jump else nil
end

local function layoutTouch()
	local jump = jumpButton()
	local touchGui = jump and jump:FindFirstAncestorWhichIsA("ScreenGui")
	local area = (hud :: ScreenGui).AbsoluteSize
	if area.X <= 0 or area.Y <= 0 then
		return
	end
	-- El botón de saltar de Roblox no va en Scale: se mide en pantalla (su tamaño y sus
	-- márgenes con la esquina inferior derecha) y lo de aquí se coloca en Scale de HudGui
	local shortSide = math.min(area.X, area.Y)
	local size = if jump then jump.AbsoluteSize else Vector2.one * shortSide * DEFAULT_JUMP
	local right, bottom = shortSide * DEFAULT_MARGIN, shortSide * DEFAULT_MARGIN
	if jump and touchGui then
		local screen = touchGui.AbsoluteSize
		right = screen.X - (jump.AbsolutePosition.X + size.X)
		bottom = screen.Y - (jump.AbsolutePosition.Y + size.Y)
	end
	local gap = size.Y * TOUCH_GAP
	local function fromCorner(x: number, y: number): UDim2
		return UDim2.fromScale(1 - x / area.X, 1 - y / area.Y)
	end
	local columnRight = right + size.X + gap
	-- Habilidades: columna a la izquierda del botón de saltar
	if abilityBar then
		place(abilityBar, fromCorner(columnRight, bottom), Vector2.new(1, 1))
	end
	-- Arma justo encima de saltar
	if weaponSlot then
		place(weaponSlot, fromCorner(right + size.X / 2, bottom + size.Y + gap * 2.1), Vector2.new(0.5, 1))
	end
end

local function applyLayout()
	if InputController.GetMode() == "Touch" then
		layoutTouch()
	else
		restoreLayout()
	end
end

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
