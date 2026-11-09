--!strict
--[[
	CutsceneClient
	Tipo: LocalScript
	Ruta: StarterPlayer > StarterPlayerScripts > Client > CutsceneClient

	Fin de ronda para los que jugaban o miraban (RoundRemote "Cutscene" y "Summary"):
	  1. Transición (una cortina cruza la pantalla).
	  2. Cinemática en el escenario de los ganadores (Workspace > WinnerStage):
	     plano general desde el cielo → giro alrededor del podio → primer plano de cada
	     ganador (del 3º al 1º) con su tarjeta → plano final con el título, fuegos
	     artificiales y confeti. Los focos barren el escenario, hay destellos en los
	     cambios de plano y una corrección de color de cine. Suena la fanfarria.
	  3. Transición y tabla de resultados: tu rol, tiempo vivo, eliminaciones, monedas
	     recogidas, premios y total ganado.

	GUI en StarterGui > ResultsGui (editable en Studio):
	  Transition · Letterbox (Top, Bottom, Title, TitleBand, Subtitle, Names, Flash,
	                          WinnerCard > Badge (Place, Crown), Name, Tagline)
	  Summary (Result, Mode, Stats, Rewards, Total > Amount/Multiplier, Continue > Label)
	  Templates > StatRow (Icon, Label, Value) · RewardRow (Label, Value)
]]

local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SettingsFolder = game:GetService("ReplicatedStorage"):WaitForChild("Settings")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Modules = Shared:WaitForChild("Modules")
local Controllers = Shared:WaitForChild("Controllers")
local AssetIds = require(Modules:WaitForChild("AssetIds"))
local ModesConfig = require(SettingsFolder:WaitForChild("ModesConfig"))
local SfxController = require(Controllers:WaitForChild("SfxController"))
local VfxController = require(Controllers:WaitForChild("VfxController"))
local UiVfxController = require(Controllers:WaitForChild("UiVfxController"))
local MusicController = require(Controllers:WaitForChild("MusicController"))
local RoundRemote = Shared:WaitForChild("Remotes"):WaitForChild("RoundRemote") :: RemoteEvent

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local gui = playerGui:WaitForChild("ResultsGui", 30) :: ScreenGui?
if not gui then
	warn("[CutsceneClient] Falta StarterGui > ResultsGui.")
	return
end

local transition = gui:WaitForChild("Transition") :: GuiObject
local letterbox = gui:WaitForChild("Letterbox") :: GuiObject
local summary = gui:WaitForChild("Summary") :: GuiObject
local templates = gui:WaitForChild("Templates")
local HIDE_DURING = {
	"HudGui", "MenuGui", "RoundGui", "PlayerListGui", "SoundIndicatorGui", "CustomMovementCrosshair", "InventoryGui",
	"ArmoryGui", "EmotesGui", "ShopGui", "DailyRewardsGui", "CodesGui", "SettingsGui", "LeaderboardGui",
	"GroupRewardsGui", "InviteGui", "CreditsGui", "AnnouncementGui",
}
local RESULT_TEXT = { win = "VICTORY!", lose = "DEFEAT", draw = "DRAW" }
local RESULT_COLOR = {
	win = Color3.fromRGB(255, 214, 64),
	lose = Color3.fromRGB(255, 110, 110),
	draw = Color3.fromRGB(200, 200, 215),
}

transition.Visible = false
letterbox.Visible = false
summary.Visible = false
for _, template in templates:GetChildren() do
	if template:IsA("GuiObject") then
		template.Visible = false
	end
end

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

local pendingSummary: { [string]: any }? = nil
local playing = false
local hidden: { [ScreenGui]: boolean } = {}

local function text(parent: Instance?, name: string): TextLabel?
	local found = parent and parent:FindFirstChild(name, true)
	return if found and found:IsA("TextLabel") then found else nil
end

local function hideHud(hide: boolean)
	if hide then
		for _, name in HIDE_DURING do
			local screen = playerGui:FindFirstChild(name)
			if screen and screen:IsA("ScreenGui") and screen.Enabled then
				hidden[screen] = true
				screen.Enabled = false
			end
		end
	else
		for screen in hidden do
			screen.Enabled = true
		end
		table.clear(hidden)
	end
end

