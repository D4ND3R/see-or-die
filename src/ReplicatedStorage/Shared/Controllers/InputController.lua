--!strict
--[[
	InputController
	Tipo: ModuleScript (solo cliente)
	Ruta: ReplicatedStorage > Shared > Controllers > InputController

	Con qué estás jugando ahora mismo: "Keyboard" (teclado y ratón), "Touch" (móvil o
	tablet) o "Gamepad" (mando / consola). Cambia en cuanto usas otro dispositivo, para que
	la interfaz enseñe los botones correctos.

	  InputController.GetMode() -> "Keyboard" | "Touch" | "Gamepad"
	  InputController.Changed                   (mode) cuando cambia
	  InputController.KeyLabel(teclado, mando?) -> texto de la tecla para el modo actual
	                                               ("Q", "X", "RB"...; "" en táctil)
	  InputController.KeyImage(mando) -> icono del botón en el mando conectado (Xbox,
	                                     PlayStation...) o ""
	  InputController.ApplyBadge(etiqueta, teclado, mando?) pone en una insignia de tecla
	      lo que toca: la letra con teclado, el icono del botón con mando (en su hijo
	      ImageLabel "PadIcon"; si no tiene, el nombre corto) y nada en táctil
	También pone el atributo "InputMode" en el jugador (lo leen otros scripts).
]]

local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")

local InputController = {}

local changedEvent = Instance.new("BindableEvent")
InputController.Changed = changedEvent.Event

-- Nombres cortos de los botones del mando (estilo Xbox, como el resto de Roblox)
local GAMEPAD_NAMES: { [Enum.KeyCode]: string } = {
	[Enum.KeyCode.ButtonA] = "A",
	[Enum.KeyCode.ButtonB] = "B",
	[Enum.KeyCode.ButtonX] = "X",
	[Enum.KeyCode.ButtonY] = "Y",
	[Enum.KeyCode.ButtonL1] = "LB",
	[Enum.KeyCode.ButtonR1] = "RB",
	[Enum.KeyCode.ButtonL2] = "LT",
	[Enum.KeyCode.ButtonR2] = "RT",
	[Enum.KeyCode.ButtonL3] = "L3",
	[Enum.KeyCode.ButtonR3] = "R3",
	[Enum.KeyCode.DPadUp] = "▲",
	[Enum.KeyCode.DPadDown] = "▼",
	[Enum.KeyCode.DPadLeft] = "◀",
	[Enum.KeyCode.DPadRight] = "▶",
	[Enum.KeyCode.ButtonSelect] = "View",
	[Enum.KeyCode.ButtonStart] = "Menu",
}

local player = Players.LocalPlayer
local mode = "Keyboard"

local function modeFor(inputType: Enum.UserInputType): string?
	if inputType == Enum.UserInputType.Touch then
		return "Touch"
	elseif string.sub(inputType.Name, 1, 7) == "Gamepad" then
		return "Gamepad"
	elseif inputType == Enum.UserInputType.Keyboard
		or inputType == Enum.UserInputType.MouseMovement
		or inputType == Enum.UserInputType.MouseButton1
		or inputType == Enum.UserInputType.MouseButton2
		or inputType == Enum.UserInputType.MouseWheel then
		return "Keyboard"
	end
	return nil
end

local function setMode(value: string)
	if value == mode then
		return
	end
	mode = value
	player:SetAttribute("InputMode", value)
	changedEvent:Fire(value)
end

function InputController.GetMode(): string
	return mode
end

-- Icono del botón en el mando que se está usando (Roblox lo da según la consola)
function InputController.KeyImage(gamepadKey: Enum.KeyCode?): string
	if not gamepadKey then
		return ""
	end
	local ok, image = pcall(function()
		return UserInputService:GetImageForKeyCode(gamepadKey)
	end)
	return if ok and type(image) == "string" then image else ""
end

-- Insignia de tecla de la interfaz: letra (teclado), icono del mando (mando) o nada (táctil)
function InputController.ApplyBadge(label: TextLabel, key: Enum.KeyCode?, gamepadKey: Enum.KeyCode?)
	local padIcon = label:FindFirstChild("PadIcon")
	local image = if mode == "Gamepad" then InputController.KeyImage(gamepadKey) else ""
	if image ~= "" and padIcon and padIcon:IsA("ImageLabel") then
		padIcon.Image = image
		padIcon.Visible = true
		label.Text = ""
		label.Visible = true
		return
	end
	if padIcon and padIcon:IsA("GuiObject") then
		padIcon.Visible = false
	end
	local text = InputController.KeyLabel(key, gamepadKey)
	label.Text = text
	label.Visible = text ~= ""
end

function InputController.KeyLabel(key: Enum.KeyCode?, gamepadKey: Enum.KeyCode?): string
	if mode == "Touch" then
		return ""
	elseif mode == "Gamepad" then
		return if gamepadKey then GAMEPAD_NAMES[gamepadKey] or gamepadKey.Name else ""
	end
	if not key then
		return ""
	end
	return UserInputService:GetStringForKeyCode(key) or key.Name
end

-- Modo inicial: lo que tiene el dispositivo (un móvil no tiene teclado; una consola, mando)
if UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled then
	mode = "Touch"
elseif UserInputService.GamepadEnabled and not UserInputService.KeyboardEnabled then
	mode = "Gamepad"
else
	mode = modeFor(UserInputService:GetLastInputType()) or "Keyboard"
end
player:SetAttribute("InputMode", mode)

UserInputService.LastInputTypeChanged:Connect(function(inputType)
	local value = modeFor(inputType)
	if value then
		setMode(value)
	end
end)

return InputController
