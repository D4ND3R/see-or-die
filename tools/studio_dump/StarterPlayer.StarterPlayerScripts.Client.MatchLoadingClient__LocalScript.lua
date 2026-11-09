--!strict
--[[
	MatchLoadingClient
	Tipo: LocalScript
	Ruta: StarterPlayer > StarterPlayerScripts > Client > MatchLoadingClient

	Pantalla de carga al empezar la partida (RoundRemote "MatchLoading"). Los jugadores ya
	están en el mapa y congelados (el servidor les ancla el personaje). Este cliente espera
	a tener todas las piezas del mapa (atributo PartCount) y precarga sus texturas; luego
	avisa al servidor ("MatchReady"). La pantalla se quita cuando empieza la ronda
	(RoundStatus = "ingame"), es decir, cuando todos están listos o se acaba la espera.
	Entra destapándose tras la cortina de transición (TransitionController) y sale con
	otra cortina: mientras la pantalla está tapada vuelve el HUD.

	GUI en StarterGui > MatchLoadingGui (editable en Studio):
	  Background · ModeIcon · Mode · Map · Role · Bar (Fill, Percent) · Status · Tip
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ContentProvider = game:GetService("ContentProvider")
local TweenService = game:GetService("TweenService")
local SettingsFolder = game:GetService("ReplicatedStorage"):WaitForChild("Settings")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Modules = Shared:WaitForChild("Modules")
local Controllers = Shared:WaitForChild("Controllers")
local ModesConfig = require(SettingsFolder:WaitForChild("ModesConfig"))
local TipsConfig = require(SettingsFolder:WaitForChild("TipsConfig"))
local AssetIds = require(Modules:WaitForChild("AssetIds"))
local GuiVisibilityController = require(Controllers:WaitForChild("GuiVisibilityController"))
local TransitionController = require(Controllers:WaitForChild("TransitionController"))
local RoundRemote = Shared:WaitForChild("Remotes"):WaitForChild("RoundRemote") :: RemoteEvent

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local gui = playerGui:WaitForChild("MatchLoadingGui", 30) :: ScreenGui?
if not gui then
	warn("[MatchLoadingClient] Falta StarterGui > MatchLoadingGui.")
	return
end

local MAP_WAIT = 12 -- segundos como mucho esperando las piezas del mapa
local PRELOAD_WAIT = 6
local FAILSAFE = 30 -- si algo falla, la pantalla se quita sola

local bar = gui:FindFirstChild("Bar", true)
local fill = bar and bar:FindFirstChild("Fill")
local percent = bar and bar:FindFirstChild("Percent")
local session = 0

local function text(name: string): TextLabel?
	local found = gui and gui:FindFirstChild(name, true)
	return if found and found:IsA("TextLabel") then found else nil
end

local function setProgress(ratio: number, message: string)
	ratio = math.clamp(ratio, 0, 1)
	if fill and fill:IsA("GuiObject") then
		TweenService:Create(fill, TweenInfo.new(0.2), { Size = UDim2.fromScale(ratio, 1) }):Play()
	end
	if percent and percent:IsA("TextLabel") then
		percent.Text = ("%d%%"):format(math.floor(ratio * 100))
	end
	local status = text("Status")
	if status then
		status.Text = message
	end
end

local function roleText(): (string, Color3)
	local team = ModesConfig.GetTeam(player:GetAttribute("Team") :: string?)
	local role = player:GetAttribute("Role")
	if team and team.Name ~= "Lobby" then
		return "Your team: " .. string.upper(team.Name), team.Color
	end
	if role == "blind" then
		return "YOU'RE THE BLIND", Color3.fromRGB(255, 110, 110)
	end
	return "YOU'RE A SURVIVOR", Color3.fromRGB(130, 230, 150)
end

local function hide(token: number)
	if token ~= session or not gui.Enabled then
		return
	end
	-- Cortina rápida: se quita la carga y vuelve el HUD con la pantalla tapada
	task.spawn(function()
		TransitionController.Cover({ Text = "GO!", Hold = 3 })
		if token ~= session then
			return
		end
		gui.Enabled = false
		GuiVisibilityController.Show("MatchLoading")
		TransitionController.Reveal(0.1)
	end)
end

local function partsIn(model: Instance): number
	local count = 0
	for _, descendant in model:GetDescendants() do
		if descendant:IsA("BasePart") then
			count += 1
		end
	end
	return count
end

local function load(payload: { [string]: any }, token: number)
	-- 1. Que estén todas las piezas del mapa
	local mapName = tostring(payload.Map or "")
	local expected = if type(payload.Parts) == "number" then payload.Parts else 0
	local deadline = os.clock() + MAP_WAIT
	local map: Instance? = nil
	while os.clock() < deadline and token == session do
		map = workspace:FindFirstChild(mapName)
		local have = if map then partsIn(map) else 0
		setProgress(0.1 + 0.6 * (if expected > 0 then have / expected else 1), "Loading the map…")
		if map and have >= expected then
			break
		end
		task.wait(0.1)
	end
	if token ~= session then
		return
	end
	-- 2. Sus texturas y mallas
	if map then
		setProgress(0.75, "Preparing the map…")
		local done = false
		task.spawn(function()
			pcall(function()
				ContentProvider:PreloadAsync({ map :: Instance })
			end)
			done = true
		end)
		local preloadDeadline = os.clock() + PRELOAD_WAIT
		while not done and os.clock() < preloadDeadline and token == session do
			task.wait(0.1)
		end
	end
	if token ~= session then
		return
	end
	setProgress(1, "Waiting for the other players…")
	RoundRemote:FireServer("MatchReady")
	-- Para entonces ya llegaron el rol y el equipo
	local roleLabel = text("Role")
	if roleLabel then
		local value, color = roleText()
		roleLabel.Text = value
		roleLabel.TextColor3 = color
	end
end

local function show(payload: { [string]: any })
	session += 1
	local token = session
	local mode = ModesConfig.Get(payload.Mode)
	local modeLabel = text("Mode")
	if modeLabel then
		modeLabel.Text = if mode then mode.Short else "MATCH"
		modeLabel.TextColor3 = if mode then mode.Color else Color3.fromRGB(255, 214, 64)
	end
	local icon = gui:FindFirstChild("ModeIcon", true)
	if icon and icon:IsA("ImageLabel") then
		icon.Image = if mode then AssetIds.Images[mode.Icon] or "" else ""
	end
	local mapLabel = text("Map")
	if mapLabel then
		mapLabel.Text = "Map: " .. tostring(payload.Map or "—")
	end
	local roleLabel = text("Role")
	if roleLabel then
		local value, color = roleText()
		roleLabel.Text = value
		roleLabel.TextColor3 = color
	end
	local tip = text("Tip")
	if tip then
		tip.Text = "Tip: " .. TipsConfig.Random()
	end
	setProgress(0, "Loading the map…")
	GuiVisibilityController.Hide("MatchLoading")
	gui.Enabled = true
	-- Llega con la pantalla tapada por la cortina de "GET READY!": se destapa la carga
	TransitionController.Reveal(0.15)
	task.spawn(load, payload, token)
	task.delay(FAILSAFE, hide, token)
end

RoundRemote.OnClientEvent:Connect(function(kind: string, payload: any)
	if kind == "MatchLoading" and type(payload) == "table" then
		show(payload)
	end
end)

-- Fuera la pantalla en cuanto empieza la ronda (o si la ronda se cancela)
workspace:GetAttributeChangedSignal("RoundStatus"):Connect(function()
	if workspace:GetAttribute("RoundStatus") ~= "loading" then
		hide(session)
	end
end)
player:GetAttributeChangedSignal("Status"):Connect(function()
	if player:GetAttribute("Status") ~= "game" then
		hide(session)
	end
end)
gui.Enabled = false