-- Cortina que cruza la pantalla; onCovered se llama cuando la tapa entera
local function wipe(onCovered: () -> ())
	transition.Visible = true
	transition.Position = UDim2.fromScale(-1.1, 0)
	local cover = TweenService:Create(transition, TweenInfo.new(0.45, Enum.EasingStyle.Quad, Enum.EasingDirection.InOut), { Position = UDim2.fromScale(0, 0) })
	cover:Play()
	cover.Completed:Wait()
	onCovered()
	task.wait(0.15)
	local reveal = TweenService:Create(transition, TweenInfo.new(0.45, Enum.EasingStyle.Quad, Enum.EasingDirection.InOut), { Position = UDim2.fromScale(1.1, 0) })
	reveal:Play()
	reveal.Completed:Wait()
	transition.Visible = false
end

-- Escenario de los ganadores (Workspace > WinnerStage, tools/world/build_winner_stage.luau)
type StageInfo = {
	Model: Model,
	Origin: Vector3,
	Focus: Vector3,
	Start: CFrame,
	Finish: CFrame,
	Spots: { BasePart },
	Fireworks: { BasePart },
	Confetti: ParticleEmitter?,
}

local function getStage(): StageInfo?
	local stage = workspace:FindFirstChild("WinnerStage")
	if not stage or not stage:IsA("Model") then
		return nil
	end
	local savedOrigin = stage:GetAttribute("Origin")
	local origin = if typeof(savedOrigin) == "Vector3" then savedOrigin else stage:GetPivot().Position
	local focus = origin + Vector3.new(0, 7.5, 4)
	local pads = stage:FindFirstChild("Pads")
	local pad1 = pads and pads:FindFirstChild("Pad1")
	if pad1 and pad1:IsA("BasePart") then
		focus = pad1.Position + Vector3.new(0, pad1.Size.Y / 2 + 3, 0)
	end
	local start = stage:FindFirstChild("CameraStart")
	local finish = stage:FindFirstChild("CameraEnd")
	local spots: { BasePart } = {}
	local spotFolder = stage:FindFirstChild("Spotlights")
	if spotFolder then
		for _, item in spotFolder:GetChildren() do
			if item:IsA("BasePart") then
				table.insert(spots, item)
			end
		end
	end
	local fireworks: { BasePart } = {}
	local fireworkFolder = stage:FindFirstChild("FireworkPoints")
	if fireworkFolder then
		for _, item in fireworkFolder:GetChildren() do
			if item:IsA("BasePart") then
				table.insert(fireworks, item)
			end
		end
	end
	local confettiPart = stage:FindFirstChild("Confetti")
	local confetti = confettiPart and confettiPart:FindFirstChildOfClass("ParticleEmitter")
	return {
		Model = stage,
		Origin = origin,
		Focus = focus,
		Start = if start and start:IsA("BasePart") then start.CFrame else CFrame.lookAt(focus + Vector3.new(0, 24, -60), focus),
		Finish = if finish and finish:IsA("BasePart") then finish.CFrame else CFrame.lookAt(focus + Vector3.new(0, -4, -21), focus),
		Spots = spots,
		Fireworks = fireworks,
		Confetti = confetti,
	}
end

local function setLetterbox(payload: { [string]: any })
	local title = text(letterbox, "Title")
	if title then
		title.Text = payload.Title or ""
		title.TextColor3 = if typeof(payload.Color) == "Color3" then payload.Color else Color3.new(1, 1, 1)
	end
	local subtitle = text(letterbox, "Subtitle")
	if subtitle then
		subtitle.Text = payload.Subtitle or ""
	end
	local names = text(letterbox, "Names")
	if names then
		local list = payload.Names or {}
		names.Text = if #list > 0 then table.concat(list, "  ·  ") else ""
	end
end

local function clearList(container: Instance?)
	if not container then
		return
	end
	for _, child in container:GetChildren() do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end
end

