--!strict
--[[
	MainMenuClient
	Tipo: LocalScript
	Ruta: StarterPlayer > StarterPlayerScripts > Client > MainMenuClient

	Pantalla principal al entrar (después de la pantalla de carga de ReplicatedFirst):
	JUGAR, AJUSTES y CRÉDITOS, con la cámara dando vueltas despacio por el lobby y el resto
	de la interfaz oculta. Mientras estás aquí el servidor no te mete en las rondas
	(atributo "InMenu"); JUGAR avisa al servidor (RoundRemote "Play") cuando termina el
	vuelo de la cámara: mientras miras el menú o la cámara vuela no cuentas como jugador
	disponible para empezar una ronda.

	Cámara: si existe Workspace > MenuCamera (una parte), la cámara se pone en ella mirando
	hacia delante; si no, gira alrededor de RoundSpawns > LobbySpawn. Al pulsar JUGAR el
	menú sale deslizándose y la cámara vuela en arco hasta detrás de tu personaje
	(CameraController.BlendFrom); el HUD entra cuando la cámara llega.

	GUI en StarterGui > MainMenuGui (editable en Studio):
	  Shade · Stripes · Left (Title, Subtitle, Buttons > Play/Settings/Credits, Version,
	  Players) · Blind · Survivor
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Controllers = Shared:WaitForChild("Controllers")
local PanelController = require(Controllers:WaitForChild("PanelController"))
local UiVfxController = require(Controllers:WaitForChild("UiVfxController"))
local SfxController = require(Controllers:WaitForChild("SfxController"))
local GuiVisibilityController = require(Controllers:WaitForChild("GuiVisibilityController"))
local RoundRemote = Shared:WaitForChild("Remotes"):WaitForChild("RoundRemote") :: RemoteEvent

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local gui = playerGui:WaitForChild("MainMenuGui", 30) :: ScreenGui?
if not gui then
	warn("[MainMenuClient] Falta StarterGui > MainMenuGui.")
	return
end

local ORBIT_RADIUS = 85
local ORBIT_HEIGHT = 48
local ORBIT_SPEED = 0.05 -- vueltas por segundo × 2π
local FLY_TIME = 2.3 -- s del vuelo de la cámara hasta el personaje al pulsar JUGAR
local MENU_OUT_TIME = 0.35

local left = gui:FindFirstChild("Left")
local buttons = left and left:FindFirstChild("Buttons")
local open = false
local cameraConnection: RBXScriptConnection? = nil

local cameraController: any = nil
task.spawn(function()
	local playerScripts = player:WaitForChild("PlayerScripts")
	local controller = playerScripts:WaitForChild("CustomMovementController", 30)
	local movementModules = controller and controller:WaitForChild("Modules", 10)
	local module = movementModules and movementModules:WaitForChild("CameraController", 10)
	if module and module:IsA("ModuleScript") then
		cameraController = require(module) :: any
		if open then
			cameraController.Suspend("MainMenu", true)
		end
	end
end)

-- Que no se mueva el personaje mientras miras el menú: atributo "Frozen" solo en este
-- cliente (lo lee el movimiento propio, MovementController)
local function setControls(enabled: boolean)
	local character = player.Character
	if character then
		character:SetAttribute("Frozen", if enabled then nil else true)
	end
end
player.CharacterAdded:Connect(function(character)
	if open then
		character:SetAttribute("Frozen", true)
	end
end)

local function text(parent: Instance?, name: string): TextLabel?
	local found = parent and parent:FindFirstChild(name, true)
	return if found and found:IsA("TextLabel") then found else nil
end

local function startCamera()
	local camera = workspace.CurrentCamera
	if not camera then
		return
	end
	local menuCamera = workspace:FindFirstChild("MenuCamera")
	local spawns = workspace:FindFirstChild("RoundSpawns")
	local lobbySpawn = spawns and spawns:FindFirstChild("LobbySpawn")
	local focus = if lobbySpawn and lobbySpawn:IsA("BasePart") then lobbySpawn.Position else Vector3.new(0, 10, 0)
	local angle = 0
	if cameraConnection then
		cameraConnection:Disconnect()
	end
	cameraConnection = RunService.RenderStepped:Connect(function(dt: number)
		camera.CameraType = Enum.CameraType.Scriptable
		if menuCamera and menuCamera:IsA("BasePart") then
			camera.CFrame = menuCamera.CFrame
			return
		end
		angle += dt * ORBIT_SPEED
		local offset = Vector3.new(math.cos(angle) * ORBIT_RADIUS, ORBIT_HEIGHT, math.sin(angle) * ORBIT_RADIUS)
		camera.CFrame = CFrame.lookAt(focus + offset, focus + Vector3.new(0, 4, 0))
	end)
end

local function stopCamera(fly: boolean?)
	if cameraConnection then
		cameraConnection:Disconnect()
		cameraConnection = nil
	end
	local camera = workspace.CurrentCamera
	if cameraController then
		if fly and camera then
			-- Vuelo desde la vista del menú hasta detrás del personaje
			cameraController.BlendFrom(camera.CFrame, FLY_TIME, camera.FieldOfView)
		end
		cameraController.Suspend("MainMenu", false)
	elseif camera then
		-- Sin el controlador de cámara (aún no cargó): cámara normal de Roblox detrás del
		-- personaje, para no quedarse mirando desde el cielo
		local character = player.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		camera.CameraType = Enum.CameraType.Custom
		if humanoid then
			camera.CameraSubject = humanoid
		end
	end
end

local function updateInfo()
	local playersLabel = text(left, "Players")
	if playersLabel then
		local count = #Players:GetPlayers()
		playersLabel.Text = if count == 1 then "1 player in the server" else ("%d players in the server"):format(count)
	end
end

local function show()
	if open then
		return
	end
	open = true
	PanelController.SetHubAvailable(false)
	GuiVisibilityController.Hide("MainMenu")
	setControls(false)
	if cameraController then
		cameraController.Suspend("MainMenu", true)
	end
	startCamera()
	updateInfo()
	local version = text(left, "Version")
	if version then
		version.Text = ("Version %d"):format(game.PlaceVersion)
	end
	gui.Enabled = true
	if left and left:IsA("GuiObject") then
		left.Position = UDim2.new(left.Position.X.Scale - 0.1, 0, left.Position.Y.Scale, 0)
		TweenService:Create(left, TweenInfo.new(0.5, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
			Position = UDim2.new(left.Position.X.Scale + 0.1, 0, left.Position.Y.Scale, 0),
		}):Play()
	end
end

-- Los elementos del menú salen deslizándose hacia los lados
local function slideOut()
	for _, child in gui:GetChildren() do
		if child:IsA("GuiObject") and child.Visible then
			local toLeft = child.AbsolutePosition.X + child.AbsoluteSize.X / 2 < gui.AbsoluteSize.X / 2
			local shift = if toLeft then -(child.AbsolutePosition.X + child.AbsoluteSize.X + 40) else gui.AbsoluteSize.X - child.AbsolutePosition.X + 40
			-- En Scale del ancho de la pantalla
			shift /= math.max(gui.AbsoluteSize.X, 1)
			if child.Name == "Shade" or child.Name == "Stripes" then
				continue
			end
			local start = child.Position
			child:SetAttribute("MenuOrigin", start)
			TweenService:Create(child, TweenInfo.new(MENU_OUT_TIME, Enum.EasingStyle.Back, Enum.EasingDirection.In), {
				Position = start + UDim2.fromScale(shift, 0),
			}):Play()
		end
	end
end

local function restoreLayout()
	for _, child in gui:GetChildren() do
		local origin = child:GetAttribute("MenuOrigin")
		if child:IsA("GuiObject") and typeof(origin) == "UDim2" then
			child.Position = origin
			child:SetAttribute("MenuOrigin", nil)
		end
	end
end

local function hide(fly: boolean?)
	if not open then
		return
	end
	open = false
	PanelController.CloseAll()
	PanelController.SetHubAvailable(true)
	if not fly then
		gui.Enabled = false
		stopCamera()
		setControls(true)
		GuiVisibilityController.Show("MainMenu")
		return
	end
	slideOut()
	SfxController.Play("TransitionIn", { Group = "Ui", Pitch = 0.9 })
	task.wait(MENU_OUT_TIME)
	gui.Enabled = false
	restoreLayout()
	stopCamera(true)
	-- El HUD entra cuando la cámara está llegando; el personaje se mueve al terminar
	task.delay(FLY_TIME * 0.65, function()
		if not open then
			GuiVisibilityController.Show("MainMenu")
		end
	end)
	task.delay(FLY_TIME * 0.85, function()
		if not open then
			setControls(true)
		end
	end)
end

-- Mantiene la marca también en las plantillas que ya existían en Studio.
local title = text(left, "Title")
if title then
	title.Text = "SEE OR DIE"
end

local function bind(name: string, callback: () -> ())
	local button = buttons and buttons:FindFirstChild(name)
	if button and button:IsA("GuiButton") then
		UiVfxController.BindButton(button)
		button.Activated:Connect(callback)
	end
end

bind("Play", function()
	if not open then
		return
	end
	SfxController.Play("RoundStart", { Group = "Ui" })
	hide(true)
	-- Aún no estás cargado: hasta que la cámara llega a tu personaje no eres elegible
	task.delay(FLY_TIME, function()
		RoundRemote:FireServer("Play")
	end)
end)
bind("Settings", function()
	PanelController.Open("Settings")
end)
bind("Credits", function()
	PanelController.Open("Credits")
end)

Players.PlayerAdded:Connect(updateInfo)
Players.PlayerRemoving:Connect(function()
	task.defer(updateInfo)
end)

-- Se enseña cuando termina la pantalla de carga (y solo si el servidor te tiene en el menú)
gui.Enabled = false
task.spawn(function()
	local deadline = os.clock() + 45
	while playerGui:GetAttribute("AssetsLoaded") ~= true and os.clock() < deadline do
		task.wait(0.1)
	end
	local waitAttribute = os.clock() + 10
	while player:GetAttribute("InMenu") == nil and os.clock() < waitAttribute do
		task.wait(0.1)
	end
	if player:GetAttribute("InMenu") ~= false then
		show()
	end
end)
