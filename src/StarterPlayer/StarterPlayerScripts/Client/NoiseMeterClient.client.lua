--!strict
--[[
	NoiseMeterClient
	Tipo: LocalScript
	Ruta: StarterPlayer > StarterPlayerScripts > Client > NoiseMeterClient

	Sound-o-meter de los supervivientes: muestra el nivel de ruido que calcula el
	servidor (atributo NoiseLevel del jugador, NoiseMeterService). Solo se ve mientras
	el servidor lo manda (supervivientes vivos en partida; el ciego no lo tiene).

	GUI: StarterGui > HudGui > NoiseMeter (tools/ui/build_top_noise.luau)
	  Dial (velocímetro verde → rojo) > Needle (gira de -90 a 90) · Pop (UIScale).
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local GameplayConfig = require(ReplicatedStorage:WaitForChild("Settings"):WaitForChild("GameplayConfig")) :: any

local settings = GameplayConfig.NoiseMeter
local player = Players.LocalPlayer

local hud = player:WaitForChild("PlayerGui"):WaitForChild("HudGui", 30)
local meter = hud and hud:FindFirstChild("NoiseMeter")
if not meter or not meter:IsA("GuiObject") then
	warn("[NoiseMeterClient] Falta StarterGui > HudGui > NoiseMeter: el sound-o-meter no se muestra.")
	return
end
local meterFrame = meter :: GuiObject
local needle = meterFrame:FindFirstChild("Needle", true)
local stateLabel = meterFrame:FindFirstChild("State", true)
local pop = meterFrame:FindFirstChild("Pop")

local shown = 0 -- nivel mostrado (0-1), sigue al real suavemente
local lastLevel = 0
local popUntil = 0

local function stateFor(level: number)
	for _, entry in settings.States do
		if level < entry.Level then
			return entry
		end
	end
	return settings.States[#settings.States]
end

RunService.RenderStepped:Connect(function(dt: number)
	local level = player:GetAttribute(settings.Attribute)
	if type(level) ~= "number" then
		meterFrame.Visible = false
		shown = 0
		lastLevel = 0
		return
	end
	meterFrame.Visible = true
	-- Una subida de golpe (salto, ataque...) hace "pop"
	if level - lastLevel >= 8 then
		popUntil = os.clock() + 0.18
	end
	lastLevel = level

	local target = math.clamp(level / settings.Max, 0, 1)
	shown += (target - shown) * math.min(1, dt * 12)
	local t = os.clock()
	if needle and needle:IsA("GuiObject") then
		-- Con mucho ruido la aguja tiembla, como un medidor al límite
		local shake = if level >= 70 then math.sin(t * 38) * (1.5 + 4 * (level - 70) / 30) else 0
		needle.Rotation = -90 + 180 * shown + shake
	end

	local entry = stateFor(level)
	if stateLabel and stateLabel:IsA("TextLabel") then
		stateLabel.Text = entry.Text
		stateLabel.TextColor3 = entry.Color
	end

	if pop and pop:IsA("UIScale") then
		pop.Scale = if t < popUntil then 1.08 else pop.Scale + (1 - pop.Scale) * math.min(1, dt * 14)
	end
end)
