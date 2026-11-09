--!strict
--[[
	PanelController
	Tipo: ModuleScript (solo cliente)
	Ruta: ReplicatedStorage > Shared > Controllers > PanelController

	Paneles del menú (habilidades, armas, emotes, tienda): solo uno abierto a la vez, con
	la animación de UiVfxController. Mientras hay uno abierto el Shift Lock suelta el ratón.

	  PanelController.Register(name, panel, onOpen?, onClose?)
	  PanelController.Open(name) / Close(name) / Toggle(name) / CloseAll()
	  PanelController.IsOpen(name)
	  PanelController.LobbyOnly(name)   se cierra solo al salir del lobby
]]

local Players = game:GetService("Players")

local UiVfxController = require(script.Parent:WaitForChild("UiVfxController"))

type Entry = {
	Panel: GuiObject,
	OnOpen: (() -> ())?,
	OnClose: (() -> ())?,
	LobbyOnly: boolean,
}

local PanelController = {}

local player = Players.LocalPlayer
local entries: { [string]: Entry } = {}
local openName: string? = nil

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

function PanelController.Register(name: string, panel: GuiObject, onOpen: (() -> ())?, onClose: (() -> ())?)
	entries[name] = { Panel = panel, OnOpen = onOpen, OnClose = onClose, LobbyOnly = false }
	panel.Visible = false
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

function PanelController.Close(name: string)
	local entry = entries[name]
	if not entry or openName ~= name then
		return
	end
	openName = nil
	UiVfxController.ClosePanel(entry.Panel)
	releaseMouse(false)
	if entry.OnClose then
		entry.OnClose()
	end
end

function PanelController.CloseAll()
	if openName then
		PanelController.Close(openName)
	end
end

function PanelController.Open(name: string)
	local entry = entries[name]
	if not entry or openName == name then
		return
	end
	if entry.LobbyOnly then
		local status = player:GetAttribute("Status")
		if status ~= nil and status ~= "lobby" and status ~= "noplay" then
			return
		end
	end
	PanelController.CloseAll()
	openName = name
	if entry.OnOpen then
		entry.OnOpen()
	end
	UiVfxController.OpenPanel(entry.Panel)
	releaseMouse(true)
end

function PanelController.Toggle(name: string)
	if openName == name then
		PanelController.Close(name)
	else
		PanelController.Open(name)
	end
end

-- Al entrar en partida se cierran los paneles que solo son del lobby
player:GetAttributeChangedSignal("Status"):Connect(function()
	local status = player:GetAttribute("Status")
	if status == "lobby" or status == "noplay" then
		return
	end
	local name = openName
	if name and entries[name] and entries[name].LobbyOnly then
		PanelController.Close(name)
	end
end)

return PanelController
