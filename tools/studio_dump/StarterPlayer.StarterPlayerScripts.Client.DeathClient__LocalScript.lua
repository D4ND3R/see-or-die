--!strict
--[[
	DeathClient
	Tipo: LocalScript
	Ruta: StarterPlayer > StarterPlayerScripts > Client > DeathClient

	Pantalla de muerte (StarterGui > DeathGui), con el estilo de la pantalla de carga:
	  · Repetición de tus últimos RECORD_TIME segundos: mientras juegas una ronda se graba
	    dónde estaba cada pieza de los personajes cercanos; al morir se clonan (y el mapa
	    de alrededor) dentro de un ViewportFrame y se reproduce en bucle con la cámara
	    girando a tu alrededor.
	  · Por qué moriste (RoundRemote "Death" del servidor: quién, con qué arma o
	    habilidad, si te caíste).
	  · Quita el resto de la interfaz (GuiVisibilityController) y a los 10 s vuelves al
	    lobby (el servidor te da el personaje nuevo).
	  · REVIVE abajo: revivir con Robux (producto "Revive"), una vez por ronda.

	GUI: Background · Title · Reason · Replay (View, Tag, Timeline > Fill)
	     · Bar (Fill, Percent) · Status · Revive (Label, Icon)
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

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

local RECORD_TIME = 5 -- s que se guardan
local RECORD_STEP = 1 / 20 -- una foto cada 0,05 s
local RECORD_RADIUS = 140 -- studs: solo los personajes cercanos
local MAX_CHARACTERS = 10
local SCENE_RADIUS = 70 -- studs de mapa que se copian alrededor de donde moriste
local MAX_SCENE_PARTS = 350
local HOLD_TIME = 0.8 -- pausa al final de la repetición antes de repetirla
local WIPE_COVER_TIME = 0.45 -- lo que tarda la cortina de la cinemática en tapar la pantalla
local ORBIT_DISTANCE = 15
local ORBIT_HEIGHT = 6
local ORBIT_SPEED = 0.35 -- radianes por segundo

type Pose = { [string]: CFrame }
type Snapshot = { Time: number, Poses: { [Model]: Pose } }

local title = gui:WaitForChild("Title") :: TextLabel
local reason = gui:WaitForChild("Reason") :: TextLabel
local replay = gui:WaitForChild("Replay") :: Frame
local view = replay:WaitForChild("View") :: ViewportFrame
local timelineFill = replay:WaitForChild("Timeline"):WaitForChild("Fill") :: Frame
local bar = gui:WaitForChild("Bar") :: Frame
local barFill = bar:WaitForChild("Fill") :: Frame
local barText = bar:WaitForChild("Percent") :: TextLabel
local status = gui:WaitForChild("Status") :: TextLabel
local reviveButton = gui:WaitForChild("Revive") :: GuiButton

local frames: { Snapshot } = {}
local recordClock = 0
local showing = false
local showToken = 0
local renderConnection: RBXScriptConnection? = nil
local reviveBusy = false

gui.Enabled = false

--------------------------------------------------------------------------------
-- Grabación
--------------------------------------------------------------------------------
local function partKey(part: BasePart): string
	local parent = part.Parent
	if parent and parent:IsA("Accessory") then
		return parent.Name .. "/" .. part.Name
	end
	return part.Name
end

local function recording(): boolean
	return player:GetAttribute("Status") == "game" and workspace:GetAttribute("RoundStatus") == "ingame"
end

local function capture(now: number)
	local myCharacter = player.Character
	local myRoot = myCharacter and myCharacter:FindFirstChild("HumanoidRootPart")
	if not myRoot or not myRoot:IsA("BasePart") then
		return
	end
	local poses: { [Model]: Pose } = {}
	local count = 0
	for _, other in Players:GetPlayers() do
		local character = other.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if not character or not root or not root:IsA("BasePart") then
			continue
		end
		if other ~= player and (root.Position - myRoot.Position).Magnitude > RECORD_RADIUS then
			continue
		end
		if other ~= player and count >= MAX_CHARACTERS then
			continue
		end
		local pose: Pose = {}
		for _, descendant in character:GetDescendants() do
			if descendant:IsA("BasePart") then
				pose[partKey(descendant)] = descendant.CFrame
			end
		end
		poses[character] = pose
		count += 1
	end
	table.insert(frames, { Time = now, Poses = poses })
	-- Solo los últimos RECORD_TIME segundos
	while #frames > 0 and now - frames[1].Time > RECORD_TIME do
		table.remove(frames, 1)
	end
end

RunService.Heartbeat:Connect(function()
	if showing or not recording() then
		return
	end
	local now = os.clock()
	if now - recordClock >= RECORD_STEP then
		recordClock = now
		capture(now)
	end
end)

--------------------------------------------------------------------------------
-- Escena de la repetición
--------------------------------------------------------------------------------
local function clearView()
	for _, child in view:GetChildren() do
		if child:IsA("WorldModel") or child:IsA("Camera") then
			child:Destroy()
		end
	end
end

-- Copia estática de un personaje: sin scripts ni uniones, todas las piezas ancladas
local function cloneCharacter(character: Model): (Model?, { [string]: BasePart })
	local wasArchivable = character.Archivable
	character.Archivable = true
	local ok, copy = pcall(function()
		return character:Clone()
	end)
	character.Archivable = wasArchivable
	local parts: { [string]: BasePart } = {}
	if not ok or not copy then
		return nil, parts
	end
	for _, descendant in copy:GetDescendants() do
		if descendant:IsA("LuaSourceContainer") or descendant:IsA("Sound") or descendant:IsA("JointInstance")
			or descendant:IsA("Constraint") or descendant:IsA("WeldConstraint") or descendant:IsA("BillboardGui")
			or descendant:IsA("ParticleEmitter") or descendant:IsA("Highlight") then
			descendant:Destroy()
		end
	end
	for _, descendant in copy:GetDescendants() do
		if descendant:IsA("BasePart") then
			descendant.Anchored = true
			descendant.CanCollide = false
			parts[partKey(descendant)] = descendant
		elseif descendant:IsA("Humanoid") then
			descendant.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
			descendant.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
		end
	end
	return copy, parts
end

local function copyScene(world: WorldModel, center: Vector3, exclude: { Instance })
	local params = OverlapParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = exclude
	local found = workspace:GetPartBoundsInRadius(center, SCENE_RADIUS, params)
	-- Primero lo grande (suelo, paredes): es lo que da contexto
	table.sort(found, function(a, b)
		return a.Size.Magnitude > b.Size.Magnitude
	end)
	local copied = 0
	for _, part in found do
		if copied >= MAX_SCENE_PARTS then
			break
		end
		if part.Transparency >= 0.95 or not part.Archivable or part:IsA("Terrain") then
			continue
		end
		local ok, copy = pcall(function()
			return part:Clone()
		end)
		if ok and copy then
			for _, child in copy:GetChildren() do
				if not (child:IsA("SpecialMesh") or child:IsA("Decal") or child:IsA("Texture") or child:IsA("SurfaceAppearance")) then
					child:Destroy()
				end
			end
			copy.Anchored = true
			copy.Parent = world
			copied += 1
		end
	end
end

local function lerpPose(a: Pose?, b: Pose?, alpha: number, key: string): CFrame?
	local from = a and a[key]
	local to = b and b[key]
	if from and to then
		return from:Lerp(to, alpha)
	end
	return to or from
end

local function startReplay(snapshots: { Snapshot }, victim: Model?, killerCharacter: Model?)
	clearView()
	if #snapshots < 2 then
		replay.Visible = false
		return
	end
	replay.Visible = true
	local world = Instance.new("WorldModel")
	world.Parent = view
	local camera = Instance.new("Camera")
	camera.FieldOfView = 60
	camera.Parent = view
	view.CurrentCamera = camera

	-- Personajes que salen en la grabación (los que aún existen)
	local actors: { { Source: Model, Parts: { [string]: BasePart } } } = {}
	local seen: { [Model]: boolean } = {}
	local exclude: { Instance } = {}
	for _, snapshot in snapshots do
		for character in snapshot.Poses do
			if not seen[character] then
				seen[character] = true
				table.insert(exclude, character)
				if character.Parent then
					local copy, parts = cloneCharacter(character)
					if copy then
						copy.Parent = world
						table.insert(actors, { Source = character, Parts = parts })
					end
				end
			end
		end
	end
	local last = snapshots[#snapshots]
	local victimPose = victim and last.Poses[victim]
	local focus = if victimPose and victimPose.HumanoidRootPart then victimPose.HumanoidRootPart.Position else nil
	if not focus then
		for _, pose in last.Poses do
			if pose.HumanoidRootPart then
				focus = pose.HumanoidRootPart.Position
				break
			end
		end
	end
	if focus then
		copyScene(world, focus, exclude)
	end

	local startTime = snapshots[1].Time
	local duration = last.Time - startTime
	local clock = 0
	local angle = 0
	local index = 1
	if renderConnection then
		renderConnection:Disconnect()
	end
	renderConnection = RunService.RenderStepped:Connect(function(dt)
		clock += dt
		angle += dt * ORBIT_SPEED
		if clock > duration + HOLD_TIME then
			clock = 0
			index = 1
		end
		local t = math.min(clock, duration)
		timelineFill.Size = UDim2.fromScale(t / math.max(duration, 0.01), 1)
		while index < #snapshots - 1 and snapshots[index + 1].Time - startTime < t do
			index += 1
		end
		local a, b = snapshots[index], snapshots[math.min(index + 1, #snapshots)]
		local span = b.Time - a.Time
		local alpha = if span > 0 then math.clamp((t - (a.Time - startTime)) / span, 0, 1) else 1
		for _, actor in actors do
			local poseA, poseB = a.Poses[actor.Source], b.Poses[actor.Source]
			for key, part in actor.Parts do
				local cframe = lerpPose(poseA, poseB, alpha, key)
				if cframe then
					part.CFrame = cframe
				end
			end
		end
		-- La cámara gira alrededor de ti (y al final se acerca a quien te eliminó)
		local victimA = victim and lerpPose(a.Poses[victim], b.Poses[victim], alpha, "HumanoidRootPart")
		local target = if victimA then victimA.Position else (focus or Vector3.zero)
		if killerCharacter and clock > duration * 0.75 then
			local killerCf = lerpPose(a.Poses[killerCharacter], b.Poses[killerCharacter], alpha, "HumanoidRootPart")
			if killerCf then
				target = target:Lerp(killerCf.Position, 0.35)
			end
		end
		local offset = Vector3.new(math.cos(angle) * ORBIT_DISTANCE, ORBIT_HEIGHT, math.sin(angle) * ORBIT_DISTANCE)
		camera.CFrame = CFrame.lookAt(target + offset, target + Vector3.new(0, 1.5, 0))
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
	showToken += 1
	if renderConnection then
		renderConnection:Disconnect()
		renderConnection = nil
	end
	clearView()
	gui.Enabled = false
	GuiVisibilityController.Show("Death")
	table.clear(frames)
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
	local snapshots = table.clone(frames)
	local killerPlayer = if type(info.Killer) == "number" then Players:GetPlayerByUserId(info.Killer) else nil
	local killerCharacter = killerPlayer and killerPlayer.Character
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
	startReplay(snapshots, player.Character, killerCharacter)

	local started = os.clock()
	task.spawn(function()
		while showing and token == showToken do
			local left = math.max(0, duration - (os.clock() - started))
			barFill.Size = UDim2.fromScale(left / duration, 1)
			barText.Text = tostring(math.ceil(left))
			status.Text = ("Back to the lobby in %d s"):format(math.ceil(left))
			if left <= 0 then
				break
			end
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
		-- ganadores en vez de la repetición
		if workspace:GetAttribute("RoundStatus") == "ingame" then
			showScreen(payload)
		end
	elseif kind == "Cutscene" then
		-- Alguien ganó: la repetición se corta justo cuando la cortina de la cinemática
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
	task.delay(3, function()
		reviveBusy = false
	end)
end)

-- Si la ronda termina mientras miras la repetición y no te llega la cinemática (p. ej.
-- abandonaste la partida), se cierra igualmente un poco después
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

-- Con el personaje nuevo en el lobby ya no hace falta la pantalla
player.CharacterAdded:Connect(function()
	if showing then
		task.delay(0.3, hideScreen)
	end
end)
