--!strict
--[[
	TutorialClient
	Tipo: LocalScript
	Ruta: StarterPlayer > StarterPlayerScripts > Client > TutorialClient

	Tutorial para jugadores nuevos (TutorialConfig / TutorialService):
	  · La primera vez que pulsas JUGAR te pregunta si quieres hacerlo (TutorialGui >
	    Prompt): SÍ lo empieza; NO (o la ✕) no vuelve a preguntar (se puede repetir desde
	    Ajustes > TUTORIAL). Si otra pantalla la cierra, se vuelve a preguntar más tarde.
	  · Al empezar: vuelo de cámara por la isla con la presentación (Intro).
	  · Mientras lo haces:
	      - Tarjeta de arriba (Hud): icono, paso, qué hacer y la tecla / botón / gesto del
	        paso según juegues con teclado, mando o táctil (TutorialConfig.Hints), y los
	        puntos de progreso. SKIP lo deja (sin premio).
	      - Flecha guía: un haz desde tu personaje hasta el objetivo y un marcador con la
	        distancia encima de él.
	      - En móvil y mando se resalta (late) el botón del HUD que hay que usar.
	      - Al completar un paso: "NICE!" con destellos y sonido.
	      - Si el Ciego te oye: aviso rojo, el Ciego se marca en rojo con un "!" y vuelves
	        al último punto de control (lo decide TutorialService).
	  · Al terminar: panel con la recompensa (Complete) y confeti.
	  · Se ocultan el menú de la izquierda, el estado de la ronda y la votación.

	GUI (tools/ui/build_tutorial_ui.luau): Prompt · Hud (Badge > Icon, Step, Title, Text,
	KeyChip > Key, Dots > DotN, Progress > Fill, Skip) · Intro · Celebrate · Caught ·
	Complete
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local SettingsFolder = ReplicatedStorage:WaitForChild("Settings")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Controllers = Shared:WaitForChild("Controllers")
local TutorialConfig = require(SettingsFolder:WaitForChild("TutorialConfig")) :: any
local RewardsConfig = require(SettingsFolder:WaitForChild("RewardsConfig"))
local ShopConfig = require(SettingsFolder:WaitForChild("ShopConfig"))
local DataController = require(Controllers:WaitForChild("DataController"))
local PanelController = require(Controllers:WaitForChild("PanelController"))
local GuiVisibilityController = require(Controllers:WaitForChild("GuiVisibilityController"))
local InputController = require(Controllers:WaitForChild("InputController"))
local SfxController = require(Controllers:WaitForChild("SfxController"))
local UiVfxController = require(Controllers:WaitForChild("UiVfxController"))
local TutorialRemote = Shared:WaitForChild("Remotes"):WaitForChild("TutorialRemote") :: RemoteFunction

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local gui = playerGui:WaitForChild("TutorialGui", 30)
if not gui then
	warn("[TutorialClient] Falta StarterGui > TutorialGui.")
	return
end

local HIDE_DURING = { "MenuGui", "RoundGui", "ModeVoteGui", "SpectateGui", "PlayerListGui", "AnnouncementGui" }
local ACTIVE_RING = 0.25
local IDLE_RING = 0.85
local ACTIVE_GLOW = 0.82
local CHEERS = { "NICE!", "GREAT!", "AWESOME!", "PERFECT!", "WELL DONE!" }
local CAUGHT_REASONS = {
	Sprint = "You were sprinting next to it. Walk slowly past it!",
	Dash = "Dashing is loud! Walk past it instead.",
	Whistle = "Whistling right next to the Blind gives you away!",
	Touch = "The Blind found you! Stay away from it while it is searching.",
}
local DOT_DONE = Color3.fromRGB(110, 220, 120)
local DOT_CURRENT = Color3.fromRGB(255, 200, 50)
local DOT_TODO = Color3.fromRGB(80, 80, 120)

local prompt = gui:WaitForChild("Prompt") :: GuiObject
local hud = gui:WaitForChild("Hud") :: GuiObject
local stepLabel = hud:FindFirstChild("Step", true) :: TextLabel
local titleLabel = hud:WaitForChild("Title") :: TextLabel
local textLabel = hud:WaitForChild("Text") :: TextLabel
local iconLabel = hud:FindFirstChild("Icon", true) :: TextLabel?
local keyLabel = hud:FindFirstChild("Key", true) :: TextLabel?
local keyCaption = hud:FindFirstChild("KeyCaption", true) :: TextLabel?
local dots = hud:FindFirstChild("Dots")
local progressFill = hud:WaitForChild("Progress"):WaitForChild("Fill") :: Frame
local skipButton = hud:WaitForChild("Skip") :: GuiButton
local intro = gui:FindFirstChild("Intro") :: GuiObject?
local celebrate = gui:FindFirstChild("Celebrate") :: TextLabel?
local caughtFrame = gui:FindFirstChild("Caught") :: GuiObject?
local complete = gui:FindFirstChild("Complete") :: GuiObject?

local active = false
local step = 1
local total = #TutorialConfig.Steps
local coins, coinTotal = 0, 0
local collected: { [string]: boolean } = {}
local asked = false
local answered = false -- contestó SÍ o NO (cerrarla otra pantalla no cuenta)
local busy = false
local stopPulse: (() -> ())? = nil
local spinNames: { [string]: string } = {}
for key, spin in ShopConfig.Spins do
	spinNames[key] = spin.Name
end
for _, layer in { intro, celebrate, caughtFrame, complete } do
	if layer then
		layer.Visible = false
	end
end

-- Cámara del movimiento propio (para el vuelo de presentación)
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

local function text(parent: Instance, name: string): TextLabel?
	local found = parent:FindFirstChild(name, true)
	return if found and found:IsA("TextLabel") then found else nil
end

local function invoke(action: string): (boolean, string?)
	local ok, success, reason = pcall(function()
		return TutorialRemote:InvokeServer(action)
	end)
	if not ok then
		return false, "Connection error"
	end
	return success == true, if type(reason) == "string" then reason else nil
end

local function zone(): Instance?
	return workspace:FindFirstChild("Tutorial")
end

local function pop(item: GuiObject, from: number?)
	local scale = item:FindFirstChild("Pop")
	if scale and scale:IsA("UIScale") then
		scale.Scale = from or 0.3
		TweenService:Create(scale, TweenInfo.new(0.4, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
	end
end

--------------------------------------------------------------------------------
-- Tarjeta de instrucciones
--------------------------------------------------------------------------------
local function hintFor(id: string): { [string]: any }
	return (TutorialConfig.Hints and TutorialConfig.Hints[id]) or {}
end

-- Botón del HUD que hay que usar en móvil / mando: late mientras dure el paso
local function pulseHudButton(id: string)
	if stopPulse then
		stopPulse()
		stopPulse = nil
	end
	local slotName = hintFor(id).HudSlot
	if not slotName or InputController.GetMode() == "Keyboard" then
		return
	end
	local hudGui = playerGui:FindFirstChild("HudGui")
	local slot = hudGui and hudGui:FindFirstChild(slotName, true)
	if slot and slot:IsA("GuiObject") then
		stopPulse = UiVfxController.Pulse(slot)
	end
end

local function renderHud()
	local current = TutorialConfig.Steps[step]
	if not current then
		return
	end
	local hint = hintFor(current.Id)
	local mode = InputController.GetMode()
	stepLabel.Text = ("STEP %d OF %d"):format(step, total)
	titleLabel.Text = current.Title
	local instruction = if mode == "Touch" then current.Touch elseif mode == "Gamepad" then current.Gamepad else current.Keyboard
	if current.Kind == "Coins" and coinTotal > 0 then
		instruction ..= (" <b>(%d/%d)</b>"):format(coins, coinTotal)
	end
	textLabel.Text = instruction
	if iconLabel then
		iconLabel.Text = hint.Icon or "⭐"
	end
	local key = if mode == "Touch" then hint.Touch elseif mode == "Gamepad" then hint.Gamepad else hint.Keyboard
	if keyLabel then
		keyLabel.Text = key or "GO!"
	end
	if keyCaption then
		keyCaption.Text = if key == "WALK" then "JUST" elseif key == nil or key == "GO!" then "" elseif mode == "Touch" or current.Id == "Move" then "USE" else "PRESS"
	end
	if dots then
		for index = 1, total do
			local dot = dots:FindFirstChild("Dot" .. index)
			if dot and dot:IsA("GuiObject") then
				dot.BackgroundColor3 = if index < step then DOT_DONE elseif index == step then DOT_CURRENT else DOT_TODO
				dot.Size = UDim2.fromScale(0.082, if index == step then 1.3 else 1)
			end
		end
	end
	progressFill.Size = UDim2.fromScale((step - 1) / total, 1)
	pulseHudButton(current.Id)
end

-- El anillo del paso actual brilla; los demás se apagan. Las monedas cogidas desaparecen
local function renderRings()
	local area = zone()
	if not area then
		return
	end
	local current = TutorialConfig.Steps[step]
	for _, descendant in area:GetDescendants() do
		if descendant:IsA("BasePart") then
			local ringStep = descendant:GetAttribute("Step")
			local glowStep = descendant:GetAttribute("GlowOf")
			if type(ringStep) == "string" then
				descendant.Transparency = if active and current and current.Id == ringStep then ACTIVE_RING else IDLE_RING
			elseif type(glowStep) == "string" then
				descendant.Transparency = if active and current and current.Id == glowStep then ACTIVE_GLOW else 1
			elseif descendant:GetAttribute("TutorialCoin") == true then
				descendant.Transparency = if collected[descendant.Name] then 1 else 0
			end
		elseif descendant:IsA("BillboardGui") and descendant.Name == "Label" then
			-- Cartel del paso actual más grande; los demás, discretos
			local id = descendant.Parent and string.match(descendant.Parent.Name, "^Label_(.+)$")
			local isCurrent = active and current ~= nil and current.Id == id
			local following = TutorialConfig.Steps[step + 1]
			local isNext = active and following ~= nil and following.Id == id
			descendant.Size = if isCurrent then UDim2.fromScale(14, 2.8) else UDim2.fromScale(9, 1.8)
			descendant.Enabled = isCurrent or isNext
			descendant.AlwaysOnTop = isCurrent
		end
	end
end

--------------------------------------------------------------------------------
-- Flecha guía hasta el objetivo
--------------------------------------------------------------------------------
local guide: { Beam: Beam, From: Attachment, To: Attachment, Holder: Part, Marker: BillboardGui, Distance: TextLabel }? = nil

local function buildGuide()
	if guide then
		return guide
	end
	local holder = Instance.new("Part")
	holder.Name = "TutorialGuideTarget"
	holder.Size = Vector3.one * 0.2
	holder.Transparency = 1
	holder.Anchored = true
	holder.CanCollide = false
	holder.CanQuery = false
	holder.CanTouch = false
	holder.Parent = workspace
	local to = Instance.new("Attachment")
	to.Parent = holder
	local from = Instance.new("Attachment")
	from.Name = "TutorialGuideFrom"
	local beam = Instance.new("Beam")
	beam.Attachment1 = to
	beam.Width0 = 0.6
	beam.Width1 = 0.6
	beam.FaceCamera = true
	beam.LightEmission = 1
	beam.LightInfluence = 0
	beam.Segments = 20
	beam.CurveSize0 = 6
	beam.CurveSize1 = -6
	beam.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	beam.TextureMode = Enum.TextureMode.Static
	beam.TextureLength = 2
	beam.TextureSpeed = 2
	beam.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.7), NumberSequenceKeypoint.new(0.5, 0.2), NumberSequenceKeypoint.new(1, 0.1) })
	beam.Parent = holder
	local marker = Instance.new("BillboardGui")
	marker.Name = "Marker"
	marker.Size = UDim2.fromScale(4, 2.2)
	marker.StudsOffset = Vector3.new(0, 5, 0)
	marker.AlwaysOnTop = true
	marker.LightInfluence = 0
	local arrow = Instance.new("TextLabel")
	arrow.BackgroundTransparency = 1
	arrow.Size = UDim2.fromScale(1, 0.62)
	arrow.FontFace = Font.new("rbxasset://fonts/families/LuckiestGuy.json")
	arrow.Text = "▼"
	arrow.TextScaled = true
	arrow.TextColor3 = Color3.fromRGB(255, 200, 50)
	local arrowStroke = Instance.new("UIStroke")
	arrowStroke.Color = Color3.fromRGB(22, 26, 58)
	arrowStroke.Thickness = 2
	arrowStroke.Parent = arrow
	arrow.Parent = marker
	local distance = Instance.new("TextLabel")
	distance.Name = "Distance"
	distance.BackgroundTransparency = 1
	distance.Position = UDim2.fromScale(0, 0.6)
	distance.Size = UDim2.fromScale(1, 0.4)
	distance.FontFace = Font.new("rbxasset://fonts/families/FredokaOne.json")
	distance.TextScaled = true
	distance.TextColor3 = Color3.new(1, 1, 1)
	local distanceStroke = Instance.new("UIStroke")
	distanceStroke.Color = Color3.fromRGB(22, 26, 58)
	distanceStroke.Thickness = 2
	distanceStroke.Parent = distance
	distance.Parent = marker
	marker.Parent = holder
	guide = { Beam = beam, From = from, To = to, Holder = holder, Marker = marker, Distance = distance }
	return guide
end

local function destroyGuide()
	if guide then
		guide.Holder:Destroy()
		guide.From:Destroy()
		guide = nil
	end
end

-- Dónde hay que ir ahora (nil = el paso no tiene un sitio concreto)
local function targetPosition(): Vector3?
	local area = zone()
	local current = TutorialConfig.Steps[step]
	if not area or not current then
		return nil
	end
	if current.Kind == "Ring" then
		local ring = area:FindFirstChild("Ring_" .. current.Id)
		return if ring and ring:IsA("BasePart") then ring.Position else nil
	elseif current.Kind == "Hit" then
		local dummy = area:FindFirstChild("Training Dummy")
		return if dummy and dummy:IsA("Model") then dummy:GetPivot().Position else nil
	elseif current.Kind == "Coins" then
		-- La moneda que te queda más cerca
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		local best, bestDistance = nil, math.huge
		for _, item in area:GetDescendants() do
			if item:IsA("BasePart") and item:GetAttribute("TutorialCoin") == true and not collected[item.Name] then
				local distance = if root and root:IsA("BasePart") then (item.Position - root.Position).Magnitude else 0
				if distance < bestDistance then
					best, bestDistance = item.Position, distance
				end
			end
		end
		return best
	end
	return nil
end

-- Rayos de la presentación y del panel final girando
RunService.RenderStepped:Connect(function(dt)
	for _, layer in { intro, complete } do
		local rays = layer and layer.Visible and layer:FindFirstChild("Rays")
		if rays and rays:IsA("GuiObject") then
			rays.Rotation = (rays.Rotation + 25 * dt) % 360
		end
	end
end)

RunService.RenderStepped:Connect(function(dt)
	-- Monedas girando
	local area = zone()
	if area and active then
		for _, item in area:GetDescendants() do
			if item:IsA("BasePart") and item:GetAttribute("TutorialCoin") == true then
				local position = item.Position
				item.CFrame = CFrame.Angles(0, math.rad(120) * dt, 0) * (item.CFrame - position) + position
			end
		end
	end
	if not active then
		return
	end
	local target = targetPosition()
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not target or not root or not root:IsA("BasePart") then
		if guide then
			guide.Beam.Enabled = false
			guide.Marker.Enabled = false
		end
		return
	end
	local current = buildGuide()
	if current.From.Parent ~= root then
		current.From.Parent = root
		current.From.Position = Vector3.new(0, -1.5, 0)
		current.Beam.Attachment0 = current.From
	end
	current.Holder.Position = target + Vector3.new(0, 0.5, 0)
	local distance = (target - root.Position).Magnitude
	current.Beam.Enabled = distance > 6
	current.Marker.Enabled = true
	current.Distance.Text = ("%dm"):format(math.floor(distance))
end)

--------------------------------------------------------------------------------
-- Presentación, celebraciones, aviso del Ciego y final
--------------------------------------------------------------------------------
local function playIntro()
	local camera = workspace.CurrentCamera
	local area = zone()
	if not camera or not area or not area:IsA("Model") then
		return
	end
	local center, size = area:GetBoundingBox()
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not root or not root:IsA("BasePart") then
		return
	end
	if intro then
		intro.Visible = true
		local band = intro:FindFirstChild("Band")
		if band and band:IsA("GuiObject") then
			local scale = band:FindFirstChildOfClass("UIScale") or Instance.new("UIScale")
			scale.Parent = band
			scale.Scale = 2
			TweenService:Create(scale, TweenInfo.new(0.5, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
		end
	end
	SfxController.Play("RoundStart", { Group = "Ui" })
	if cameraController then
		cameraController.Suspend("TutorialIntro", true)
	end
	camera.CameraType = Enum.CameraType.Scriptable
	local radius = math.max(size.X, size.Z) * 0.75
	local finish = CFrame.lookAt(root.Position + root.CFrame.LookVector * -14 + Vector3.new(0, 7, 0), root.Position + root.CFrame.LookVector * 10)
	local duration = 4
	local started = os.clock()
	local connection = RunService.RenderStepped:Connect(function()
		local alpha = math.clamp((os.clock() - started) / duration, 0, 1)
		local eased = alpha * alpha * (3 - 2 * alpha)
		if alpha < 0.65 then
			-- Vuelta alrededor de la isla
			local orbit = alpha / 0.65
			local angle = math.rad(-40 + 200 * orbit)
			local position = center.Position + Vector3.new(math.sin(angle) * radius, size.Y * 0.9 + 30 - 20 * orbit, math.cos(angle) * radius)
			camera.CFrame = CFrame.lookAt(position, center.Position)
		else
			-- Baja hasta detrás del jugador
			local glide = (alpha - 0.65) / 0.35
			local angle = math.rad(160)
			local from = CFrame.lookAt(center.Position + Vector3.new(math.sin(angle) * radius, size.Y * 0.9 + 10, math.cos(angle) * radius), center.Position)
			camera.CFrame = from:Lerp(finish, glide * glide * (3 - 2 * glide))
		end
		local _ = eased
	end)
	task.wait(duration)
	connection:Disconnect()
	if intro then
		intro.Visible = false
	end
	if cameraController then
		cameraController.Suspend("TutorialIntro", false)
		cameraController.FaceDirection(root.CFrame.LookVector)
	end
end

local function cheer()
	if not celebrate then
		return
	end
	celebrate.Text = CHEERS[math.random(1, #CHEERS)]
	celebrate.Visible = true
	celebrate.Rotation = math.random(-8, 8)
	pop(celebrate, 0.2)
	UiVfxController.Burst("PurchaseSuccess", celebrate, { Scale = 34 })
	SfxController.Play("UIEquip", { Group = "Ui" })
	task.delay(1.1, function()
		if celebrate then
			celebrate.Visible = false
		end
	end)
end

local function showCaught(reason: string)
	if caughtFrame then
		local reasonLabel = text(caughtFrame, "Reason")
		if reasonLabel then
			reasonLabel.Text = CAUGHT_REASONS[reason] or "Too loud! Try again."
		end
		caughtFrame.Visible = true
		pop(caughtFrame, 0.4)
		UiVfxController.Shake(caughtFrame)
		task.delay(2.4, function()
			if caughtFrame then
				caughtFrame.Visible = false
			end
		end)
	end
	SfxController.Play("UIDenied", { Group = "Ui" })
end

-- El Ciego de muestra te oyó: se marca en rojo con un "!" un momento
local function watchBlindAlert()
	local area = zone()
	local blind = area and area:FindFirstChild("The Blind")
	if not blind or blind:GetAttribute("AlertWatched") then
		return
	end
	blind:SetAttribute("AlertWatched", true)
	blind:GetAttributeChangedSignal("AlertAt"):Connect(function()
		local highlight = Instance.new("Highlight")
		highlight.FillColor = Color3.fromRGB(255, 40, 40)
		highlight.OutlineColor = Color3.new(1, 1, 1)
		highlight.FillTransparency = 0.4
		highlight.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
		highlight.Parent = blind
		local head = blind:FindFirstChild("Head")
		local mark = Instance.new("BillboardGui")
		mark.Size = UDim2.fromScale(2.5, 2.5)
		mark.StudsOffset = Vector3.new(0, 3, 0)
		mark.AlwaysOnTop = true
		mark.Adornee = if head and head:IsA("BasePart") then head else nil
		local bang = Instance.new("TextLabel")
		bang.BackgroundTransparency = 1
		bang.Size = UDim2.fromScale(1, 1)
		bang.FontFace = Font.new("rbxasset://fonts/families/LuckiestGuy.json")
		bang.Text = "!"
		bang.TextScaled = true
		bang.TextColor3 = Color3.fromRGB(255, 60, 60)
		bang.Parent = mark
		mark.Parent = blind
		task.delay(1.3, function()
			highlight:Destroy()
			mark:Destroy()
		end)
	end)
end

local function showComplete()
	if not complete then
		return
	end
	local reward = text(complete, "Reward")
	if reward then
		reward.Text = "Reward: " .. RewardsConfig.Describe(RewardsConfig.Tutorial.Reward, spinNames)
	end
	complete.Visible = true
	pop(complete, 0.3)
	UiVfxController.Burst("RewardReveal", complete, { Scale = 44 })
	task.delay(0.3, function()
		if complete then
			UiVfxController.Burst("CoinGain", complete, { Scale = 34 })
		end
	end)
	SfxController.Play("Victory", { Group = "Ui" })
end

local continueButton = complete and complete:FindFirstChild("Continue")
if continueButton and continueButton:IsA("GuiButton") then
	UiVfxController.BindButton(continueButton)
	continueButton.Activated:Connect(function()
		if complete then
			complete.Visible = false
		end
	end)
end

local function setActive(value: boolean)
	if active == value then
		return
	end
	active = value
	hud.Visible = value
	if value then
		PanelController.CloseAll()
		GuiVisibilityController.Hide("Tutorial", HIDE_DURING)
		hud.Position = UDim2.fromScale(0.5, -0.3)
		TweenService:Create(hud, TweenInfo.new(0.5, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Position = UDim2.fromScale(0.5, 0.085) }):Play()
	else
		GuiVisibilityController.Show("Tutorial")
		destroyGuide()
		table.clear(collected)
		if stopPulse then
			stopPulse()
			stopPulse = nil
		end
	end
	renderRings()
end

--------------------------------------------------------------------------------
-- Pregunta del primer día
--------------------------------------------------------------------------------
local function start(): boolean
	if busy then
		return false
	end
	busy = true
	local ok, reason = invoke("Start")
	busy = false
	if not ok then
		DataController.Notify("Toast", { Text = reason or "Couldn't start the tutorial", Icon = "IconWarning" })
	end
	return ok
end

local function renderPrompt()
	local reward = text(prompt, "Reward")
	if reward then
		reward.Text = "Reward: " .. RewardsConfig.Describe(RewardsConfig.Tutorial.Reward, spinNames)
	end
end

PanelController.Register("TutorialPrompt", prompt, renderPrompt, function()
	-- La cerró otra pantalla sin que contestara: se le vuelve a preguntar más tarde
	if not answered then
		asked = false
	end
end)

local yesButton = prompt:FindFirstChild("Yes")
if yesButton and yesButton:IsA("GuiButton") then
	UiVfxController.BindButton(yesButton)
	yesButton.Activated:Connect(function()
		if start() then
			answered = true
			PanelController.Close("TutorialPrompt")
		end
	end)
end
for _, name in { "No", "Close" } do
	local button = prompt:FindFirstChild(name)
	if button and button:IsA("GuiButton") then
		UiVfxController.BindButton(button, { Sound = name == "No" })
		button.Activated:Connect(function()
			answered = true
			PanelController.Close("TutorialPrompt")
			task.spawn(invoke, "Decline")
		end)
	end
end

local function tryAsk()
	if asked then
		return
	end
	local profile = DataController.Get()
	if not profile.Loaded or player:GetAttribute("InMenu") ~= false then
		return
	end
	if not profile.Rewards or profile.Rewards.Tutorial ~= "" or answered then
		return
	end
	local status = player:GetAttribute("Status")
	if status ~= "lobby" and status ~= "noplay" then
		return -- en plena ronda no: se pregunta al volver al lobby
	end
	asked = true
	task.delay(TutorialConfig.PromptDelay, function()
		local now = player:GetAttribute("Status")
		if not active and not answered and (now == "lobby" or now == "noplay") then
			PanelController.Open("TutorialPrompt")
		else
			asked = false
		end
	end)
end
player:GetAttributeChangedSignal("InMenu"):Connect(tryAsk)
player:GetAttributeChangedSignal("Status"):Connect(tryAsk)
DataController.Changed:Connect(tryAsk)
tryAsk()

--------------------------------------------------------------------------------
-- Avisos del servidor
--------------------------------------------------------------------------------
DataController.On("Tutorial", function(payload: any)
	if type(payload) ~= "table" then
		return
	end
	if payload.Done then
		setActive(false)
		if payload.Completed then
			showComplete()
		end
		return
	end
	if type(payload.Coins) == "number" then
		coins = payload.Coins
	end
	if type(payload.CoinTotal) == "number" then
		coinTotal = payload.CoinTotal
	end
	-- La moneda recogida desaparece solo en tu pantalla
	if type(payload.Coin) == "string" then
		collected[payload.Coin] = true
		local area = zone()
		local coin = area and area:FindFirstChild(payload.Coin, true)
		if coin and coin:IsA("BasePart") then
			coin.Transparency = 1
			UiVfxController.Burst("CoinGain", hud, { Scale = 22 })
		end
		SfxController.Play("CoinPickup", { Group = "Ui" })
	end
	if type(payload.Caught) == "string" then
		showCaught(payload.Caught)
	end
	if type(payload.Step) == "number" then
		local advanced = payload.Step ~= step
		step = payload.Step
		total = if type(payload.Total) == "number" then payload.Total else total
		setActive(true)
		renderHud()
		renderRings()
		watchBlindAlert()
		if advanced and payload.Completed then
			cheer()
			UiVfxController.Pop(hud, 0.08)
		end
	end
	if payload.Started then
		task.spawn(playIntro)
	end
end)

UiVfxController.BindButton(skipButton)
skipButton.Activated:Connect(function()
	if active then
		invoke("Skip")
	end
end)

InputController.Changed:Connect(function()
	if active then
		renderHud()
	end
end)

-- Ajustes > TUTORIAL: repetirlo cuando quieras (desde el lobby)
local settingsGui = playerGui:WaitForChild("SettingsGui", 30)
local replayButton = settingsGui and settingsGui:FindFirstChild("Tutorial", true)
if replayButton and replayButton:IsA("GuiButton") then
	UiVfxController.BindButton(replayButton)
	replayButton.Activated:Connect(function()
		if start() then
			PanelController.CloseAll()
		end
	end)
end
