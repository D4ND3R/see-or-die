--!strict
--[[
	PanelController
	Tipo: ModuleScript (solo cliente)
	Ruta: ReplicatedStorage > Shared > Controllers > PanelController

	Paneles del menú (MENÚ, habilidades, armas, emotes, tienda, ajustes, créditos): solo uno
	abierto a la vez, con la animación de UiVfxController. Mientras hay uno abierto el
	Shift Lock suelta el ratón.

	  PanelController.Register(name, panel, onOpen?, onClose?)
	  PanelController.Open(name, argumento?) / Close(name) / Toggle(name) / CloseAll()
	  PanelController.Back(name)        botón Volver: al panel MENÚ ("Hub") si existe
	  PanelController.IsOpen(name) / AnyOpen()
	  PanelController.LobbyOnly(name)   se cierra solo al salir del lobby
	  PanelController.SetTabSelected(pestaña, elegida)
	  PanelController.SetHubAvailable(bool)   false en el menú principal (Volver cierra)

	Al registrar un panel se conectan solos:
	  · su botón "Back" (Volver),
	  · los botones con el atributo "OpensPanel" (atajos a otra sección; el atributo
	    "ShopTab" se pasa como argumento al abrir, p. ej. la pestaña de la tienda).

	Con mando (InputController): al abrir un panel se selecciona su botón principal
	(PRIMARY_BUTTONS o el primero visible) para moverse con la cruceta y A, y el botón B
	hace de Volver.
]]

local Players = game:GetService("Players")
local GuiService = game:GetService("GuiService")
local ContextActionService = game:GetService("ContextActionService")

local UiVfxController = require(script.Parent:WaitForChild("UiVfxController"))
local InputController = require(script.Parent:WaitForChild("InputController"))

local BACK_ACTION = "PanelBack"
-- Botón que se selecciona al abrir un panel con mando (el primero que exista y se vea)
local PRIMARY_BUTTONS = { "Claim", "Yes", "Redeem", "Invite", "Equip", "Input", "Close" }

type Entry = {
	Panel: GuiObject,
	OnOpen: ((argument: any) -> ())?,
	OnClose: (() -> ())?,
	LobbyOnly: boolean,
}

local PanelController = {}

local player = Players.LocalPlayer
local entries: { [string]: Entry } = {}
local openName: string? = nil
local hubAvailable = true -- en el menú principal no hay panel MENÚ al que volver

local shiftLock: any = nil
task.spawn(function()
	local playerScripts = player:WaitForChild("PlayerScripts")
	local controller = playerScripts:WaitForChild("CustomMovementController", 30)
	local movementModules = controller and controller:WaitForChild("Modules", 10)
	local module = movementModules and movementModules:WaitForChild("ShiftLockController", 10)
	if module and module:IsA("ModuleScript") then
		shiftLock = require(module) :: any
	end
end)

local function releaseMouse(released: boolean)
	if shiftLock then
		shiftLock.RequestMouseRelease("MenuPanel", released)
	end
end

local function firstButton(panel: GuiObject): GuiObject?
	for _, buttonName in PRIMARY_BUTTONS do
		local found = panel:FindFirstChild(buttonName, true)
		if found and found:IsA("GuiObject") and found.Visible and (found:IsA("GuiButton") or found:IsA("TextBox")) then
			return found
		end
	end
	for _, descendant in panel:GetDescendants() do
		if descendant:IsA("GuiButton") and descendant.Visible then
			return descendant
		end
	end
	return nil
end

-- Con mando, la selección va al panel abierto para moverse con la cruceta
local function focusPanel(panel: GuiObject)
	if InputController.GetMode() ~= "Gamepad" or not panel.Visible then
		return
	end
	local button = firstButton(panel)
	if button then
		GuiService.SelectedObject = button
	end
end

local function bindBack(enabled: boolean)
	if not enabled then
		ContextActionService:UnbindAction(BACK_ACTION)
		return
	end
	ContextActionService:BindActionAtPriority(BACK_ACTION, function(_, state)
		if state == Enum.UserInputState.Begin and openName then
			PanelController.Back(openName)
		end
		return Enum.ContextActionResult.Sink
	end, false, Enum.ContextActionPriority.High.Value + 10, Enum.KeyCode.ButtonB)
end

