--!strict
--[[
	SpectateClient
	Tipo: LocalScript
	Ruta: StarterPlayer > StarterPlayerScripts > Client > SpectateClient

	Espectear desde el lobby: el botón "Espectear" (MenuGui > Menu > SpectateButton) sale
	mientras se juega una ronda y tú no estás en ella. La cámara sigue a un jugador vivo
	de la partida; con las flechas (o ← → en el teclado) cambias de jugador. Si el que
	miras cae, pasa al siguiente; al acabar la ronda (o si entras a jugar) se sale solo.

	GUI en StarterGui > SpectateGui (editable en Studio):
	  Banner · Bar (Prev, Next, Name, Role, Exit)
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local SettingsFolder = game:GetService("ReplicatedStorage"):WaitForChild("Settings")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Controllers = Shared:WaitForChild("Controllers")
local ModesConfig = require(SettingsFolder:WaitForChild("ModesConfig"))
local PanelController = require(Controllers:WaitForChild("PanelController"))
local SfxController = require(Controllers:WaitForChild("SfxController"))
local UiVfxController = require(Controllers:WaitForChild("UiVfxController"))
local GuiVisibilityController = require(Controllers:WaitForChild("GuiVisibilityController"))

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local gui = playerGui:WaitForChild("SpectateGui", 30) :: ScreenGui?
local menuGui = playerGui:WaitForChild("MenuGui", 30)
if not gui or not menuGui then
	warn("[SpectateClient] Faltan StarterGui > SpectateGui o MenuGui.")
	return
end

local HIDE_WHILE_WATCHING = { "HudGui", "MenuGui", "InventoryGui", "ArmoryGui", "EmotesGui", "ShopGui", "CustomMovementCrosshair" }

local bar = gui:WaitForChild("Bar")
local spectateButton = menuGui:FindFirstChild("SpectateButton", true)
local watching = false
local target: Player? = nil

local cameraController: any = nil
task.spawn(function()
	local playerScripts = player:WaitForChild("PlayerScripts")
	local controller = playerScripts:WaitForChild("CustomMovementController", 30)
	local movementModules = controller and controller:WaitForChild("Modules", 10)
	local module = movementModules and movementModules:WaitForChild("CameraController", 10)
	if module and module:IsA("ModuleScript") then
		cameraController = require(module) :: any
	end
end)

local function text(parent: Instance?, name: string): TextLabel?
	local found = parent and parent:FindFirstChild(name, true)
	return if found and found:IsA("TextLabel") then found else nil
end

local function roundRunning(): boolean
	return workspace:GetAttribute("RoundStatus") == "ingame"
end

local function canSpectate(): boolean
	local status = player:GetAttribute("Status")
	return roundRunning() and status ~= "game" and player:GetAttribute("InMenu") ~= true
end

local function humanoidOf(other: Player): Humanoid?
	local character = other.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	return if humanoid and humanoid.Health > 0 then humanoid else nil
end

-- Jugadores vivos en la partida, por orden alfabético
local function candidates(): { Player }
	local list: { Player } = {}
	for _, other in Players:GetPlayers() do
		-- Quien hace el tutorial también va con estado "game", pero no está en la ronda
		if other ~= player and other:GetAttribute("Status") == "game" and other:GetAttribute("Alive") == true and other:GetAttribute("InTutorial") ~= true and humanoidOf(other) then
			table.insert(list, other)
		end
	end
	table.sort(list, function(a, b)
		return a.DisplayName:lower() < b.DisplayName:lower()
	end)
	return list
end

local function describe(other: Player): (string, Color3)
	local team = ModesConfig.GetTeam(other:GetAttribute("Team") :: string?)
	local role = other:GetAttribute("Role")
	local name = if team then team.Name elseif role == "blind" then "Blind" else "Survivor"
	return name, if team then team.Color else Color3.fromRGB(150, 255, 160)
end

local function render()
	local current = target
	local nameLabel = text(bar, "Name")
	local roleLabel = text(bar, "Role")
	if nameLabel then
		nameLabel.Text = if current then current.DisplayName else "No one to watch"
	end
	if roleLabel then
		if current then
			local roleName, color = describe(current)
			roleLabel.Text = roleName
			roleLabel.TextColor3 = color
		else
			roleLabel.Text = ""
		end
	end
end

local function focus(other: Player?)
	target = other
	local camera = workspace.CurrentCamera
	local humanoid = other and humanoidOf(other)
	if camera and humanoid then
		camera.CameraType = Enum.CameraType.Custom
		camera.CameraSubject = humanoid
	end
	render()
end

local function step(direction: number)
	local list = candidates()
	if #list == 0 then
		focus(nil)
		return
	end
	local index = if target then table.find(list, target) else nil
	local nextIndex = if index then (index - 1 + direction) % #list + 1 else 1
	focus(list[nextIndex])
end

local function stop()
	if not watching then
		return
	end
	watching = false
	target = nil
	gui.Enabled = false
	GuiVisibilityController.Show("Spectate")
	local camera = workspace.CurrentCamera
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if camera and humanoid then
		camera.CameraSubject = humanoid
	end
	if cameraController then
		cameraController.Suspend("Spectate", false)
	end
end

local function start()
	if watching or not canSpectate() then
		return
	end
	local list = candidates()
	if #list == 0 then
		SfxController.Play("UIDenied", { Group = "Ui" })
		return
	end
	watching = true
	PanelController.CloseAll()
	GuiVisibilityController.Hide("Spectate", HIDE_WHILE_WATCHING)
	if cameraController then
		cameraController.Suspend("Spectate", true)
	end
	gui.Enabled = true
	focus(list[1])
end

local function updateButton()
	if spectateButton and spectateButton:IsA("GuiObject") then
		spectateButton.Visible = canSpectate() and not watching
	end
	if watching and not canSpectate() then
		stop()
	end
end

--------------------------------------------------------------------------------
-- Conexiones
--------------------------------------------------------------------------------
if spectateButton and spectateButton:IsA("GuiButton") then
	UiVfxController.BindButton(spectateButton)
	spectateButton.Activated:Connect(start)
end
local arrows: { [string]: number } = { Prev = -1, Next = 1 }
for name, direction in arrows do
	local button = bar:FindFirstChild(name)
	if button and button:IsA("GuiButton") then
		UiVfxController.BindButton(button, { Sound = false })
		button.Activated:Connect(function()
			SfxController.Play("UITab", { Group = "Ui" })
			step(direction)
		end)
	end
end
local exitButton = bar:FindFirstChild("Exit")
if exitButton and exitButton:IsA("GuiButton") then
	UiVfxController.BindButton(exitButton)
	exitButton.Activated:Connect(stop)
end

UserInputService.InputBegan:Connect(function(input, processed)
	if processed or not watching then
		return
	end
	if input.KeyCode == Enum.KeyCode.Left or input.KeyCode == Enum.KeyCode.DPadLeft then
		step(-1)
	elseif input.KeyCode == Enum.KeyCode.Right or input.KeyCode == Enum.KeyCode.DPadRight then
		step(1)
	end
end)

-- Si el que miras cae o se va, al siguiente
local elapsed = 0
RunService.Heartbeat:Connect(function(dt)
	if not watching then
		return
	end
	elapsed += dt
	if elapsed < 0.5 then
		return
	end
	elapsed = 0
	local current = target
	local alive = current ~= nil
		and current.Parent == Players
		and current:GetAttribute("Status") == "game"
		and humanoidOf(current) ~= nil
	if not alive then
		step(1)
	elseif current then
		-- Tras reaparecer (modos que devuelven al mapa) la cámara sigue al personaje nuevo
		local camera = workspace.CurrentCamera
		local humanoid = humanoidOf(current)
		if camera and humanoid and camera.CameraSubject ~= humanoid then
			camera.CameraSubject = humanoid
		end
	end
end)

player:GetAttributeChangedSignal("Status"):Connect(updateButton)
player:GetAttributeChangedSignal("InMenu"):Connect(updateButton)
workspace:GetAttributeChangedSignal("RoundStatus"):Connect(updateButton)
gui.Enabled = false
updateButton()