local function addRow(container: Instance?, templateName: string, order: number, label: string, value: string, iconKey: string?)
	local template = templates:FindFirstChild(templateName)
	if not container or not template or not template:IsA("GuiObject") then
		return
	end
	local row = template:Clone()
	row.Visible = true
	row.LayoutOrder = order
	local labelText = text(row, "Label")
	if labelText then
		labelText.Text = label
	end
	local valueText = text(row, "Value")
	if valueText then
		valueText.Text = value
	end
	local icon = row:FindFirstChild("Icon")
	if icon and icon:IsA("ImageLabel") then
		icon.Image = if iconKey then AssetIds.Images[iconKey] or "" else ""
		icon.Visible = iconKey ~= nil
	end
	row.Parent = container
end

local function formatTime(seconds: number): string
	return ("%d:%02d"):format(seconds // 60, seconds % 60)
end

local function showSummary(data: { [string]: any })
	local result = text(summary, "Result")
	if result then
		result.Text = RESULT_TEXT[data.Result] or "ROUND OVER"
		result.TextColor3 = RESULT_COLOR[data.Result] or Color3.new(1, 1, 1)
	end
	local mode = text(summary, "Mode")
	if mode then
		local info = ModesConfig.Get(data.Mode)
		mode.Text = ("%s · %s"):format(if info then info.Name else "", data.Role or "")
	end
	local stats = summary:FindFirstChild("Stats")
	clearList(stats)
	addRow(stats, "StatRow", 1, "Role", data.Role or "-", "IconPlayer")
	addRow(stats, "StatRow", 2, "Time alive", formatTime(data.TimeAlive or 0), "IconTimer")
	addRow(stats, "StatRow", 3, "Eliminations", tostring(data.Kills or 0), "IconSkull")
	addRow(stats, "StatRow", 4, "Coins collected", tostring(data.CoinsCollected or 0), "IconCoin")
	local rewards = summary:FindFirstChild("Rewards")
	clearList(rewards)
	for index, reward in data.Rewards or {} do
		addRow(rewards, "RewardRow", index, reward.Label, ("+%d"):format(reward.Amount), nil)
	end
	local total = summary:FindFirstChild("Total")
	local amount = text(total, "Amount")
	if amount then
		amount.Text = ("+%d"):format(data.Total or 0)
	end
	local multiplier = text(total, "Multiplier")
	if multiplier then
		local value = data.Multiplier or 1
		multiplier.Visible = value > 1.001
		multiplier.Text = ("x%s"):format((string.format("%.1f", value):gsub("%.0$", "")))
	end
	UiVfxController.OpenPanel(summary)
	if data.Result == "win" then
		UiVfxController.Burst("RewardReveal", summary, { Scale = 40 })
	end
	if total and total:IsA("GuiObject") then
		task.delay(0.4, function()
			UiVfxController.Burst("CoinGain", total, { Scale = 28 })
			SfxController.Play("CoinPickup", { Group = "Ui" })
		end)
	end
end

-- Rayos del panel de resultados girando mientras se ve
game:GetService("RunService").RenderStepped:Connect(function(dt: number)
	if summary.Visible then
		local rays = summary:FindFirstChild("Rays")
		if rays and rays:IsA("GuiObject") then
			rays.Rotation = (rays.Rotation + 20 * dt) % 360
		end
	end
end)

--------------------------------------------------------------------------------
-- Cinemática
--------------------------------------------------------------------------------
local Lighting = game:GetService("Lighting")
local RunService = game:GetService("RunService")
local Debris = game:GetService("Debris")

local PLACE_TAGLINES = { "CHAMPION", "RUNNER-UP", "THIRD PLACE" }
local FIREWORK_COLORS = {
	Color3.fromRGB(255, 80, 120),
	Color3.fromRGB(255, 210, 60),
	Color3.fromRGB(80, 200, 255),
	Color3.fromRGB(150, 230, 90),
	Color3.fromRGB(200, 120, 255),
}
local random = Random.new()

local function ease(alpha: number): number
	-- Suave al empezar y al acabar
	alpha = math.clamp(alpha, 0, 1)
	return alpha * alpha * (3 - 2 * alpha)
end

local function flash(strength: number?)
	local frame = letterbox:FindFirstChild("Flash")
	if frame and frame:IsA("GuiObject") then
		frame.BackgroundTransparency = 1 - (strength or 0.55)
		TweenService:Create(frame, TweenInfo.new(0.4, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { BackgroundTransparency = 1 }):Play()
	end
end

-- Fuego artificial: sube con estela y estalla en chispas de color
local function firework(from: Vector3)
	local color = FIREWORK_COLORS[random:NextInteger(1, #FIREWORK_COLORS)]
	local rocket = Instance.new("Part")
	rocket.Name = "CutsceneFirework"
	rocket.Shape = Enum.PartType.Ball
	rocket.Size = Vector3.one * 0.6
	rocket.Material = Enum.Material.Neon
	rocket.Color = color
	rocket.Anchored = true
	rocket.CanCollide = false
	rocket.CanQuery = false
	rocket.CanTouch = false
	rocket.CastShadow = false
	rocket.Position = from
	local a0 = Instance.new("Attachment")
	a0.Position = Vector3.new(0, 0.3, 0)
	a0.Parent = rocket
	local a1 = Instance.new("Attachment")
	a1.Position = Vector3.new(0, -0.3, 0)
	a1.Parent = rocket
	local trail = Instance.new("Trail")
	trail.Attachment0 = a0
	trail.Attachment1 = a1
	trail.Lifetime = 0.35
	trail.LightEmission = 1
	trail.Color = ColorSequence.new(color, Color3.new(1, 1, 1))
	trail.WidthScale = NumberSequence.new(1, 0)
	trail.Parent = rocket
	rocket.Parent = workspace
	local height = random:NextNumber(22, 34)
	local target = from + Vector3.new(random:NextNumber(-4, 4), height, random:NextNumber(-3, 3))
	local rise = TweenService:Create(rocket, TweenInfo.new(0.75, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Position = target })
	rise:Play()
	rise.Completed:Connect(function()
		rocket.Transparency = 1
		local emitter = Instance.new("ParticleEmitter")
		emitter.Texture = "rbxasset://textures/particles/sparkles_main.dds"
		emitter.Color = ColorSequence.new(color, Color3.new(1, 1, 1))
		emitter.LightEmission = 1
		emitter.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1.4), NumberSequenceKeypoint.new(1, 0) })
		emitter.Lifetime = NumberRange.new(0.9, 1.5)
		emitter.Speed = NumberRange.new(18, 30)
		emitter.Drag = 2.5
		emitter.Acceleration = Vector3.new(0, -9, 0)
		emitter.SpreadAngle = Vector2.new(180, 180)
		emitter.Rate = 0
		emitter.Parent = a0
		emitter:Emit(90)
		local light = Instance.new("PointLight")
		light.Color = color
		light.Range = 40
		light.Brightness = 6
		light.Parent = rocket
		TweenService:Create(light, TweenInfo.new(0.8), { Brightness = 0 }):Play()
		SfxController.PlayAt("Explosion", target, { Volume = 0.25, Pitch = random:NextNumber(1.3, 1.7) })
	end)
	Debris:AddItem(rocket, 3)
end

-- Barrido de los focos (se mueven en local y se dejan como estaban al acabar)
local function sweepSpots(spots: { BasePart }, saved: { [BasePart]: CFrame }, time: number)
	for index, spot in spots do
		local base = saved[spot]
		local target = spot:GetAttribute("Target")
		if base and typeof(target) == "Vector3" then
			local offset = Vector3.new(math.sin(time * 1.4 + index * 1.7) * 9, 0, math.cos(time * 1.1 + index * 2.3) * 5)
			spot.CFrame = CFrame.lookAt(base.Position, target + offset)
		end
	end
end

-- Modelos de los ganadores (CutsceneService los pone en los podios), en orden de podio
local function winnerModels(stage: Model, ids: { number }): { Model }
	local models: { Model } = {}
	local deadline = os.clock() + 1
	repeat
		table.clear(models)
		for _, id in ids do
			for _, child in stage:GetChildren() do
				if child:IsA("Model") and child:GetAttribute("UserId") == id and child:FindFirstChild("Head") then
					table.insert(models, child)
					break
				end
			end
		end
		if #models >= math.min(#ids, 1) then
			break
		end
		task.wait(0.1)
	until os.clock() > deadline
	return models
end

-- Brillo que cruza un elemento (ShineClip > Shine)
local function sweepShine(item: Instance?)
	local clip = item and item:FindFirstChild("ShineClip")
	local shine = clip and clip:FindFirstChild("Shine")
	if shine and shine:IsA("GuiObject") then
		shine.Position = UDim2.fromScale(-0.3, 0.5)
		TweenService:Create(shine, TweenInfo.new(0.7, Enum.EasingStyle.Quad, Enum.EasingDirection.InOut), { Position = UDim2.fromScale(1.3, 0.5) }):Play()
	end
end

local function setStars(visible: boolean)
	for _, item in letterbox:GetChildren() do
		if item:GetAttribute("CutsceneStar") and item:IsA("GuiObject") then
			item.Visible = visible
		end
	end
end

local function showCard(place: number, displayName: string)
	local card = letterbox:FindFirstChild("WinnerCard")
	if not card or not card:IsA("GuiObject") then
		return
	end
	local placeLabel = text(card, "Place")
	if placeLabel then
		placeLabel.Text = "#" .. place
	end
	local nameLabel = text(card, "Name")
	if nameLabel then
		nameLabel.Text = string.upper(displayName)
	end
	local tagline = text(card, "Tagline")
	if tagline then
		tagline.Text = PLACE_TAGLINES[place] or "WINNER"
	end
	local crown = card:FindFirstChild("Crown", true)
	if crown and crown:IsA("GuiObject") then
		crown.Visible = place == 1
	end
	local target = card:GetAttribute("BasePosition")
	if typeof(target) ~= "UDim2" then
		target = card.Position
		card:SetAttribute("BasePosition", target)
	end
	local base = target :: UDim2
	card.Visible = true
	card.Position = base - UDim2.fromScale(0.5, 0)
	TweenService:Create(card, TweenInfo.new(0.35, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Position = base }):Play()
	-- Rebote de la tarjeta, la insignia entra girando, brillo y destellos
	local pop = card:FindFirstChild("PopScale")
	if pop and pop:IsA("UIScale") then
		pop.Scale = 0.4
		TweenService:Create(pop, TweenInfo.new(0.45, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
	end
	local badge = card:FindFirstChild("Badge")
	if badge and badge:IsA("GuiObject") then
		badge.Rotation = -300
		TweenService:Create(badge, TweenInfo.new(0.55, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Rotation = 6 }):Play()
	end
	task.delay(0.3, sweepShine, card)
	task.delay(0.25, function()
		UiVfxController.Burst("RewardReveal", card, { Scale = 30 })
	end)
	SfxController.Play("SpinReveal", { Group = "Ui", Volume = 0.8 })
end

local function hideCard()
	local card = letterbox:FindFirstChild("WinnerCard")
	if card and card:IsA("GuiObject") then
		card.Visible = false
	end
end

-- Franjas de cine que entran desde fuera de la pantalla
local function slideBars()
	local top = letterbox:FindFirstChild("Top")
	local bottom = letterbox:FindFirstChild("Bottom")
	for _, bar in { top, bottom } do
		if bar and bar:IsA("GuiObject") then
			local base = bar:GetAttribute("BasePosition")
			if typeof(base) ~= "UDim2" then
				base = bar.Position
				bar:SetAttribute("BasePosition", base)
			end
			local rest = base :: UDim2
			local away = if bar == top then UDim2.fromScale(0, -bar.Size.Y.Scale) else UDim2.fromScale(0, bar.Size.Y.Scale)
			bar.Position = rest + away
			TweenService:Create(bar, TweenInfo.new(0.5, Enum.EasingStyle.Quint, Enum.EasingDirection.Out), { Position = rest }):Play()
		end
	end
end

local function slamTitle()
	setStars(true)
	task.delay(0.35, sweepShine, letterbox:FindFirstChild("TitleBand"))
	local band = letterbox:FindFirstChild("TitleBand")
	local title = letterbox:FindFirstChild("Title")
	for _, item in { band, title } do
		if item and item:IsA("GuiObject") then
			item.Visible = true
			local scale = item:FindFirstChild("SlamScale") :: UIScale?
			if not scale then
				local created = Instance.new("UIScale")
				created.Name = "SlamScale"
				created.Parent = item
				scale = created
			end
			local uiScale = scale :: UIScale
			uiScale.Scale = 2.2
			TweenService:Create(uiScale, TweenInfo.new(0.45, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
		end
	end
end

-- Corrección de color solo durante la cinemática
local function cinematicLook(): () -> ()
	local correction = Instance.new("ColorCorrectionEffect")
	correction.Name = "CutsceneColor"
	correction.Saturation = 0
	correction.Contrast = 0
	correction.Parent = Lighting
	-- Sin brillo extra (Bloom): con los neones del escenario quema la imagen
	TweenService:Create(correction, TweenInfo.new(0.8), { Saturation = 0.2, Contrast = 0.1 }):Play()
	return function()
		correction:Destroy()
	end
end

type Shot = { Duration: number, Fov: { number }, Eval: (alpha: number) -> CFrame, Ease: ((number) -> number)?, OnStart: (() -> ())? }

-- Golpe de cámara: sacudida que se apaga sola (la suma el bucle de la cinemática)
local shakeUntil, shakeStrength = 0, 0
local function shake(strength: number, seconds: number)
	shakeStrength = math.max(strength, if os.clock() < shakeUntil then shakeStrength else 0)
	shakeUntil = os.clock() + seconds
end

-- Rápido al principio y frena al final (latigazo de cámara)
local function whip(alpha: number): number
	alpha = math.clamp(alpha, 0, 1)
	return 1 - (1 - alpha) ^ 4
end

local function buildShots(stage: StageInfo, models: { Model }, duration: number): { Shot }
	local focus = stage.Focus
	local shots: { Shot } = {}
	local closeCount = math.min(#models, 3)
	-- Reparto del tiempo (en fracciones de la duración)
	local parts = if closeCount > 0
		then { Spiral = 0.13, Rush = 0.1, Orbit = 0.13, Close = 0.32, Top = 0.1, Hero = 0.22 }
		else { Spiral = 0.2, Rush = 0.15, Orbit = 0.25, Close = 0, Top = 0.15, Hero = 0.25 }
	local mainHead = if models[1] then (models[1]:FindFirstChild("Head") :: BasePart).Position else focus
	-- 1. Espiral bajando desde el cielo
	table.insert(shots, {
		Duration = duration * parts.Spiral,
		Fov = { 80, 62 },
		Ease = whip,
		Eval = function(alpha)
			local angle = math.rad(200 - 200 * alpha)
			local radius = 55 - 30 * alpha
			local position = focus + Vector3.new(math.sin(angle) * radius, 45 - 37 * alpha, -math.cos(angle) * radius)
			return CFrame.lookAt(position, focus) * CFrame.Angles(0, 0, math.rad(-18 * (1 - alpha)))
		end,
	})
	-- 2. Carrera a ras de suelo por la pasarela hacia el podio
	table.insert(shots, {
		Duration = duration * parts.Rush,
		Fov = { 85, 50 },
		Ease = whip,
		Eval = function(alpha)
			local position = focus + Vector3.new(0, -5.5 + 2 * alpha, -34 + 20 * alpha)
			return CFrame.lookAt(position, mainHead + Vector3.new(0, 1, 0))
		end,
		OnStart = function()
			flash(0.5)
			shake(0.6, 0.35)
		end,
	})
	-- 3. Giro rápido y cerrado alrededor del podio, con la cámara inclinada
	table.insert(shots, {
		Duration = duration * parts.Orbit,
		Fov = { 58, 48 },
		Eval = function(alpha)
			local angle = math.rad(-110 + 220 * alpha)
			local position = focus + Vector3.new(math.sin(angle) * 14, 1 + math.sin(alpha * math.pi) * 5, -math.cos(angle) * 14)
			return CFrame.lookAt(position, focus) * CFrame.Angles(0, 0, math.rad(12 * math.sin(alpha * math.pi * 2)))
		end,
		OnStart = function()
			flash(0.35)
		end,
	})
	-- 4. Primeros planos con latigazo (del tercero al primero)
	for order = closeCount, 1, -1 do
		local model = models[order]
		local head = model:FindFirstChild("Head") :: BasePart
		local side = if order % 2 == 0 then -1 else 1
		local headPosition = head.Position
		local look = headPosition + Vector3.new(0, -0.8, 0)
		local from = CFrame.lookAt(headPosition + Vector3.new(side * 9, 3, -20), look) * CFrame.Angles(0, 0, math.rad(side * 14))
		local to = CFrame.lookAt(headPosition + Vector3.new(side * 1.6, 0.6, -9.5), look) * CFrame.Angles(0, 0, math.rad(side * 3))
		local player = Players:GetPlayerByUserId(model:GetAttribute("UserId") :: number)
		local displayName = (model:GetAttribute("DisplayName") :: string?) or (player and player.DisplayName) or "Winner"
		table.insert(shots, {
			Duration = duration * parts.Close / closeCount,
			Fov = { 60, 34 },
			Ease = function(alpha)
				return alpha -- el latigazo va dentro de Eval
			end,
			Eval = function(alpha)
				-- Latigazo y luego un ligero deslizamiento lateral mientras sale la tarjeta
				local drift = CFrame.new(side * 0.6 * alpha, 0, 0)
				return from:Lerp(to, whip(math.min(alpha * 1.6, 1))) * drift
			end,
			OnStart = function()
				flash(0.65)
				shake(0.5, 0.3)
				showCard(order, displayName)
			end,
		})
	end
	-- 5. Plano cenital girando sobre el ganador
	table.insert(shots, {
		Duration = duration * parts.Top,
		Fov = { 58, 44 },
		Eval = function(alpha)
			local angle = math.rad(360 * alpha)
			local position = mainHead + Vector3.new(math.sin(angle) * 2.5, 15 - 6 * alpha, -math.cos(angle) * 2.5)
			return CFrame.lookAt(position, mainHead, Vector3.new(math.sin(angle), 0, -math.cos(angle)))
		end,
		OnStart = function()
			hideCard()
			flash(0.4)
		end,
	})
	-- 6. Plano final de héroe (abajo, mirando hacia arriba) con fuegos y confeti
	local heroFrom = stage.Finish * CFrame.new(0, -2, 10)
	table.insert(shots, {
		Duration = duration * parts.Hero,
		Fov = { 75, 52 },
		Ease = whip,
		Eval = function(alpha)
			return heroFrom:Lerp(stage.Finish, alpha) * CFrame.Angles(0, 0, math.rad(4 * math.sin(alpha * math.pi)))
		end,
		OnStart = function()
			flash(0.8)
			shake(1.1, 0.6)
			slamTitle()
			local title = letterbox:FindFirstChild("Title", true)
			if title and title:IsA("GuiObject") then
				UiVfxController.Burst("RoundBanner", title, { Scale = 40 })
			end
			if stage.Confetti then
				stage.Confetti.Enabled = true
				stage.Confetti:Emit(250)
			end
			for index, point in stage.Fireworks do
				task.delay(index * 0.1, function()
					firework(point.Position)
					shake(0.35, 0.2)
				end)
			end
			VfxController.Play("VictoryConfetti", focus + Vector3.new(0, 4, 0))
		end,
	})
	return shots
end

local function playCutscene(payload: { [string]: any })
	if playing then
		return
	end
	playing = true
	local duration = math.max(payload.Duration or 10, 3)
	local camera = workspace.CurrentCamera
	local stage = getStage()
	local models = if stage then winnerModels(stage.Model, payload.Winners or {}) else {}
	local shots = if stage then buildShots(stage, models, duration) else {}
	local savedSpots: { [BasePart]: CFrame } = {}
	local savedFov = if camera then camera.FieldOfView else 70
	local restoreLook: (() -> ())? = nil
	wipe(function()
		hideHud(true)
		if camera and stage then
			if cameraController then
				cameraController.Suspend("WinnerCutscene", true)
			end
			camera.CameraType = Enum.CameraType.Scriptable
			camera.CFrame = stage.Start
			for _, spot in stage.Spots do
				savedSpots[spot] = spot.CFrame
			end
		end
		setLetterbox(payload)
		hideCard()
		local band = letterbox:FindFirstChild("TitleBand")
		if band and band:IsA("GuiObject") then
			band.Visible = true
		end
		letterbox.Visible = true
		slideBars()
		restoreLook = cinematicLook()
	end)
	MusicController.PlaySting()
	SfxController.Play(if payload.Won then "Victory" elseif payload.Draw then "RoundEnd" else "Defeat", { Group = "Ui" })
	slamTitle()
	-- Primeros fuegos al aparecer el escenario
	if stage then
		for index = 1, math.min(2, #stage.Fireworks) do
			task.delay(0.3 + index * 0.25, firework, stage.Fireworks[index].Position)
		end
	end
	-- Planos de cámara
	local started = os.clock()
	local shotIndex = 0
	local shotStart = 0
	local nextFirework = 1.6
	local connection = RunService.RenderStepped:Connect(function()
		if not camera or not stage or #shots == 0 then
			return
		end
		local elapsed = os.clock() - started
		-- Plano actual
		local index, begin = 1, 0
		for i, shot in shots do
			if elapsed < begin + shot.Duration or i == #shots then
				index = i
				break
			end
			begin += shot.Duration
		end
		local shot = shots[index]
		if index ~= shotIndex then
			shotIndex = index
			shotStart = begin
			if shot.OnStart then
				task.spawn(shot.OnStart)
			end
		end
		local alpha = math.clamp((elapsed - shotStart) / shot.Duration, 0, 1)
		local eased = (shot.Ease or ease)(alpha)
		-- Cámara en mano (vaivén suave) + golpes de cámara (shake)
		local handheld = CFrame.Angles(math.noise(elapsed * 1.3, 0) * 0.014, math.noise(0, elapsed * 1.1) * 0.014, math.noise(elapsed * 0.9, 7) * 0.012)
		local kick = 0
		if os.clock() < shakeUntil then
			kick = shakeStrength * math.clamp((shakeUntil - os.clock()) / 0.4, 0, 1)
		end
		local jolt = CFrame.new(random:NextNumber(-1, 1) * kick * 0.35, random:NextNumber(-1, 1) * kick * 0.35, 0)
		camera.CFrame = shot.Eval(eased) * handheld * jolt
		camera.FieldOfView = shot.Fov[1] + (shot.Fov[2] - shot.Fov[1]) * eased + kick * 5
		-- Estrellas del título que laten y rayos de la tarjeta que giran
		for _, item in letterbox:GetChildren() do
			if item:GetAttribute("CutsceneStar") and item:IsA("GuiObject") then
				item.Rotation = math.sin(elapsed * 3 + item.AbsolutePosition.X) * 18
			end
		end
		local rays = letterbox:FindFirstChild("Rays", true)
		if rays and rays:IsA("GuiObject") then
			rays.Rotation = elapsed * 90
		end
		sweepSpots(stage.Spots, savedSpots, elapsed)
		-- Fuegos sueltos durante el giro y los primeros planos
		if elapsed >= nextFirework and index < #shots and #stage.Fireworks > 0 then
			nextFirework = elapsed + random:NextNumber(0.5, 0.9)
			firework(stage.Fireworks[random:NextInteger(1, #stage.Fireworks)].Position)
		end
	end)
	task.wait(duration)
	connection:Disconnect()
	wipe(function()
		letterbox.Visible = false
		hideCard()
		setStars(false)
		if restoreLook then
			restoreLook()
		end
		for spot, cframe in savedSpots do
			spot.CFrame = cframe
		end
		if stage and stage.Confetti then
			stage.Confetti.Enabled = false
		end
		if camera then
			camera.FieldOfView = savedFov
		end
		if cameraController then
			cameraController.Suspend("WinnerCutscene", false)
		end
		hideHud(false)
		local data = pendingSummary
		if data then
			showSummary(data)
		end
	end)
	playing = false
end

RoundRemote.OnClientEvent:Connect(function(kind: string, payload: any)
	if kind == "Cutscene" and type(payload) == "table" then
		task.spawn(playCutscene, payload)
	elseif kind == "Summary" and type(payload) == "table" then
		pendingSummary = payload
	end
end)

local continueButton = summary:FindFirstChild("Continue", true)
if continueButton and continueButton:IsA("GuiButton") then
	UiVfxController.BindButton(continueButton)
	continueButton.Activated:Connect(function()
		UiVfxController.ClosePanel(summary)
		pendingSummary = nil
	end)
end

-- La tabla se cierra sola al empezar otra votación o ronda
workspace:GetAttributeChangedSignal("RoundStatus"):Connect(function()
	local status = workspace:GetAttribute("RoundStatus")
	if (status == "modevote" or status == "ingame") and summary.Visible then
		UiVfxController.ClosePanel(summary)
		pendingSummary = nil
	end
end)
