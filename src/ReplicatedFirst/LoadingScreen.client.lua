--!strict
--[[
	LoadingScreen
	Tipo: LocalScript
	Ruta: ReplicatedFirst > LoadingScreen

	Pantalla de carga al entrar al juego (ReplicatedFirst > LoadingGui, editable en Studio).
	Quita la de Roblox, espera a que cargue el juego y precarga las imágenes, sonidos y
	animaciones (las de los módulos de configuración y las de la interfaz). Al terminar
	marca PlayerGui con el atributo "AssetsLoaded" y desaparece; entonces sale el menú
	principal (MainMenuClient).

	LoadingGui: Background · Title · Bar (Fill, Percent) · Status · Tip · Blind · Survivor
]]

local Players = game:GetService("Players")
local ReplicatedFirst = game:GetService("ReplicatedFirst")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ContentProvider = game:GetService("ContentProvider")
local TweenService = game:GetService("TweenService")
local SettingsFolder = game:GetService("ReplicatedStorage"):WaitForChild("Settings")

local MAX_WAIT = 30 -- segundos como mucho precargando
local MIN_TIME = 1.5 -- que la pantalla no parpadee
local TIP_TIME = 4.5

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local template = script.Parent:WaitForChild("LoadingGui", 10)
local startedAt = os.clock()

local gui: ScreenGui? = nil
if template and template:IsA("ScreenGui") then
	local clone = template:Clone()
	clone.Enabled = true
	clone.Parent = playerGui
	gui = clone
end
pcall(function()
	ReplicatedFirst:RemoveDefaultLoadingScreen()
end)

local function find(name: string): Instance?
	return if gui then gui:FindFirstChild(name, true) else nil
end

local bar = find("Bar")
local fill = bar and bar:FindFirstChild("Fill")
local percent = bar and bar:FindFirstChild("Percent")
local status = find("Status")
local tip = find("Tip")

local function setProgress(ratio: number, message: string?)
	ratio = math.clamp(ratio, 0, 1)
	if fill and fill:IsA("GuiObject") then
		fill.Size = UDim2.fromScale(ratio, 1)
		fill.Visible = ratio > 0.01
	end
	if percent and percent:IsA("TextLabel") then
		percent.Text = ("%d%%"):format(math.floor(ratio * 100))
	end
	if message and status and status:IsA("TextLabel") then
		status.Text = message
	end
end
setProgress(0, "Connecting…")

-- Mantiene la marca también en las plantillas que ya existían en Studio.
local title = find("Title")
if title and title:IsA("TextLabel") then
	title.Text = "SEE OR DIE"
end

if not game:IsLoaded() then
	setProgress(0.05, "Loading the world…")
	game.Loaded:Wait()
end

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Modules = Shared:WaitForChild("Modules")

-- Consejos que van cambiando
local done = false
task.spawn(function()
	local ok, TipsConfig = pcall(function()
		return require(SettingsFolder:WaitForChild("TipsConfig")) :: any
	end)
	if not ok then
		return
	end
	local random = Random.new()
	while not done do
		if tip and tip:IsA("TextLabel") then
			tip.Text = "Tip: " .. TipsConfig.Random(random)
		end
		task.wait(TIP_TIME)
	end
end)

-- Ids de los módulos de configuración (cualquier "rbxassetid://…" o "rbxasset://…")
local function collect(value: any, list: { string }, seen: { [any]: boolean })
	if type(value) == "string" then
		if (string.find(value, "^rbxassetid://") or string.find(value, "^rbxasset://")) and not seen[value] then
			seen[value] = true
			table.insert(list, value)
		end
	elseif type(value) == "table" and not seen[value] then
		seen[value] = true
		for _, child in value do
			collect(child, list, seen)
		end
	end
end

local function idsFrom(names: { string }): { string }
	local list: { string } = {}
	local seen: { [any]: boolean } = {}
	for _, name in names do
		local module = Modules:FindFirstChild(name) or SettingsFolder:FindFirstChild(name)
		if module and module:IsA("ModuleScript") then
			local ok, data = pcall(require, module)
			if ok then
				collect(data, list, seen)
			end
		end
	end
	return list
end

-- Cada id como el tipo de recurso que es (si no, Roblox intenta cargarlo como imagen)
local assets: { any } = {}
for _, id in idsFrom({ "AssetIds" }) do
	table.insert(assets, id)
end
for _, id in idsFrom({ "AudioConfig", "SoundLibrary" }) do
	local sound = Instance.new("Sound")
	sound.SoundId = id
	table.insert(assets, sound)
end
for _, id in idsFrom({ "AnimationsConfig" }) do
	local animation = Instance.new("Animation")
	animation.AnimationId = id
	table.insert(assets, animation)
end
-- Después, la interfaz (sus imágenes)
local instances: { Instance } = { playerGui }

local total = #assets
local loaded = 0
local phase = 1
local finished = false
task.spawn(function()
	pcall(function()
		ContentProvider:PreloadAsync(assets, function()
			loaded += 1
		end)
	end)
	phase = 2
	pcall(function()
		ContentProvider:PreloadAsync(instances)
	end)
	finished = true
end)

local deadline = os.clock() + MAX_WAIT
while not finished and os.clock() < deadline do
	if phase == 1 then
		setProgress(0.1 + 0.75 * loaded / math.max(total, 1), ("Loading assets… %d/%d"):format(loaded, total))
	else
		setProgress(0.9, "Preparing the interface…")
	end
	task.wait(0.1)
end
setProgress(1, "Ready!")
local remaining = MIN_TIME - (os.clock() - startedAt)
if remaining > 0 then
	task.wait(remaining)
end
done = true

playerGui:SetAttribute("AssetsLoaded", true)
if gui then
	local fade = TweenInfo.new(0.5, Enum.EasingStyle.Quad)
	for _, item in gui:GetDescendants() do
		if item:IsA("TextLabel") then
			TweenService:Create(item, fade, { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
		elseif item:IsA("ImageLabel") then
			TweenService:Create(item, fade, { ImageTransparency = 1, BackgroundTransparency = 1 }):Play()
		elseif item:IsA("Frame") then
			TweenService:Create(item, fade, { BackgroundTransparency = 1 }):Play()
		elseif item:IsA("UIStroke") then
			TweenService:Create(item, fade, { Transparency = 1 }):Play()
		end
	end
	task.wait(0.55)
	gui:Destroy()
end
