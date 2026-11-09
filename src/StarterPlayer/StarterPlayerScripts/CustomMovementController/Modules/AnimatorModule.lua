--[[
	AnimatorModule
	Tipo: ModuleScript
	Ruta: StarterPlayer > StarterPlayerScripts > CustomMovementController > Modules > AnimatorModule

	Animaciones de los personajes con el Animator predeterminado de Roblox (sustituye al
	antiguo AnimationController + ProceduralAnimator, que escribían Motor6D.Transform).

	Todas las animaciones son instancias Animation en ReplicatedStorage > Shared > Animations
	(con su AnimationId publicado en el grupo). Las configs (AnimationsConfig, EmotesConfig,
	MovementConfig) las nombran por ruta ("Walk", "Emotes/Griddy", "Default/Idle") o con un
	rbxassetid directo; el formato está en Shared > Modules > AnimationSpec.

	  · Personaje local: locomoción (idle, andar, correr, saltar, caer, escalar, sentarse)
	    a partir del snapshot de MovementController + acciones (dash, slide, golpe recibido,
	    ataques y emotes). Los AnimationTracks del jugador local se replican solos, así que
	    los demás clientes no tienen que animarlo.
	  · NPC con la etiqueta "AnimatedNPC" (muñecos del tutorial): cada cliente los anima
	    localmente estimando su estado con la física replicada.

	Comprobaciones (las mismas que hacía el animador anterior):
	  · Cada valor de animación se valida con AnimationSpec; rutas inexistentes, instancias
	    que no son Animation o IDs vacíos avisan una sola vez y se ignoran.
	  · LoadAnimation va protegido; las animaciones que no descargan (PreloadAsync) o que no
	    cargan en Animation.LoadTimeout segundos se marcan como fallidas y la locomoción usa
	    los Fallbacks configurados.
	  · Atributos del servidor (HitStamp, AttackClip, AttackSpeed, EmoteClip…) se comprueban
	    por tipo antes de usarse; un DashStamp igual a HitStamp/SlideStamp no es un dash.
	  · Tracks Core ajenos en el personaje local (script Animate predeterminado) se detienen
	    si StopForeignCoreTracks = true.
	  · NPC: se reenlazan si StreamingEnabled les quita partes y no se animan más allá de
	    OtherPlayersMaxDistance.

	API (la misma que el AnimationController anterior):
	  Init(movementConfig), BindLocalCharacter(context), UnbindLocalCharacter(),
	  Step(dt, snapshot), PlayLocalDash(dir), PlayLocalSlide(), PlayLocalAttack(clip, speed?),
	  PlayLocalEmote(clip, speed?), StopLocalEmote(), IsLocalEmoting(), SetSuppressed(token, on)
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ContentProvider = game:GetService("ContentProvider")
local CollectionService = game:GetService("CollectionService")

local Modules = script.Parent
local Util = require(Modules:WaitForChild("Util"))
local R6Rig = require(Modules:WaitForChild("R6Rig"))
local AnimationSpec = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Modules"):WaitForChild("AnimationSpec"))
local AnimationsConfig = require(ReplicatedStorage:WaitForChild("Settings"):WaitForChild("AnimationsConfig"))

local AnimatorModule = {}

-- Muñecos/NPC con esta etiqueta se animan igual que los jugadores (sin Player)
local NPC_TAG = "AnimatedNPC"
local GROUND_RAY_LENGTH = 3.6 -- R6: los pies están 3 studs por debajo del HumanoidRootPart

local PRIORITY = {
	Idle = Enum.AnimationPriority.Idle,
	Movement = Enum.AnimationPriority.Movement,
	Tool = Enum.AnimationPriority.Action,
	Action = Enum.AnimationPriority.Action2,
	Emote = Enum.AnimationPriority.Action3,
	Hit = Enum.AnimationPriority.Action4,
}

-- Estado de MovementController → animación de AnimationsConfig.Locomotion
local STATE_TO_LOCOMOTION = {
	Idle = "Idle",
	Walk = "Walk",
	Run = "Run",
	Sprint = "Sprint",
	BackwardWalk = "Walk",
	BackwardRun = "Run",
	StrafeLeft = "Walk",
	StrafeRight = "Walk",
	Jump = "Jump",
	Fall = "Fall",
	Climb = "Climb",
	Swim = "Swim",
	SwimIdle = "Idle",
	Seated = "Sit",
}
local IDLE_PRIORITY = { Idle = true, Sit = true }
-- Animaciones de locomoción cuya velocidad sigue a la del personaje
local SPEED_SCALED = { Walk = true, Run = true, Sprint = true, Climb = true, Swim = true }

local EMOTE_TAG = "Emote"
local EMOTE_FADE = 0.2
local HIT_DURATION = 0.45

local localPlayer = Players.LocalPlayer
local config
local animationRoot: Instance? = nil
local idAnimations: { [string]: Animation } = {} -- animaciones creadas para rbxassetid directos
local failedIds: { [string]: boolean } = {}
local localEntry = nil
local npcEntries: { [Model]: any } = {}
local suppressTokens: { [string]: boolean? } = {}
local dashCounters: { [any]: number } = setmetatable({}, { __mode = "k" }) :: any
local groundParams = RaycastParams.new()
groundParams.FilterType = Enum.RaycastFilterType.Exclude
groundParams.RespectCanCollide = true
groundParams.IgnoreWater = true

--------------------------------------------------------------------------------
-- Resolución de animaciones (con validación)
--------------------------------------------------------------------------------
local function numericId(contentId: string): string
	return string.match(contentId, "%d+") or contentId
end

local function findRoot(): Instance?
	if animationRoot and animationRoot.Parent then
		return animationRoot
	end
	local current: Instance? = ReplicatedStorage
	for _, name in AnimationsConfig.ClipFolder do
		current = current and current:FindFirstChild(name)
	end
	animationRoot = current
	return current
end

local function markFailed(id: string, reason: string)
	local key = numericId(id)
	if failedIds[key] then
		return
	end
	failedIds[key] = true
	Util.Warn(
		("La animación %s no está disponible (%s). Comprueba que existe y que pertenece al dueño de la "
			.. "experiencia (grupo IFD Studios) o a Roblox."):format(key, reason)
	)
end

-- value: ruta ("Emotes/Griddy"), rbxassetid o tabla de AnimationSpec.
-- Devuelve la Animation y el Spec resueltos, o nil si no hay animación válida.
local function resolve(value: any): (Animation?, any)
	local spec = AnimationSpec.Resolve(value)
	if not spec then
		return nil, nil
	end
	local animation: Animation? = nil
	if spec.FromRoblox then
		local id = spec.Id :: string
		animation = idAnimations[id]
		if not animation then
			local created = Instance.new("Animation")
			created.Name = "Id_" .. numericId(id)
			created.AnimationId = id
			idAnimations[id] = created
			animation = created
		end
	else
		local current = findRoot()
		for name in string.gmatch(spec.Path :: string, "[^/]+") do
			current = current and current:FindFirstChild(name)
		end
		if not current or not current:IsA("Animation") then
			Util.WarnOnce(
				"MissingAnim" .. spec.Path,
				("No hay ninguna Animation %q en ReplicatedStorage.%s."):format(spec.Path, table.concat(AnimationsConfig.ClipFolder, "."))
			)
			return nil, nil
		end
		animation = current :: Animation
	end
	local animationId = (animation :: Animation).AnimationId
	if animationId == "" then
		Util.WarnOnce("EmptyAnim" .. AnimationSpec.Key(value), ("La animación %q no tiene AnimationId."):format(AnimationSpec.Key(value)))
		return nil, nil
	end
	if failedIds[numericId(animationId)] then
		return nil, nil
	end
	return animation, spec
end

-- Descarga por adelantado todas las animaciones de la carpeta; las que fallan se marcan
local function preloadAll()
	local root = findRoot()
	if not root then
		Util.Warn("No existe ReplicatedStorage." .. table.concat(AnimationsConfig.ClipFolder, ".") .. ": no hay animaciones.")
		return
	end
	local list = {}
	for _, item in root:GetDescendants() do
		if item:IsA("Animation") and item.AnimationId ~= "" then
			table.insert(list, item)
		end
	end
	local ok, err = pcall(function()
		ContentProvider:PreloadAsync(list, function(contentId: string, status: Enum.AssetFetchStatus)
			if status ~= Enum.AssetFetchStatus.Success then
				markFailed(contentId, "estado de descarga " .. status.Name)
			end
		end)
	end)
	if not ok then
		Util.Warn("PreloadAsync falló: " .. tostring(err))
	end
end

--------------------------------------------------------------------------------
-- Entradas (un personaje animado)
--------------------------------------------------------------------------------
local function newEntry(character: Model, humanoid: Humanoid, animator: Animator, root: BasePart)
	return {
		Character = character,
		Humanoid = humanoid,
		Animator = animator,
		Root = root,
		Tracks = {} :: { [Animation]: AnimationTrack },
		Own = setmetatable({}, { __mode = "k" }) :: any,
		Tagged = {} :: { [string]: AnimationTrack },
		Locomotion = nil :: AnimationTrack?,
		LocomotionName = nil :: string?,
		LocomotionStarted = 0,
		JumpFinished = false,
		ToolTrack = nil :: AnimationTrack?,
		HitUntil = 0,
		Maid = Util.Maid.new(),
	}
end

local function loadTrack(entry, animation: Animation): AnimationTrack?
	local cached = entry.Tracks[animation]
	if cached then
		return cached
	end
	local ok, track = pcall(function()
		return entry.Animator:LoadAnimation(animation)
	end)
	if not ok or not track then
		Util.WarnOnce("LoadAnim" .. animation.AnimationId, ("No se pudo cargar la animación %s (%s): %s"):format(
			animation.Name, animation.AnimationId, tostring(track)))
		return nil
	end
	entry.Tracks[animation] = track
	entry.Own[track] = true
	return track
end

local function destroyEntry(entry)
	entry.Maid:Clean()
	for _, track in entry.Tracks do
		track:Stop(0)
		track:Destroy()
	end
	table.clear(entry.Tracks)
	table.clear(entry.Tagged)
	entry.Locomotion = nil
	entry.ToolTrack = nil
end

-- Reproduce una animación de acción. options: Speed, FadeIn, FadeOut, Looped, Tag, Kind
-- ("Action" | "Emote" | "Hit"). Con Tag, la anterior del mismo Tag se detiene.
local function playSpec(entry, value: any, options)
	local animation, spec = resolve(value)
	if not animation then
		return
	end
	local track = loadTrack(entry, animation)
	if not track then
		return
	end
	local speed = (options.Speed or 1) * (spec.Speed or 1)
	track.Priority = spec.Priority or PRIORITY[options.Kind or "Action"] or PRIORITY.Action
	track.Looped = if spec.Looped ~= nil then spec.Looped else options.Looped == true
	track:Play(spec.FadeIn or options.FadeIn or 0.1, 1, speed)
	if options.Tag then
		local previous = entry.Tagged[options.Tag]
		if previous and previous ~= track then
			previous:Stop(spec.FadeOut or options.FadeOut or 0.2)
		end
		entry.Tagged[options.Tag] = track
	end
end

local function stopTag(entry, tag: string, fade: number)
	local track = entry.Tagged[tag]
	if track then
		entry.Tagged[tag] = nil
		track:Stop(fade)
	end
end

local function tagPlaying(entry, tag: string): boolean
	local track = entry.Tagged[tag]
	return track ~= nil and track.IsPlaying
end

--------------------------------------------------------------------------------
-- Locomoción
--------------------------------------------------------------------------------
local function locomotionTrack(entry, name: string): AnimationTrack?
	local animation = resolve(AnimationsConfig.Locomotion[name])
	if animation then
		return loadTrack(entry, animation)
	end
	-- Sin animación propia (o fallida): primera de la lista de Fallbacks que funcione
	for _, fallback in config.Animation.Fallbacks[name] or {} do
		local other = resolve(AnimationsConfig.Locomotion[fallback])
		if other then
			return loadTrack(entry, other)
		end
	end
	return nil
end

local function stopLocomotion(entry, fade: number)
	if entry.Locomotion then
		entry.Locomotion:Stop(fade)
	end
	entry.Locomotion = nil
	entry.LocomotionName = nil
end

-- name: clave de AnimationsConfig.Locomotion; speed: velocidad real (studs/s) para escalar
local function driveLocomotion(entry, name: string?, speed: number)
	local cfg = config.Animation
	if name == "Jump" and entry.LocomotionName == "Jump" and entry.Locomotion and not entry.Locomotion.IsPlaying then
		entry.JumpFinished = true
	elseif name ~= "Jump" then
		entry.JumpFinished = false
	end
	if name == "Jump" and entry.JumpFinished then
		name = "Fall" -- el salto no es cíclico: al terminar pasa a la caída
	end

	local track = if name then locomotionTrack(entry, name) else nil
	if track ~= entry.Locomotion then
		if entry.Locomotion then
			entry.Locomotion:Stop(cfg.FadeTime)
		end
		if track then
			track.Priority = if IDLE_PRIORITY[name :: string] then PRIORITY.Idle else PRIORITY.Movement
			track.Looped = name ~= "Jump"
			track:Play(cfg.FadeTime)
			entry.LocomotionStarted = os.clock()
		end
		entry.Locomotion = track
	end
	entry.LocomotionName = name
	if not track then
		return
	end

	local playback = 1
	local reference = name and cfg.ReferenceSpeed[name]
	if name and SPEED_SCALED[name] and reference then
		playback = math.clamp(speed / reference, cfg.MinPlaybackSpeed, cfg.MaxPlaybackSpeed)
	end
	if math.abs(track.Speed - playback) > 0.01 then
		track:AdjustSpeed(playback)
	end
	-- Un track que nunca termina de cargar (Length = 0) se considera fallido
	if track.Length <= 0 and os.clock() - entry.LocomotionStarted > cfg.LoadTimeout then
		markFailed(track.Animation and track.Animation.AnimationId or "?", "no cargó en " .. cfg.LoadTimeout .. " s")
		stopLocomotion(entry, 0)
	end
end

-- Brazo al frente mientras se lleva una herramienta (lo hacía el Animate predeterminado)
local function driveTool(entry, holding: boolean)
	if holding then
		if not entry.ToolTrack then
			local animation = resolve(AnimationsConfig.Locomotion.ToolHold)
			local track = animation and loadTrack(entry, animation)
			if track then
				track.Priority = PRIORITY.Tool
				track.Looped = true
				track:Play(0.1)
				entry.ToolTrack = track
			end
		end
	elseif entry.ToolTrack then
		entry.ToolTrack:Stop(0.1)
		entry.ToolTrack = nil
	end
end

--------------------------------------------------------------------------------
-- Acciones
--------------------------------------------------------------------------------
local function playDash(entry, direction: string)
	local animationConfig = config.Dash and config.Dash.Animation
	if not animationConfig then
		return
	end
	local names = animationConfig.Clips[direction] or animationConfig.Clips.Forward
	if not names or #names == 0 then
		return
	end
	-- Si hay varias variantes (p. ej. dos dash frontales) se alternan
	local count = (dashCounters[entry] or 0) + 1
	dashCounters[entry] = count
	stopTag(entry, EMOTE_TAG, 0.1) -- el emote tiene más prioridad: se corta
	playSpec(entry, names[(count - 1) % #names + 1], {
		Speed = animationConfig.Speed,
		FadeIn = animationConfig.FadeIn,
		FadeOut = animationConfig.FadeOut,
		Kind = "Action",
	})
end

local function playEmote(entry, clip: any, speed: number)
	playSpec(entry, clip, {
		Speed = speed,
		FadeIn = EMOTE_FADE,
		FadeOut = EMOTE_FADE,
		Looped = true,
		Tag = EMOTE_TAG,
		Kind = "Emote",
	})
end

local function playAttack(entry, clip: any, speed: number)
	local attack = config.Animation.Attack or {}
	stopTag(entry, EMOTE_TAG, 0.1)
	playSpec(entry, clip, { Speed = speed, FadeIn = attack.FadeIn, FadeOut = attack.FadeOut, Kind = "Action" })
end

-- Reacción a un golpe con empujón (DamageService pone HitStamp): mientras dura, la
-- locomoción no "camina" con la velocidad del empujón
local function playHit(entry)
	entry.HitUntil = os.clock() + HIT_DURATION
	stopTag(entry, EMOTE_TAG, 0.1)
	playSpec(entry, AnimationsConfig.Hit, { FadeIn = 0.04, FadeOut = 0.15, Kind = "Hit" })
end

local function playSlide(entry)
	local slide = config.Slide
	if not slide or not slide.Animation then
		return
	end
	entry.HitUntil = os.clock() + (slide.Duration or 0.6)
	stopTag(entry, EMOTE_TAG, 0.1)
	playSpec(entry, slide.Animation.Clip, {
		Speed = slide.Animation.Speed,
		FadeIn = slide.Animation.FadeIn,
		FadeOut = slide.Animation.FadeOut,
		Kind = "Action",
	})
end

-- Atributos que pone el servidor. isNpc = true añade dash, slide y emotes: el
-- personaje local ya los reproduce al instante desde su propio cliente.
local function listenAttributes(entry, isNpc: boolean)
	local character = entry.Character
	entry.Maid:Give(character:GetAttributeChangedSignal("HitStamp"):Connect(function()
		playHit(entry)
	end))
	entry.Maid:Give(character:GetAttributeChangedSignal("AttackStamp"):Connect(function()
		local clip = character:GetAttribute("AttackClip")
		local speed = character:GetAttribute("AttackSpeed")
		if type(clip) == "string" and clip ~= "" then
			playAttack(entry, clip, if type(speed) == "number" and speed > 0 then speed else 1)
		end
	end))
	if not isNpc then
		-- EmoteService quita EmoteClip si el emote no es válido o se corta en el servidor
		-- (daño, arma, aturdido...): el track local, que es el que se replica, se para
		entry.Maid:Give(character:GetAttributeChangedSignal("EmoteClip"):Connect(function()
			if character:GetAttribute("EmoteClip") == nil then
				stopTag(entry, EMOTE_TAG, EMOTE_FADE)
			end
		end))
		return
	end
	entry.Maid:Give(character:GetAttributeChangedSignal("SlideStamp"):Connect(function()
		playSlide(entry)
	end))
	entry.Maid:Give(character:GetAttributeChangedSignal("DashStamp"):Connect(function()
		local stamp = character:GetAttribute("DashStamp")
		if stamp == character:GetAttribute("HitStamp") or stamp == character:GetAttribute("SlideStamp") then
			return -- empujón de un golpe o slide, no un dash
		end
		local direction = character:GetAttribute("DashDir")
		playDash(entry, if type(direction) == "string" then direction else "Forward")
	end))
	local function syncEmote()
		local clip = character:GetAttribute("EmoteClip")
		local speed = character:GetAttribute("EmoteSpeed")
		if type(clip) == "string" and clip ~= "" then
			playEmote(entry, clip, if type(speed) == "number" and speed > 0 then speed else 1)
		else
			stopTag(entry, EMOTE_TAG, EMOTE_FADE)
		end
	end
	entry.Maid:Give(character:GetAttributeChangedSignal("EmoteStamp"):Connect(syncEmote))
	entry.Maid:Give(character:GetAttributeChangedSignal("EmoteClip"):Connect(syncEmote))
	if character:GetAttribute("EmoteClip") then
		task.defer(syncEmote)
	end
end

--------------------------------------------------------------------------------
-- NPC (AnimatedNPC)
--------------------------------------------------------------------------------
local function removeNpc(model: Model)
	local entry = npcEntries[model]
	if entry then
		npcEntries[model] = nil
		destroyEntry(entry)
	end
end

local function addNpc(model: Model): boolean
	if npcEntries[model] then
		return true
	end
	local rig = R6Rig.TryResolve(model)
	local humanoid = model:FindFirstChildOfClass("Humanoid")
	local root = model:FindFirstChild("HumanoidRootPart")
	if not rig or not humanoid or not root or not root:IsA("BasePart") then
		return false
	end
	local animator = humanoid:FindFirstChildOfClass("Animator")
	if not animator then
		animator = Instance.new("Animator")
		animator.Parent = humanoid
	end
	local entry = newEntry(model, humanoid, animator :: Animator, root)
	entry.Rig = rig
	entry.UngroundedTime = 0
	listenAttributes(entry, true)
	npcEntries[model] = entry
	return true
end

local function trackNpc(model: Instance)
	if not model:IsA("Model") then
		return
	end
	task.spawn(function()
		for _ = 1, 50 do
			if npcEntries[model] or not model.Parent then
				return
			end
			if addNpc(model) then
				return
			end
			task.wait(0.1)
		end
	end)
end

local function stepNpc(entry, dt: number, cameraPosition: Vector3)
	local root = entry.Root
	local model = entry.Character
	if not root.Parent or not model.Parent then
		return
	end
	if not entry.Rig:IsAlive() and entry.Humanoid.Health > 0 then
		-- Partes eliminadas por streaming: se vuelve a enlazar cuando reaparezcan
		removeNpc(model)
		task.defer(trackNpc, model)
		return
	end
	if (root.Position - cameraPosition).Magnitude > config.Animation.OtherPlayersMaxDistance then
		return
	end
	local humanoid = entry.Humanoid
	if humanoid.Health <= 0 then
		stopLocomotion(entry, config.Animation.FadeTime)
		return
	end
	local velocity = root.AssemblyLinearVelocity
	local state = humanoid:GetState()
	local name
	if humanoid.Sit then
		name = "Sit"
	elseif state == Enum.HumanoidStateType.Climbing then
		name = "Climb"
	elseif state == Enum.HumanoidStateType.Swimming then
		name = "Swim"
	else
		local hit = workspace:Raycast(root.Position, Vector3.new(0, -GROUND_RAY_LENGTH, 0), groundParams)
		if hit then
			entry.UngroundedTime = 0
			if hit.Instance:IsA("BasePart") then
				velocity -= hit.Instance:GetVelocityAtPosition(hit.Position)
			end
		else
			entry.UngroundedTime += dt
		end
		local horizontal = Vector3.new(velocity.X, 0, velocity.Z).Magnitude
		if entry.UngroundedTime >= 0.08 then
			name = if velocity.Y > 0 then "Jump" else "Fall"
		elseif os.clock() < entry.HitUntil or horizontal < 0.5 then
			name = "Idle"
		else
			name = if horizontal > config.Animation.ReferenceSpeed.Walk + 1 then "Run" else "Walk"
		end
	end
	driveLocomotion(entry, name, Vector3.new(velocity.X, 0, velocity.Z).Magnitude)
	driveTool(entry, model:FindFirstChildOfClass("Tool") ~= nil)
end

--------------------------------------------------------------------------------
-- Piernas con arma cuerpo a cuerpo
--------------------------------------------------------------------------------
-- MeleeService desactiva el RootJoint al equipar un arma cuerpo a cuerpo (el tronco lo
-- llevan sus soldaduras). Las animaciones de andar/correr giran el torso a cada zancada y
-- las caderas giran al revés para que las piernas sigan mirando al frente; sin el giro
-- del torso solo queda el de las caderas y las piernas se tuercen hacia los lados. Aquí,
-- después del Animator, cada cadera conserva solo su ángulo hacia delante/atrás.
local HIP_NAMES = { "Right Hip", "Left Hip" }
local legWritten: { [Motor6D]: CFrame } = setmetatable({}, { __mode = "k" }) :: any

local function straightenLegs(character: Model)
	local torso = character:FindFirstChild("Torso")
	local rootJoint = character:FindFirstChild("RootJoint", true)
	if not torso or not rootJoint or not rootJoint:IsA("Motor6D") or rootJoint.Enabled then
		return
	end
	for _, name in HIP_NAMES do
		local hip = torso:FindFirstChild(name)
		if hip and hip:IsA("Motor6D") and hip.Enabled then
			local transform = hip.Transform
			-- Si el Animator no la ha reescrito desde la última corrección, ya está corregida
			if legWritten[hip] ~= transform then
				local hipRotation = hip.C0.Rotation
				-- Hacia dónde apunta la pierna en el espacio del torso (X derecha, Y arriba,
				-- -Z delante). Se queda solo su ángulo hacia delante/atrás (plano YZ): la
				-- pierna sigue la zancada pero sin torcerse ni abrirse hacia los lados
				local down = (hipRotation * transform.Rotation * hipRotation:Inverse()):VectorToWorldSpace(Vector3.new(0, -1, 0))
				local swing = math.atan2(-down.Z, -down.Y)
				local straight = hipRotation:Inverse() * CFrame.Angles(swing, 0, 0) * hipRotation
				local corrected = CFrame.new(transform.Position) * straight
				hip.Transform = corrected
				legWritten[hip] = corrected
			end
		end
	end
end

--------------------------------------------------------------------------------
-- API pública
--------------------------------------------------------------------------------
function AnimatorModule.Init(movementConfig)
	config = movementConfig
	task.spawn(preloadAll)

	local function rebuildGroundFilter()
		local list = {}
		for _, player in Players:GetPlayers() do
			if player.Character then
				table.insert(list, player.Character)
			end
		end
		groundParams.FilterDescendantsInstances = list
	end
	rebuildGroundFilter()
	Players.PlayerAdded:Connect(function(player)
		player.CharacterAdded:Connect(function()
			task.defer(rebuildGroundFilter)
		end)
	end)
	for _, player in Players:GetPlayers() do
		player.CharacterAdded:Connect(function()
			task.defer(rebuildGroundFilter)
		end)
	end
	Players.PlayerRemoving:Connect(function()
		task.defer(rebuildGroundFilter)
	end)

	CollectionService:GetInstanceAddedSignal(NPC_TAG):Connect(trackNpc)
	CollectionService:GetInstanceRemovedSignal(NPC_TAG):Connect(function(model: Instance)
		if model:IsA("Model") then
			removeNpc(model)
		end
	end)
	for _, model in CollectionService:GetTagged(NPC_TAG) do
		trackNpc(model)
	end
end

-- context: { Character, Humanoid, Root, Rig, Animator }
function AnimatorModule.BindLocalCharacter(context)
	AnimatorModule.UnbindLocalCharacter()
	local animator: Animator? = context.Animator
	if not animator or not context.Character or not context.Humanoid or not context.Root then
		Util.Warn("El Humanoid no tiene Animator: el personaje local no tendrá animaciones.")
		return
	end
	local entry = newEntry(context.Character, context.Humanoid, animator, context.Root)
	if config.Animation.StopForeignCoreTracks then
		local function onPlayed(track: AnimationTrack)
			if not entry.Own[track] and track.Priority == Enum.AnimationPriority.Core then
				track:Stop(0)
				Util.WarnOnce(
					"ForeignCoreTrack",
					"Se detuvo una animación Core ajena. ¿Sigue activo el script Animate predeterminado? "
						.. "Coloca el LocalScript 'Animate' vacío en StarterCharacterScripts."
				)
			end
		end
		for _, track in animator:GetPlayingAnimationTracks() do
			onPlayed(track)
		end
		entry.Maid:Give(animator.AnimationPlayed:Connect(onPlayed))
	end
	listenAttributes(entry, false)
	localEntry = entry
end

function AnimatorModule.UnbindLocalCharacter()
	local entry = localEntry
	if entry then
		localEntry = nil
		destroyEntry(entry)
	end
end

function AnimatorModule.Step(dt: number, snapshot)
	local entry = localEntry
	if entry and snapshot then
		local state = snapshot.LocomotionState
		if state == "Dead" then
			stopLocomotion(entry, config.Animation.FadeTime)
			driveTool(entry, false)
		elseif next(suppressTokens) then
			-- Una cinemática anima al personaje con su propio sistema
			stopLocomotion(entry, config.Animation.FadeTime)
		else
			local name = STATE_TO_LOCOMOTION[state] or "Idle"
			if os.clock() < entry.HitUntil and (name == "Walk" or name == "Run" or name == "Sprint") then
				name = "Idle" -- empujón o slide: las piernas no caminan con esa velocidad
			end
			local speed = snapshot.Speed or 0
			if name == "Climb" then
				speed = math.abs(snapshot.VerticalVelocity or 0)
			elseif name == "Swim" then
				speed = snapshot.Speed3D or speed
			end
			driveLocomotion(entry, name, speed)
			driveTool(entry, snapshot.HoldingTool == true)
		end
	end

	if next(npcEntries) then
		local camera = workspace.CurrentCamera
		local cameraPosition = if camera then camera.CFrame.Position else Vector3.zero
		for _, npc in npcEntries do
			stepNpc(npc, dt, cameraPosition)
		end
	end

	-- Todos los jugadores: sus tracks se reproducen en cada cliente, así que la
	-- corrección también se hace aquí para los demás
	for _, player in Players:GetPlayers() do
		local character = player.Character
		if character then
			straightenLegs(character)
		end
	end
end

-- Dash del personaje local ("Forward" | "Back" | "Left" | "Right")
function AnimatorModule.PlayLocalDash(direction: string)
	if localEntry then
		playDash(localEntry, if type(direction) == "string" then direction else "Forward")
	end
end

-- Slide del personaje local (AbilitiesClient, tecla C)
function AnimatorModule.PlayLocalSlide()
	if localEntry then
		playSlide(localEntry)
	end
end

-- Ataque del personaje local (ruta en Shared.Animations o rbxassetid)
function AnimatorModule.PlayLocalAttack(clip: any, speed: number?)
	if localEntry then
		playAttack(localEntry, clip, if type(speed) == "number" and speed > 0 then speed else 1)
	end
end

-- Emote del personaje local (EmotesClient): en bucle hasta StopLocalEmote
function AnimatorModule.PlayLocalEmote(clip: any, speed: number?)
	if localEntry then
		playEmote(localEntry, clip, if type(speed) == "number" and speed > 0 then speed else 1)
	end
end

function AnimatorModule.StopLocalEmote()
	if localEntry then
		stopTag(localEntry, EMOTE_TAG, EMOTE_FADE)
	end
end

function AnimatorModule.IsLocalEmoting(): boolean
	return localEntry ~= nil and tagPlaying(localEntry, EMOTE_TAG)
end

-- Suspende la locomoción del personaje local mientras exista algún token
function AnimatorModule.SetSuppressed(token: string, suppressed: boolean)
	suppressTokens[token] = if suppressed then true else nil
end

return AnimatorModule
