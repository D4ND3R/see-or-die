--!strict
--[[
	SettingsClient
	Tipo: LocalScript
	Ruta: StarterPlayer > StarterPlayerScripts > Client > SettingsClient

	Panel AJUSTES (desde el MENÚ o el menú principal) y lo que hace cada ajuste
	(SettingsConfig). Los valores llegan del servidor como atributos "Setting_<Key>" del
	jugador; al cambiarlos se aplican al momento y se guardan un poco después
	(LoadoutRemote "Setting").

	GUI en StarterGui > SettingsGui (editable en Studio):
	  Panel
	    Title · Back · Close · List (filas) · Reset · Done · Tutorial (lo conecta TutorialClient)
	  Templates > Section · SliderRow (Icon, Name, Description, Slider > Minus, Track >
	    Fill/Knob, Plus, Value) · ToggleRow (Icon, Name, Description, Switch > Knob, Label)
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local TweenService = game:GetService("TweenService")
local SettingsFolder = game:GetService("ReplicatedStorage"):WaitForChild("Settings")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Modules = Shared:WaitForChild("Modules")
local Controllers = Shared:WaitForChild("Controllers")
local SettingsConfig = require(SettingsFolder:WaitForChild("PlayerSettingsConfig"))
local AssetIds = require(Modules:WaitForChild("AssetIds"))
local MovementConfig = require(SettingsFolder:WaitForChild("MovementConfig"))
local PanelController = require(Controllers:WaitForChild("PanelController"))
local SfxController = require(Controllers:WaitForChild("SfxController"))
local VfxController = require(Controllers:WaitForChild("VfxController"))
local UiVfxController = require(Controllers:WaitForChild("UiVfxController"))
local LoadoutRemote = Shared:WaitForChild("Remotes"):WaitForChild("LoadoutRemote") :: RemoteFunction

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

local SAVE_DELAY = 0.7

-- Valores de serie de la cámara (los ajustes los escalan)
local camera = MovementConfig.Camera
local BASE = {
	Mouse = camera.MouseSensitivity,
	Gamepad = camera.GamepadSensitivity,
	Touch = camera.TouchSensitivity,
	SprintBoost = camera.SprintFieldOfViewBoost,
	LandingDip = camera.LandingDip.Enabled,
}

local function value(key: string): any
	local current = player:GetAttribute("Setting_" .. key)
	if current == nil then
		local setting = SettingsConfig.Get(key)
		return setting and setting.Default
	end
	return current
end

-- Lo que hace cada ajuste en este cliente
local APPLY: { [string]: (any) -> () } = {
	MusicVolume = function(v)
		SfxController.SetGroupVolume("Music", v / 100)
	end,
	SfxVolume = function(v)
		for _, group in { "Sfx", "Ui", "Ambience" } do
			SfxController.SetGroupVolume(group, v / 100)
		end
	end,
	CameraSensitivity = function(v)
		local factor = v / 100
		camera.MouseSensitivity = BASE.Mouse * factor
		camera.GamepadSensitivity = BASE.Gamepad * factor
		camera.TouchSensitivity = BASE.Touch * factor
	end,
	FieldOfView = function(v)
		camera.FieldOfView = v
	end,
	SprintToggle = function(v)
		MovementConfig.Movement.SprintMode = if v then "Toggle" else "Hold"
	end,
	CameraEffects = function(v)
		camera.Effects = v
		camera.SprintFieldOfViewBoost = if v then BASE.SprintBoost else 0
		camera.LandingDip.Enabled = v and BASE.LandingDip
	end,
	Vfx = function(v)
		VfxController.SetEnabled(v)
	end,
	UiEffects = function(v)
		UiVfxController.SetEnabled(v)
	end,
}

local function apply(key: string)
	local handler = APPLY[key]
	if handler then
		local ok, err = pcall(function()
			handler(value(key))
		end)
		if not ok then
			warn(("[SettingsClient] No se pudo aplicar %s: %s"):format(key, tostring(err)))
		end
	end
end

for _, setting in SettingsConfig.List do
	apply(setting.Key)
	player:GetAttributeChangedSignal("Setting_" .. setting.Key):Connect(function()
		apply(setting.Key)
	end)
end

--------------------------------------------------------------------------------
-- Guardado (con un pequeño retraso para no mandar cada paso del deslizador)
--------------------------------------------------------------------------------
local pendingSave: { [string]: number } = {}

local function change(key: string, newValue: any)
	local clean = SettingsConfig.Sanitize(key, newValue)
	if clean == nil or clean == value(key) then
		return
	end
	player:SetAttribute("Setting_" .. key, clean)
	local token = (pendingSave[key] or 0) + 1
	pendingSave[key] = token
	task.delay(SAVE_DELAY, function()
		if pendingSave[key] ~= token then
			return
		end
		pendingSave[key] = nil
		pcall(function()
			LoadoutRemote:InvokeServer("Setting", key, value(key))
		end)
	end)
end

--------------------------------------------------------------------------------
-- Panel
--------------------------------------------------------------------------------
local gui = playerGui:WaitForChild("SettingsGui", 30)
if not gui then
	warn("[SettingsClient] Falta StarterGui > SettingsGui.")
	return
end
local panel = gui:WaitForChild("Panel") :: GuiObject
local list = panel:WaitForChild("List")
local templates = gui:WaitForChild("Templates")
local rows: { [string]: () -> () } = {} -- refresco de cada fila

for _, template in templates:GetChildren() do
	if template:IsA("GuiObject") then
		template.Visible = false
	end
end

local function text(parent: Instance?, name: string): TextLabel?
	local found = parent and parent:FindFirstChild(name, true)
	return if found and found:IsA("TextLabel") then found else nil
end

local function format(setting: SettingsConfig.Setting, v: number): string
	return ("%d%s"):format(v, setting.Suffix or "")
end

local function buildSlider(setting: SettingsConfig.Setting, row: Instance)
	local slider = row:FindFirstChild("Slider")
	local track = slider and slider:FindFirstChild("Track")
	local fill = track and track:FindFirstChild("Fill")
	local knob = track and track:FindFirstChild("Knob")
	local valueLabel = text(slider, "Value")
	local minimum, maximum, step = setting.Min or 0, setting.Max or 100, setting.Step or 1

	local function refresh()
		local current = value(setting.Key) :: number
		local ratio = (current - minimum) / math.max(maximum - minimum, 1)
		if fill and fill:IsA("GuiObject") then
			fill.Size = UDim2.fromScale(ratio, 1)
		end
		if knob and knob:IsA("GuiObject") then
			knob.Position = UDim2.fromScale(ratio, 0.5)
		end
		if valueLabel then
			valueLabel.Text = format(setting, current)
		end
	end
	rows[setting.Key] = refresh

	local function fromScreen(x: number)
		if not track or not track:IsA("GuiObject") then
			return
		end
		local ratio = math.clamp((x - track.AbsolutePosition.X) / math.max(track.AbsoluteSize.X, 1), 0, 1)
		change(setting.Key, minimum + ratio * (maximum - minimum))
	end

	local dragging = false
	if track and track:IsA("GuiButton") then
		track.InputBegan:Connect(function(input)
			if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
				dragging = true
				fromScreen(input.Position.X)
			end
		end)
	end
	UserInputService.InputChanged:Connect(function(input)
		if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
			fromScreen(input.Position.X)
		end
	end)
	UserInputService.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			dragging = false
		end
	end)
	local steps: { [string]: number } = { Minus = -1, Plus = 1 }
	for name, direction in steps do
		local button = slider and slider:FindFirstChild(name)
		if button and button:IsA("GuiButton") then
			UiVfxController.BindButton(button, { Sound = false })
			button.Activated:Connect(function()
				change(setting.Key, (value(setting.Key) :: number) + direction * step)
				SfxController.Play("UITab", { Group = "Ui" })
			end)
		end
	end
end

local function buildToggle(setting: SettingsConfig.Setting, row: Instance)
	local switch = row:FindFirstChild("Switch")
	local knob = switch and switch:FindFirstChild("Knob")
	local label = text(switch, "Label")
	local function refresh()
		local on = value(setting.Key) == true
		if switch and switch:IsA("GuiObject") then
			switch.BackgroundColor3 = if on then Color3.fromRGB(30, 176, 74) else Color3.fromRGB(120, 128, 160)
		end
		if knob and knob:IsA("GuiObject") then
			TweenService:Create(knob, TweenInfo.new(0.15, Enum.EasingStyle.Quad), {
				Position = UDim2.fromScale(if on then 0.78 else 0.22, 0.5),
			}):Play()
		end
		if label then
			label.Text = if on then "YES" else "NO"
			label.Position = UDim2.fromScale(if on then 0.36 else 0.64, 0.5)
		end
	end
	rows[setting.Key] = refresh
	if switch and switch:IsA("GuiButton") then
		UiVfxController.BindButton(switch)
		switch.Activated:Connect(function()
			change(setting.Key, not (value(setting.Key) == true))
		end)
	end
end

local function build()
	for _, child in list:GetChildren() do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end
	table.clear(rows)
	local order = 0
	for _, section in SettingsConfig.Sections do
		local header = templates:FindFirstChild("Section")
		if header and header:IsA("GuiObject") then
			order += 1
			local clone = header:Clone()
			clone.LayoutOrder = order
			clone.Visible = true
			if clone:IsA("TextLabel") then
				clone.Text = string.upper(section)
			end
			clone.Parent = list
		end
		local settings = {}
		for _, setting in SettingsConfig.List do
			if setting.Section == section then
				table.insert(settings, setting)
			end
		end
		table.sort(settings, function(a, b)
			return a.Order < b.Order
		end)
		for _, setting in settings do
			local template = templates:FindFirstChild(if setting.Kind == "Slider" then "SliderRow" else "ToggleRow")
			if not template or not template:IsA("GuiObject") then
				continue
			end
			order += 1
			local row = template:Clone()
			row.Name = setting.Key
			row.LayoutOrder = order
			row.Visible = true
			local name = text(row, "Name")
			if name then
				name.Text = setting.Name
			end
			local description = text(row, "Description")
			if description then
				description.Text = setting.Description
			end
			local icon = row:FindFirstChild("Icon")
			if icon and icon:IsA("ImageLabel") then
				icon.Image = AssetIds.Images[setting.Icon] or icon.Image
			end
			if setting.Kind == "Slider" then
				buildSlider(setting, row)
			else
				buildToggle(setting, row)
			end
			row.Parent = list
		end
	end
	for _, refresh in rows do
		refresh()
	end
end

build()
for _, setting in SettingsConfig.List do
	player:GetAttributeChangedSignal("Setting_" .. setting.Key):Connect(function()
		local refresh = rows[setting.Key]
		if refresh then
			refresh()
		end
	end)
end

PanelController.Register("Settings", panel)
local closeButton = panel:FindFirstChild("Close")
local doneButton = panel:FindFirstChild("Done")
for _, button in { closeButton, doneButton } do
	if button and button:IsA("GuiButton") then
		UiVfxController.BindButton(button, { Sound = false })
		button.Activated:Connect(function()
			PanelController.Close("Settings")
		end)
	end
end
local resetButton = panel:FindFirstChild("Reset")
if resetButton and resetButton:IsA("GuiButton") then
	UiVfxController.BindButton(resetButton)
	resetButton.Activated:Connect(function()
		for key, default in SettingsConfig.Defaults() do
			change(key, default)
		end
	end)
end
