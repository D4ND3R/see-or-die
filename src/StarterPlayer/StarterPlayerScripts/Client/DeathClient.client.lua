--!strict
--[[
	DeathClient
	Tipo: LocalScript
	Ruta: StarterPlayer > StarterPlayerScripts > Client > DeathClient

	Pantalla de muerte (StarterGui > DeathGui):
	  · Al morir, la cámara sube y se queda encima del mapa, girando despacio, mientras
	    esperas (DEATH_SCREEN_TIME del servidor, 10 s) a volver al lobby.
	  · Por qué moriste (RoundRemote "Death" del servidor: quién, con qué arma o
	    habilidad, si te caíste).
	  · Quita el resto de la interfaz (GuiVisibilityController).
	  · REVIVE abajo: revivir con Robux (producto "Revive"), una vez por ronda.
	  · Solo sale si el servidor la manda: no a los últimos en morir (RoundConfig >
	    DEATH_CAM_SKIP_LAST_DEATHS) y se cierra si la ronda termina.

	GUI: Background (oscuro arriba y abajo, transparente en el centro) · Title · Reason
	     · Bar (Fill, Percent) · Status · Revive (Label, Icon)
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local MarketplaceService = game:GetService("MarketplaceService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Controllers = Shared:WaitForChild("Controllers")
local DataController = require(Controllers:WaitForChild("DataController"))
local PanelController = require(Controllers:WaitForChild("PanelController"))
local GuiVisibilityController = require(Controllers:WaitForChild("GuiVisibilityController"))
local SfxController = require(Controllers:WaitForChild("SfxController"))
local UiVfxController = require(Controllers:WaitForChild("UiVfxController"))
local RoundRemote = Shared:WaitForChild("Remotes"):WaitForChild("RoundRemote") :: RemoteEvent

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local gui = playerGui:WaitForChild("DeathGui", 30) :: ScreenGui?
if not gui then
	warn("[DeathClient] Falta StarterGui > DeathGui: no habrá pantalla de muerte.")
	return
end

local WIPE_COVER_TIME = 0.45 -- lo que tarda la cortina de la cinemática en tapar la pantalla
local PURCHASE_WAIT = 30 -- s como mucho esperando a que termine la compra de revivir
local RISE_TIME = 1.4 -- s que tarda la cámara en subir encima del mapa
local ORBIT_SPEED = 0.06 -- radianes por segundo (giro lento alrededor del mapa)
local VIEW_PITCH = math.rad(52) -- inclinación de la cámara (90 = mirando recto abajo)
local VIEW_FOV = 55

local title = gui:WaitForChild("Title") :: TextLabel
local reason = gui:WaitForChild("Reason") :: TextLabel
local bar = gui:WaitForChild("Bar") :: Frame
local barFill = bar:WaitForChild("Fill") :: Frame
local barText = bar:WaitForChild("Percent") :: TextLabel
local status = gui:WaitForChild("Status") :: TextLabel
local reviveButton = gui:WaitForChild("Revive") :: GuiButton

local showing = false
local showToken = 0
local reviveBusy = false
local cameraConnection: RBXScriptConnection? = nil
local savedFov: number? = nil

gui.Enabled = false

-- Controlador de cámara del juego (se suspende mientras la cámara está sobre el mapa)
local cameraController: any = nil
task.spawn(function()
	local playerScripts = player:WaitForChild("PlayerScripts")
	local controller = playerScripts:WaitForChild("CustomMovementController", 30)
	local modules = controller and controller:WaitForChild("Modules", 10)
	local module = modules and modules:WaitForChild("CameraController", 10)
	if module and module:IsA("ModuleScript") then
		cameraController = require(module) :: any
	end
end)

--------------------------------------------------------------------------------
-- Cámara encima del mapa
--------------------------------------------------------------------------------
local function stopCamera()
	if cameraConnection then
		cameraConnection:Disconnect()
		cameraConnection = nil
	end
	local camera = workspace.CurrentCamera
	if camera and savedFov then
		camera.FieldOfView = savedFov
	end
	savedFov = nil
	if cameraController then
		cameraController.Suspend("Death", false)
	elseif camera then
		camera.CameraType = Enum.CameraType.Custom
		local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
		if humanoid then
			camera.CameraSubject = humanoid
		end
	end
end

-- center/size: caja del mapa (la manda el servidor). Sin caja, se mira donde moriste.
local function startCamera(center: Vector3, size: Vector3)
	local camera = workspace.CurrentCamera
	if not camera then
		return
	end
	stopCamera()
	if cameraController then
		cameraController.Suspend("Death", true)
	end
	savedFov = camera.FieldOfView
	local from = camera.CFrame
	local fromFov = camera.FieldOfView
	-- Distancia para que el mapa entero quepa en pantalla
	local span = math.max(size.X, size.Z, 40)
	local distance = span * 0.75 + size.Y * 0.5
	local look = (camera.CFrame.Position - center) * Vector3.new(1, 0, 1)
	local angle = if look.Magnitude > 1 then math.atan2(look.Z, look.X) else 0
	local started = os.clock()
	cameraConnection = RunService.RenderStepped:Connect(function(dt)
		camera.CameraType = Enum.CameraType.Scriptable
		angle += dt * ORBIT_SPEED
		local horizontal = math.cos(VIEW_PITCH) * distance
		local offset = Vector3.new(math.cos(angle) * horizontal, math.sin(VIEW_PITCH) * distance, math.sin(angle) * horizontal)
		local goal = CFrame.lookAt(center + offset, center)
		-- Sube desde donde estabas hasta encima del mapa (suave al empezar y al llegar)
		local t = math.clamp((os.clock() - started) / RISE_TIME, 0, 1)
		local eased = t * t * (3 - 2 * t)
		camera.CFrame = from:Lerp(goal, eased)
		camera.FieldOfView = fromFov + (VIEW_FOV - fromFov) * eased
	end)
end

--------------------------------------------------------------------------------
-- Pantalla
--------------------------------------------------------------------------------
local function hideScreen()
	if not showing then
		return
	end
	showing = false
	reviveBusy = false
	showToken += 1
	stopCamera()
	gui.Enabled = false
	GuiVisibilityController.Show("Death")
end

local function describe(info: { [string]: any }): (string, string)
	local source = if type(info.Source) == "string" then info.Source else nil
	if info.Cause == "killed" and type(info.KillerName) == "string" then
		local text = ("Eliminated by <b>%s</b>"):format(info.KillerName)
		if source then
			text ..= (" with the <b>%s</b>"):format(source)
		end
		return "ELIMINATED!", text
	elseif info.Cause == "hit" and source then
		return "ELIMINATED!", ("You were hit by <b>%s</b>"):format(source)
	elseif info.Cause == "fell" then
		return "YOU FELL!", "You fell off the map"
	end
	return "ELIMINATED!", "You were eliminated"
end

local function showScreen(info: { [string]: any })
	showToken += 1
	local token = showToken
	showing = true
	local headline, detail = describe(info)
	title.Text = headline
	reason.Text = detail
	local duration = if type(info.Duration) == "number" then info.Duration else 10
	reviveButton.Visible = info.CanRevive == true
	local label = reviveButton:FindFirstChild("Label")
	if label and label:IsA("TextLabel") then
		label.Text = ("REVIVE · R$%d"):format(if type(info.ReviveRobux) == "number" then info.ReviveRobux else 25)
	end
	PanelController.CloseAll()
	GuiVisibilityController.Hide("Death")
	gui.Enabled = true
	SfxController.Play("UIDenied", { Group = "Ui", Pitch = 0.6 })
	UiVfxController.Pop(title, 0.2)

	-- La caja del mapa la manda el servidor; si no llega, se mira donde moriste
	local center: Vector3? = if typeof(info.MapCenter) == "Vector3" then info.MapCenter else nil
	local size: Vector3 = if typeof(info.MapSize) == "Vector3" then info.MapSize else Vector3.new(120, 20, 120)
	if not center then
		local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
		center = if root and root:IsA("BasePart") then root.Position else workspace.CurrentCamera.CFrame.Position
	end
	startCamera(center :: Vector3, size)

	local started = os.clock()
	task.spawn(function()
		local last = os.clock()
		local elapsed = 0
		while showing and token == showToken do
			local now = os.clock()
			-- Con la ventana de compra abierta la cuenta atrás se para (no vuelves al lobby)
			if reviveBusy then
				status.Text = "Completing purchase…"
				if now - started > duration + PURCHASE_WAIT then
					break
				end
			else
				elapsed += now - last
				local left = math.max(0, duration - elapsed)
				barFill.Size = UDim2.fromScale(left / duration, 1)
				barText.Text = tostring(math.ceil(left))
				status.Text = ("Back to the lobby in %d s"):format(math.ceil(left))
				if left <= 0 then
					break
				end
			end
			last = now
			task.wait(0.1)
		end
		-- Por si el personaje nuevo tarda: se cierra un poco después igualmente
		task.wait(1.5)
		if token == showToken then
			hideScreen()
		end
	end)
end

--------------------------------------------------------------------------------
-- Conexiones
--------------------------------------------------------------------------------
RoundRemote.OnClientEvent:Connect(function(kind: string, payload: any)
	if kind == "Death" and type(payload) == "table" then
		-- Si la ronda ya terminó (tu muerte fue la que la cerró), sale la escena de los
		-- ganadores en vez de esta pantalla
		if workspace:GetAttribute("RoundStatus") == "ingame" then
			showScreen(payload)
		end
	elseif kind == "Cutscene" then
		-- Alguien ganó: la pantalla se quita justo cuando la cortina de la cinemática
		-- tapa la pantalla (CutsceneClient), sin parpadeos
		if showing then
			local token = showToken
			task.delay(WIPE_COVER_TIME, function()
				if token == showToken then
					hideScreen()
				end
			end)
		end
	elseif kind == "Revived" then
		SfxController.Play("Purchase", { Group = "Ui" })
		hideScreen()
	elseif kind == "ReviveFailed" then
		reviveBusy = false
		local reasonText = type(payload) == "table" and payload.Reason
		DataController.Notify("Toast", { Text = if type(reasonText) == "string" then reasonText else "Couldn't revive", Icon = "IconWarning" })
	end
end)

UiVfxController.BindButton(reviveButton)
reviveButton.Activated:Connect(function()
	if reviveBusy or not showing then
		return
	end
	reviveBusy = true
	RoundRemote:FireServer("Revive")
	-- Por si nunca llega respuesta: se suelta solo
	local token = showToken
	task.delay(PURCHASE_WAIT, function()
		if token == showToken then
			reviveBusy = false
		end
	end)
end)

-- Cerró la ventana de compra sin comprar: sigue la cuenta atrás
MarketplaceService.PromptProductPurchaseFinished:Connect(function(userId: number, _productId: number, purchased: boolean)
	if userId == player.UserId and not purchased then
		reviveBusy = false
	end
end)

-- Si la ronda termina mientras esperas y no te llega la cinemática (p. ej. abandonaste
-- la partida), se cierra igualmente un poco después
workspace:GetAttributeChangedSignal("RoundStatus"):Connect(function()
	local round = workspace:GetAttribute("RoundStatus")
	if round ~= "ingame" then
		reviveButton.Visible = false
		if showing and round == "gameover" then
			local token = showToken
			task.delay(1.5, function()
				if token == showToken then
					hideScreen()
				end
			end)
		end
	end
end)

-- Con el personaje nuevo (lobby o revivir) ya no hace falta la pantalla
player.CharacterAdded:Connect(function()
	if showing then
		task.delay(0.3, hideScreen)
	end
end)