local function bindShortcuts(name: string, panel: GuiObject)
	local back = panel:FindFirstChild("Back")
	if back and back:IsA("GuiButton") then
		UiVfxController.BindButton(back)
		back.Activated:Connect(function()
			PanelController.Back(name)
		end)
	end
	for _, descendant in panel:GetDescendants() do
		local target = descendant:GetAttribute("OpensPanel")
		if descendant:IsA("GuiButton") and type(target) == "string" then
			UiVfxController.BindButton(descendant)
			descendant.Activated:Connect(function()
				PanelController.Open(target, descendant:GetAttribute("ShopTab"))
			end)
		end
	end
end

function PanelController.Register(name: string, panel: GuiObject, onOpen: ((argument: any) -> ())?, onClose: (() -> ())?)
	entries[name] = { Panel = panel, OnOpen = onOpen, OnClose = onClose, LobbyOnly = false }
	panel.Visible = false
	bindShortcuts(name, panel)
end

function PanelController.LobbyOnly(name: string)
	local entry = entries[name]
	if entry then
		entry.LobbyOnly = true
	end
end

function PanelController.IsOpen(name: string): boolean
	return openName == name
end

-- true si hay algún panel abierto (con el teclado, las teclas de habilidades y dash no
-- actúan: Q/E cambian de pestaña en la tienda)
function PanelController.AnyOpen(): boolean
	return openName ~= nil
end

function PanelController.Close(name: string)
	local entry = entries[name]
	if not entry or openName ~= name then
		return
	end
	openName = nil
	UiVfxController.ClosePanel(entry.Panel)
	releaseMouse(false)
	bindBack(false)
	local selected = GuiService.SelectedObject
	if selected and selected:IsDescendantOf(entry.Panel) then
		GuiService.SelectedObject = nil
	end
	if entry.OnClose then
		entry.OnClose()
	end
end

function PanelController.CloseAll()
	if openName then
		PanelController.Close(openName)
	end
end

-- En el lobby: también los muertos que esperan el final de la ronda ("spectator"), igual
-- que MenuClient (si no, el botón de la tienda sale pero no abre nada)
local function inLobby(): boolean
	local status = player:GetAttribute("Status")
	return status == nil or status == "lobby" or status == "noplay" or status == "spectator"
end

function PanelController.Open(name: string, argument: any?)
	local entry = entries[name]
	if not entry then
		return
	end
	if openName == name then
		-- Ya abierto: solo se le pasa el argumento (p. ej. cambiar de pestaña)
		if argument ~= nil and entry.OnOpen then
			entry.OnOpen(argument)
		end
		return
	end
	if entry.LobbyOnly and not inLobby() then
		return
	end
	PanelController.CloseAll()
	openName = name
	if entry.OnOpen then
		entry.OnOpen(argument)
	end
	UiVfxController.OpenPanel(entry.Panel)
	releaseMouse(true)
	bindBack(true)
	task.defer(focusPanel, entry.Panel)
end

-- Marca una pestaña como elegida: las de los paneles de menú tienen "Dim" (se oscurecen
-- las demás); las antiguas, con imagen, se aclaran.
function PanelController.SetTabSelected(tab: Instance, isSelected: boolean)
	local dim = tab:FindFirstChild("Dim")
	if dim and dim:IsA("GuiObject") then
		dim.Visible = not isSelected
	elseif tab:IsA("ImageButton") then
		tab.ImageTransparency = if isSelected then 0 else 0.45
	end
end

-- Botón Volver: al panel MENÚ si existe; si no, cierra
function PanelController.Back(name: string)
	if name ~= "Hub" and entries.Hub and hubAvailable then
		PanelController.Open("Hub")
	else
		PanelController.Close(name)
	end
end

function PanelController.SetHubAvailable(available: boolean)
	hubAvailable = available
end

function PanelController.Toggle(name: string)
	if openName == name then
		PanelController.Close(name)
	else
		PanelController.Open(name)
	end
end

-- Si coges el mando con un panel abierto, la selección salta a él
InputController.Changed:Connect(function(mode: string)
	local name = openName
	if mode == "Gamepad" and name and entries[name] then
		focusPanel(entries[name].Panel)
	end
end)

-- Al entrar en partida se cierran los paneles que solo son del lobby
player:GetAttributeChangedSignal("Status"):Connect(function()
	if inLobby() then
		return
	end
	local name = openName
	if name and entries[name] and entries[name].LobbyOnly then
		PanelController.Close(name)
	end
end)

return PanelController
