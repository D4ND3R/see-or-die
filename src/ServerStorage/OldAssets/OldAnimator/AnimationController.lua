--[[
	AnimationController
	Tipo: ModuleScript
	Ruta: StarterPlayer > StarterPlayerScripts > CustomMovementController > Modules > AnimationController

	Gestiona las animaciones de:
	  · El personaje local: a partir del snapshot exacto de MovementController.
	      - Mode "Procedural": ProceduralAnimator escribe la pose (Motor6D.Transform).
	      - Mode "Asset": AssetPlayer reproduce AnimationTracks (se replican solos).
	      - En ambos modos: inclinación dinámica en C0 (si Lean.Enabled).
	  · Los demás jugadores R6 (si AnimateOtherPlayers): Transform y C0 no se replican,
	    así que cada cliente los anima localmente estimando su estado con la física
	    replicada (velocidad, raycast al suelo, Humanoid.Sit / GetState()).

	Animador híbrido: cada animación (Settings > AnimationsConfig, EmotesConfig...) puede ser
	un clip (KeyframeSequence, sin publicar) o una animación de Roblox (rbxassetid); el
	formato está en Shared > Modules > AnimationSpec. Las de Roblox van al Animator y la
	pose procedural les cede solo las articulaciones que mueven.

	Acciones superpuestas:
	  · Personaje local: PlayLocalDash / PlayLocalAttack (las llaman DashController y
	    WeaponClient al instante, sin esperar al servidor).
	  · Jugadores remotos: el servidor marca atributos del personaje ("DashStamp"/"DashDir",
	    "AttackStamp"/"AttackClip"/"AttackSpeed") y cada cliente reproduce el clip.

	Convivencia con otras animaciones:
	  · TrackWatcher detecta AnimationTracks ajenos. Si uno con prioridad >=
	    ForeignTrackMinPriority se está reproduciendo, la pose procedural cede las
	    articulaciones de YieldJoints con una transición suave.
	  · En el personaje local, los tracks Core ajenos (los que reproduce el script Animate
	    predeterminado) se detienen si StopForeignCoreTracks = true.
]]

local Players = game:GetService("Players")
local ContentProvider = game:GetService("ContentProvider")

local Modules = script.Parent
local Util = require(Modules:WaitForChild("Util"))
local R6Rig = require(Modules:WaitForChild("R6Rig"))
local ProceduralAnimator = require(Modules:WaitForChild("ProceduralAnimator"))
local ClipLibrary = require(Modules:WaitForChild("ClipLibrary"))
local CollectionService = game:GetService("CollectionService")
-- Muñecos/NPC con esta etiqueta se animan igual que los jugadores (sin Player)
local NPC_TAG = "AnimatedNPC"
local AnimationSpec = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Modules"):WaitForChild("AnimationSpec"))
local AnimationsConfig = require(game:GetService("ReplicatedStorage"):WaitForChild("Settings"):WaitForChild("AnimationsConfig"))

local AnimationController = {}

local GROUND_RAY_LENGTH = 3.6 -- R6: los pies están 3 studs por debajo del centro del HumanoidRootPart
local MODE_BY_STATE = {
	Dead = "Dead",
	Seated = "Sit",
	Climb = "Climb",
	Swim = "Swim",
	SwimIdle = "Swim",
	Jump = "Air",
	Fall = "Air",
}
local LOCOMOTION_STATES = {
	Walk = true,
	Run = true,
	Sprint = true,
	BackwardWalk = true,
	BackwardRun = true,
	StrafeLeft = true,
	StrafeRight = true,
	Swim = true,
	Climb = true,
}
local BACKWARD_STATES = { BackwardWalk = true, BackwardRun = true }

local localPlayer = Players.LocalPlayer
local config
local localEntry = nil
local remoteEntries = {} -- [Model] = entry
local playerMaids = {} -- [Player] = Maid
local suppressTokens: { [string]: boolean? } = {}
local groundParams = RaycastParams.new()
groundParams.FilterType = Enum.RaycastFilterType.Exclude
groundParams.RespectCanCollide = true
groundParams.IgnoreWater = true

local function priorityRank(priority: Enum.AnimationPriority): number
	-- Core es la prioridad más BAJA aunque su Value sea 1000
	if priority == Enum.AnimationPriority.Core then
		return -1
	end
	return priority.Value
end

-- Respaldo por si el estado Swimming de un Humanoid remoto no llega replicado:
-- comprueba si hay agua de Terrain alrededor del HumanoidRootPart.
local WATER_CHECK_INTERVAL = 0.25
local function isInTerrainWater(position: Vector3): boolean
	local corner = position - Vector3.new(2, 2, 2)
	local region = Region3.new(corner, corner + Vector3.new(4, 4, 4)):ExpandToGrid(4)
	local materials, occupancies = workspace.Terrain:ReadVoxels(region, 4)
	local size = materials.Size
	for x = 1, size.X do
		for y = 1, size.Y do
			for z = 1, size.Z do
				if materials[x][y][z] == Enum.Material.Water and occupancies[x][y][z] > 0.3 then
					return true
				end
			end
		end
	end
	return false
end

local function rebuildGroundFilter()
	local list = {}
	for _, player in Players:GetPlayers() do
		if player.Character then
			table.insert(list, player.Character)
		end
	end
	groundParams.FilterDescendantsInstances = list
end

--------------------------------------------------------------------------------
-- TrackWatcher: registra los AnimationTracks ajenos que suenan en un Animator
--------------------------------------------------------------------------------
local TrackWatcher = {}
TrackWatcher.__index = TrackWatcher

function TrackWatcher.new(animator: Animator, ownTracks, onForeignCore: ((AnimationTrack) -> ())?)
	local self = setmetatable({ _tracks = {}, _own = ownTracks, _maid = Util.Maid.new() }, TrackWatcher)
	local function add(track: AnimationTrack)
		if ownTracks[track] or self._tracks[track] then
			return
		end
		if onForeignCore and track.Priority == Enum.AnimationPriority.Core then
			onForeignCore(track)
			return
		end
		self._tracks[track] = true
	end
	for _, track in animator:GetPlayingAnimationTracks() do
		add(track)
	end
	self._maid:Give(animator.AnimationPlayed:Connect(add))
	return self
end

-- Peso máximo de los tracks ajenos con prioridad >= minRank.
function TrackWatcher:GetForeignWeight(minRank: number): number
	local maxWeight = 0
	for track in self._tracks do
		local weight = track.WeightCurrent
		if not track.IsPlaying and weight <= 0.001 then
			self._tracks[track] = nil
		elseif priorityRank(track.Priority) >= minRank then
			maxWeight = math.max(maxWeight, weight)
		end
	end
	return maxWeight
end

function TrackWatcher:Destroy()
	self._maid:Clean()
	table.clear(self._tracks)
end

--------------------------------------------------------------------------------
-- AssetPlayer: reproduce AnimationTracks para el personaje local (Mode = "Asset")
--------------------------------------------------------------------------------
local AssetPlayer = {}
AssetPlayer.__index = AssetPlayer

local function numericId(contentId: string): string
	return string.match(contentId, "%d+") or contentId
end

function AssetPlayer.new(animator: Animator, animationConfig, ownTracks)
	local self = setmetatable({
		_config = animationConfig,
		_byId = {},
		_byState = {},
		_failed = {},
		_current = nil,
		_currentState = nil,
		_jumpFinished = false,
		_playStarted = 0,
		_maid = Util.Maid.new(),
	}, AssetPlayer)

	local toPreload = {}
	for stateName, definition in animationConfig.Assets do
		local id = definition.Id
		if type(id) == "string" and id ~= "" then
			local key = numericId(id)
			local loaded = self._byId[key]
			if not loaded then
				local animation = Instance.new("Animation")
				animation.Name = "CustomMovement_" .. stateName
				animation.AnimationId = id
				self._maid:Give(animation)
				local ok, result = pcall(animator.LoadAnimation, animator, animation)
				if ok and result then
					local track: AnimationTrack = result
					track.Priority = definition.Priority or Enum.AnimationPriority.Movement
					track.Looped = definition.Looped ~= false
					ownTracks[track] = true
					loaded = { Track = track, Key = key }
					self._byId[key] = loaded
					table.insert(toPreload, animation)
				else
					Util.Warn(("No se pudo cargar la animación %s (%s): %s"):format(stateName, id, tostring(result)))
				end
			end
			if loaded then
				self._byState[stateName] = { Track = loaded.Track, Key = loaded.Key, Definition = definition }
			end
		end
	end

	if #toPreload > 0 then
		self._maid:Give(task.spawn(function()
			local ok, err = pcall(function()
				ContentProvider:PreloadAsync(toPreload, function(contentId: string, status: Enum.AssetFetchStatus)
					if status ~= Enum.AssetFetchStatus.Success then
						self:_markFailed(numericId(contentId), "estado de descarga " .. status.Name)
					end
				end)
			end)
			if not ok then
				Util.Warn("PreloadAsync falló: " .. tostring(err))
			end
		end))
	end
	return self
end

function AssetPlayer:_markFailed(key: string, reason: string)
	if self._failed[key] then
		return
	end
	self._failed[key] = true
	Util.Warn(
		("La animación %s no está disponible (%s). Comprueba que el ID es correcto y que la animación "
			.. "pertenece al dueño de la experiencia o a Roblox. Se usará el fallback configurado."):format(key, reason)
	)
end

function AssetPlayer:_usable(stateName: string)
	local entry = self._byState[stateName]
	if entry and not self._failed[entry.Key] then
		return entry
	end
	return nil
end

function AssetPlayer:_resolve(stateName: string)
	local entry = self:_usable(stateName)
	if entry then
		return entry, false
	end
	local fallbacks = self._config.AssetFallbacks[stateName]
	if fallbacks then
		for _, fallbackName in fallbacks do
			local fallback = self:_usable(fallbackName)
			if fallback then
				local reversed = BACKWARD_STATES[stateName] == true
					and not BACKWARD_STATES[fallbackName]
					and self._config.ReverseFallbackForBackward == true
				return fallback, reversed
			end
		end
	end
	return nil, false
end

function AssetPlayer:Update(_dt: number, snapshot)
	local cfg = self._config
	local stateName = snapshot.LocomotionState
	if stateName == "Dead" then
		self:StopAll(cfg.FadeTime)
		return
	end

	-- El salto no es cíclico: al terminar pasa a la animación de caída
	if stateName ~= "Jump" then
		self._jumpFinished = false
	elseif self._currentState == "Jump" and self._current and not self._current.Track.IsPlaying then
		self._jumpFinished = true
	end
	if stateName == "Jump" and self._jumpFinished then
		stateName = "Fall"
	end

	local entry, reversed = self:_resolve(stateName)
	local current = self._current
	local currentTrack = current and current.Track
	local nextTrack = entry and entry.Track
	if currentTrack ~= nextTrack then
		if currentTrack then
			currentTrack:Stop(cfg.FadeTime)
		end
		if nextTrack then
			nextTrack:Play(cfg.FadeTime, 1, 1)
			self._playStarted = os.clock()
		end
	end
	self._current = entry
	self._currentState = stateName

	if entry then
		local track = entry.Track
		local definition = entry.Definition
		local speed = definition.Speed or 1
		if LOCOMOTION_STATES[stateName] and definition.ReferenceSpeed then
			local actual = snapshot.Speed
			if stateName == "Climb" then
				actual = math.abs(snapshot.VerticalVelocity)
				reversed = snapshot.VerticalVelocity < -0.5
			elseif stateName == "Swim" then
				actual = snapshot.Speed3D
			end
			speed *= math.clamp(actual / definition.ReferenceSpeed, cfg.MinPlaybackSpeed, cfg.MaxPlaybackSpeed)
		end
		if reversed then
			speed = -speed
		end
		if math.abs(track.Speed - speed) > 0.01 then
			track:AdjustSpeed(speed)
		end
		-- Un track que nunca termina de cargar (Length = 0) se considera fallido
		if track.Length <= 0 and os.clock() - self._playStarted > cfg.AssetLoadTimeout then
			self:_markFailed(entry.Key, "no cargó en " .. cfg.AssetLoadTimeout .. " s")
		end
	end

	if snapshot.LandImpulse then
		local land = self:_usable("Land")
		if land then
			land.Track:Play(0.05, Util.Lerp(0.4, 1, snapshot.LandImpulse), land.Definition.Speed or 1)
		end
	end
end

function AssetPlayer:StopAll(fadeTime: number)
	for _, loaded in self._byId do
		if loaded.Track.IsPlaying then
			loaded.Track:Stop(fadeTime)
		end
	end
	self._current = nil
	self._currentState = nil
end

function AssetPlayer:Destroy()
	for _, loaded in self._byId do
		loaded.Track:Stop(0)
		loaded.Track:Destroy()
	end
	table.clear(self._byId)
	table.clear(self._byState)
	self._maid:Clean()
end

--------------------------------------------------------------------------------
-- Acciones superpuestas (dash y ataques)
--------------------------------------------------------------------------------
local dashCounters: { [any]: number } = setmetatable({}, { __mode = "k" }) :: any

-- Animador híbrido: cada animación es un clip (KeyframeSequence: lo pone ProceduralAnimator)
-- o una animación de Roblox (AnimationTrack en el Animator: se replica sola y la pose
-- procedural le cede solo las articulaciones que mueve, ver applyYield). El formato está
-- en ReplicatedStorage > Shared > Modules > AnimationSpec.
local ROBLOX_PRIORITY = {
	Locomotion = Enum.AnimationPriority.Action,
	Action = Enum.AnimationPriority.Action2,
	Emote = Enum.AnimationPriority.Action3,
}

local function animatorOf(entry): Animator?
	local humanoid = entry.Rig and entry.Rig.Humanoid
	return humanoid and humanoid:FindFirstChildOfClass("Animator")
end

local function robloxTrack(entry, id: string): AnimationTrack?
	entry.HybridTracks = entry.HybridTracks or {}
	local cached = entry.HybridTracks[id]
	if cached then
		return cached
	end
	local animator = animatorOf(entry)
	if not animator then
		return nil
	end
	local animation = Instance.new("Animation")
	animation.AnimationId = id
	local ok, track = pcall(function()
		return animator:LoadAnimation(animation)
	end)
	if not ok or not track then
		Util.WarnOnce("HybridLoad" .. id, ("No se pudo cargar la animación de Roblox %s."):format(id))
		return nil
	end
	entry.HybridTracks[id] = track
	return track
end

-- options: las de ProceduralAnimator:PlayAction (Speed, FadeIn, FadeOut, Looped, Tag,
-- Mask...) y Kind ("Action", "Emote") para la prioridad de las de Roblox.
local function playSpec(entry, value, options)
	local spec = AnimationSpec.Resolve(value)
	if not spec then
		return
	end
	local speed = (options.Speed or 1) * (spec.Speed or 1)
	if spec.FromRoblox then
		-- Las de Roblox de otros jugadores ya llegan replicadas por su Animator
		if entry.Remote then
			return
		end
		local track = robloxTrack(entry, spec.Id :: string)
		if not track then
			return
		end
		track.Priority = spec.Priority or ROBLOX_PRIORITY[options.Kind or "Action"] or Enum.AnimationPriority.Action2
		track.Looped = if spec.Looped ~= nil then spec.Looped else options.Looped == true
		track:Play(spec.FadeIn or options.FadeIn or 0.1, 1, speed)
		if options.Tag then
			entry.TaggedTracks = entry.TaggedTracks or {}
			local previous = entry.TaggedTracks[options.Tag]
			if previous and previous ~= track then
				previous:Stop(options.FadeOut or 0.2)
			end
			entry.TaggedTracks[options.Tag] = track
		end
		return
	end
	local clipOptions = table.clone(options)
	clipOptions.Kind = nil
	clipOptions.Clips = nil
	clipOptions.Speed = speed
	if spec.Looped ~= nil then
		clipOptions.Looped = spec.Looped
	end
	entry.Procedural:PlayAction(ClipLibrary.Get(spec.Path), clipOptions)
end

local function stopTag(entry, tag: string, fade: number)
	entry.Procedural:StopAction(fade, tag)
	local track = entry.TaggedTracks and entry.TaggedTracks[tag]
	if track then
		entry.TaggedTracks[tag] = nil
		track:Stop(fade)
	end
end

local function tagPlaying(entry, tag: string): boolean
	if entry.Procedural:GetActionTag() == tag then
		return true
	end
	local track = entry.TaggedTracks and entry.TaggedTracks[tag]
	return track ~= nil and track.IsPlaying
end

local function stopHybridTracks(entry)
	for _, track in entry.HybridTracks or {} do
		track:Stop(0)
		track:Destroy()
	end
	entry.HybridTracks = nil
	entry.TaggedTracks = nil
end

-- Andar y correr con animaciones de Roblox (solo el personaje local: las suyas se
-- replican). Con clips no hace nada: los mezcla ProceduralAnimator con los pasos.
local function updateHybridLocomotion(entry, snapshot)
	local clips = config.Animation.Clips
	if not clips then
		return
	end
	local walkSpec = AnimationSpec.Resolve(clips.Walk and clips.Walk.Name)
	local runSpec = AnimationSpec.Resolve(clips.Run and clips.Run.Name)
	local walkRoblox = walkSpec ~= nil and walkSpec.FromRoblox
	local runRoblox = runSpec ~= nil and runSpec.FromRoblox
	if not walkRoblox and not runRoblox then
		return
	end
	local velocity = snapshot.Velocity or Vector3.zero
	local speed = Vector3.new(velocity.X, 0, velocity.Z).Magnitude
	local grounded = (MODE_BY_STATE[snapshot.State] or "Ground") == "Ground"
	local state = snapshot.State
	local running = state == "Run" or state == "Sprint" or state == "BackwardRun"
	local moving = grounded and speed > 0.5
	local function drive(spec, active: boolean, reference: number)
		if not spec or not spec.FromRoblox then
			return
		end
		local track = robloxTrack(entry, spec.Id)
		if not track then
			return
		end
		if active then
			if not track.IsPlaying then
				track.Priority = spec.Priority or ROBLOX_PRIORITY.Locomotion
				track.Looped = true
				track:Play(0.2)
			end
			track:AdjustSpeed(math.clamp(speed / reference, 0.5, 2) * (spec.Speed or 1))
		elseif track.IsPlaying then
			track:Stop(0.2)
		end
	end
	drive(walkSpec, moving and not (running and runRoblox), 16)
	drive(runSpec, moving and running, 24)
end

local function playDash(entry, direction: string)
	local dash = config.Dash
	local animationConfig = dash and dash.Animation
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
	local options = table.clone(animationConfig)
	options.Kind = "Action"
	playSpec(entry, names[(count - 1) % #names + 1], options)
end

-- Emote en bucle (clips en Shared > Animations > Emotes, o animaciones de Roblox)
local EMOTE_TAG = "Emote"
local EMOTE_FADE = 0.2

local function playEmote(entry, clip: any, speed: number)
	playSpec(entry, clip, {
		Speed = speed,
		FadeIn = EMOTE_FADE,
		FadeOut = EMOTE_FADE,
		Mask = "Full",
		Looped = true,
		Tag = EMOTE_TAG,
		Kind = "Emote",
	})
end

local function stopEmote(entry)
	stopTag(entry, EMOTE_TAG, EMOTE_FADE)
end

local function playAttack(entry, clip: any, speed: number)
	local actions = config.Animation.Actions
	local attack = actions and actions.Attack or {}
	playSpec(entry, clip, {
		Speed = speed,
		FadeIn = attack.FadeIn,
		FadeOut = attack.FadeOut,
		RootTranslationScale = attack.RootTranslationScale,
		Mask = attack.Mask,
		Kind = "Action",
	})
end

-- Reacción al recibir un golpe (DamageService.Knockback pone HitStamp): clip de cuerpo
-- entero y, mientras dura, las piernas no "caminan" con la velocidad del empujón
local HIT_DURATION = 0.45

local function playHit(entry)
	entry.HitUntil = os.clock() + HIT_DURATION
	stopTag(entry, EMOTE_TAG, 0.1)
	playSpec(entry, AnimationsConfig.Hit, {
		FadeIn = 0.04,
		FadeOut = 0.15,
		Mask = "Full",
		RootTranslationScale = 0,
		Kind = "Action",
	})
end

-- Slide: el clip de cuerpo entero; las piernas no "caminan" mientras dura
local function playSlide(entry)
	local slide = config.Slide
	if not slide or not slide.Animation then
		return
	end
	entry.HitUntil = os.clock() + (slide.Duration or 0.6)
	stopTag(entry, EMOTE_TAG, 0.1)
	local options = table.clone(slide.Animation)
	options.Clip = nil
	options.Kind = "Action"
	playSpec(entry, slide.Animation.Clip, options)
end

local function hitVelocity(entry, velocity: Vector3?): Vector3?
	if entry.HitUntil and os.clock() < entry.HitUntil then
		return Vector3.zero
	end
	return velocity
end

--------------------------------------------------------------------------------
-- Cesión de articulaciones
--------------------------------------------------------------------------------
-- Mientras suena un AnimationTrack ajeno (p. ej. el idle del RPG) solo se le ceden las
-- articulaciones que de verdad mueve: las que no toca (las piernas de una animación de
-- brazos) siguen con la pose procedural en vez de quedarse congeladas. Una articulación
-- se cede en cuanto el Animator la cambia y sigue cedida hasta que acaba el track.
local function applyYield(entry)
	local animationConfig = config.Animation
	local yielding = false
	if animationConfig.YieldToForeignTracks and entry.Watcher then
		yielding = entry.Watcher:GetForeignWeight(priorityRank(animationConfig.ForeignTrackMinPriority)) > 0.05
	end
	local rig = entry.Procedural.Rig
	if yielding then
		entry.Yielding = true
		entry.TouchedJoints = entry.TouchedJoints or {}
		for _, jointName in animationConfig.YieldJoints do
			if not entry.TouchedJoints[jointName] and rig and rig.Joints[jointName] and rig:WasOverwritten(jointName) then
				entry.TouchedJoints[jointName] = true
				entry.Procedural:SetJointYield(jointName, true)
			end
		end
	elseif entry.Yielding then
		entry.Yielding = false
		entry.TouchedJoints = nil
		for _, jointName in animationConfig.YieldJoints do
			entry.Procedural:SetJointYield(jointName, false)
		end
	end
end

--------------------------------------------------------------------------------
-- Jugadores remotos
--------------------------------------------------------------------------------
local armRemote

local function removeRemote(character: Model)
	local entry = remoteEntries[character]
	if not entry then
		return
	end
	remoteEntries[character] = nil
	entry.Maid:Clean()
	entry.Procedural:Destroy()
	if entry.Watcher then
		entry.Watcher:Destroy()
	end
end

local function attachWatcher(entry)
	local animator = entry.Rig.Humanoid:FindFirstChildOfClass("Animator")
	if animator then
		entry.Watcher = TrackWatcher.new(animator, {}, nil)
	end
end

local function addRemote(player: Player?, rig)
	local character = rig.Character
	if remoteEntries[character] then
		return
	end
	local procedural = config.Animation.Mode == "Procedural"
	if not procedural and not config.Animation.Lean.Enabled then
		return -- en modo Asset sin inclinación no hay nada que hacer localmente
	end
	local entry = {
		Player = player,
		Remote = true, -- sus animaciones de Roblox llegan replicadas: no se reproducen aquí
		Rig = rig,
		Procedural = ProceduralAnimator.new(rig, config, { DrivePose = procedural, DriveLean = true }),
		Watcher = nil,
		Yielding = false,
		Maid = Util.Maid.new(),
		Dead = false,
		Grounded = true,
		UngroundedTime = 0,
		AirTime = 0,
		MinVerticalVelocity = 0,
		NextAnimatorCheck = 0,
		InWater = false,
		NextWaterCheck = 0,
	}
	attachWatcher(entry)
	entry.Maid:Give(rig.Humanoid.Died:Connect(function()
		entry.Dead = true
	end))
	-- Dash y ataques de otros jugadores: el servidor los marca con atributos del personaje
	entry.Maid:Give(character:GetAttributeChangedSignal("HitStamp"):Connect(function()
		playHit(entry)
	end))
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
	-- Emotes de otros jugadores (EmoteService pone EmoteClip/EmoteSpeed en su personaje)
	local function syncEmote()
		local clipName = character:GetAttribute("EmoteClip")
		local speed = character:GetAttribute("EmoteSpeed")
		if type(clipName) == "string" and clipName ~= "" then
			playEmote(entry, clipName, if type(speed) == "number" then speed else 1)
		else
			stopEmote(entry)
		end
	end
	entry.Maid:Give(character:GetAttributeChangedSignal("EmoteStamp"):Connect(syncEmote))
	entry.Maid:Give(character:GetAttributeChangedSignal("EmoteClip"):Connect(syncEmote))
	if character:GetAttribute("EmoteClip") then
		task.defer(syncEmote)
	end
	entry.Maid:Give(character:GetAttributeChangedSignal("AttackStamp"):Connect(function()
		local clipName = character:GetAttribute("AttackClip")
		local speed = character:GetAttribute("AttackSpeed")
		if type(clipName) == "string" then
			playAttack(entry, clipName, if type(speed) == "number" then speed else 1)
		end
	end))
	remoteEntries[character] = entry
end

-- Enlaza el personaje en cuanto esté completo (también tras volver de StreamingEnabled).
function armRemote(player: Player, character: Model)
	local maid = playerMaids[player]
	if not maid then
		return
	end
	local function attempt(): boolean
		if remoteEntries[character] or character.Parent == nil or player.Character ~= character then
			return true
		end
		local rig = R6Rig.TryResolve(character)
		if rig then
			addRemote(player, rig)
			return true
		end
		local humanoid = character:FindFirstChildOfClass("Humanoid")
		return humanoid ~= nil and humanoid.RigType ~= Enum.HumanoidRigType.R6
	end
	if attempt() then
		return
	end
	local pending = false
	local connection
	connection = character.DescendantAdded:Connect(function()
		if pending then
			return
		end
		pending = true
		task.defer(function()
			pending = false
			if attempt() and connection then
				connection:Disconnect()
			end
		end)
	end)
	maid:Give(connection)
end

local function stepRemote(entry, dt: number, cameraPosition: Vector3)
	local rig = entry.Rig
	local root = rig.Root
	local character = rig.Character
	if not root or not root.Parent or not character.Parent then
		return
	end
	if not entry.Dead and not rig:IsAlive() then
		-- Partes eliminadas por streaming: se vuelve a enlazar cuando reaparezcan.
		-- Diferido para no insertar en remoteEntries mientras se recorre.
		removeRemote(character)
		if entry.Player then
			task.defer(armRemote, entry.Player, character)
		end
		return
	end
	if (root.Position - cameraPosition).Magnitude > config.Animation.OtherPlayersMaxDistance then
		return
	end

	if not entry.Watcher and os.clock() >= entry.NextAnimatorCheck then
		entry.NextAnimatorCheck = os.clock() + 1
		attachWatcher(entry)
	end
	applyYield(entry)

	local humanoid = rig.Humanoid
	local velocity = root.AssemblyLinearVelocity
	local landImpulse = nil
	local mode
	if entry.Dead or humanoid.Health <= 0 then
		mode = "Dead"
	elseif humanoid.Sit then
		mode = "Sit"
	else
		local state = humanoid:GetState()
		-- Solo se consulta el Terrain si el personaje lleva un rato sin suelo
		if entry.UngroundedTime > 0.3 and os.clock() >= entry.NextWaterCheck then
			entry.NextWaterCheck = os.clock() + WATER_CHECK_INTERVAL
			entry.InWater = isInTerrainWater(root.Position)
		elseif entry.UngroundedTime == 0 then
			entry.InWater = false
		end
		if state == Enum.HumanoidStateType.Swimming or entry.InWater then
			mode = "Swim"
		elseif state == Enum.HumanoidStateType.Climbing then
			mode = "Climb"
		else
			local result = workspace:Raycast(root.Position, Vector3.new(0, -GROUND_RAY_LENGTH, 0), groundParams)
			if result then
				entry.UngroundedTime = 0
				local floor = result.Instance
				if floor:IsA("BasePart") then
					velocity -= floor:GetVelocityAtPosition(result.Position)
				end
			else
				entry.UngroundedTime += dt
			end
			local grounded = entry.UngroundedTime < 0.08
			if grounded then
				local landing = config.Movement.Landing
				if not entry.Grounded and entry.AirTime >= landing.MinAirTime then
					landImpulse = Util.LandingIntensity(-entry.MinVerticalVelocity, landing)
				end
				entry.AirTime = 0
				entry.MinVerticalVelocity = 0
				mode = "Ground"
			else
				entry.AirTime += dt
				entry.MinVerticalVelocity = math.min(entry.MinVerticalVelocity, velocity.Y)
				mode = "Air"
			end
			entry.Grounded = grounded
		end
	end

	entry.Procedural:Step(dt, {
		Mode = mode,
		Velocity = hitVelocity(entry, velocity),
		RootCFrame = root.CFrame,
		LandImpulse = landImpulse,
		HoldingTool = character:FindFirstChildOfClass("Tool") ~= nil,
	})
end

local function untrackPlayer(player: Player)
	local maid = playerMaids[player]
	if maid then
		playerMaids[player] = nil
		maid:Clean()
	end
	for character, entry in remoteEntries do
		if entry.Player == player then
			removeRemote(character)
		end
	end
	task.defer(rebuildGroundFilter)
end

local function trackPlayer(player: Player)
	if player == localPlayer or playerMaids[player] then
		return
	end
	local maid = Util.Maid.new()
	playerMaids[player] = maid
	local function onCharacterAdded(character: Model)
		for existing, entry in remoteEntries do
			if entry.Player == player and existing ~= character then
				removeRemote(existing)
			end
		end
		task.defer(rebuildGroundFilter)
		armRemote(player, character)
	end
	maid:Give(player.CharacterAdded:Connect(onCharacterAdded))
	maid:Give(player.CharacterRemoving:Connect(function(character)
		removeRemote(character)
		task.defer(rebuildGroundFilter)
	end))
	if player.Character then
		onCharacterAdded(player.Character)
	end
end

--------------------------------------------------------------------------------
-- API pública
--------------------------------------------------------------------------------
function AnimationController.Init(movementConfig)
	config = movementConfig
	local mode = config.Animation.Mode
	if mode ~= "Procedural" and mode ~= "Asset" then
		Util.Warn(('Animation.Mode "%s" no es válido; se usa "Procedural".'):format(tostring(mode)))
		config.Animation.Mode = "Procedural"
	end
	ClipLibrary.Init(config)
	rebuildGroundFilter()
	localPlayer.CharacterAdded:Connect(function()
		task.defer(rebuildGroundFilter)
	end)
	if config.Animation.AnimateOtherPlayers then
		for _, player in Players:GetPlayers() do
			trackPlayer(player)
		end
		Players.PlayerAdded:Connect(trackPlayer)
	end
	Players.PlayerRemoving:Connect(untrackPlayer)

	-- NPC (muñecos del tutorial...): mismas animaciones que los jugadores
	local function trackNpc(model: Instance)
		if not model:IsA("Model") then
			return
		end
		task.spawn(function()
			for _ = 1, 50 do
				if remoteEntries[model] or not model.Parent then
					return
				end
				local rig = R6Rig.TryResolve(model)
				if rig then
					addRemote(nil, rig)
					return
				end
				task.wait(0.1)
			end
		end)
	end
	CollectionService:GetInstanceAddedSignal(NPC_TAG):Connect(trackNpc)
	CollectionService:GetInstanceRemovedSignal(NPC_TAG):Connect(function(model: Instance)
		if model:IsA("Model") then
			removeRemote(model)
		end
	end)
	for _, model in CollectionService:GetTagged(NPC_TAG) do
		trackNpc(model)
	end
end

-- context: { Character, Humanoid, Root, Rig, Animator }
function AnimationController.BindLocalCharacter(context)
	AnimationController.UnbindLocalCharacter()
	local rig = context.Rig
	if not rig then
		return
	end
	local mode = config.Animation.Mode
	local entry = {
		Rig = rig,
		Procedural = ProceduralAnimator.new(rig, config, { DrivePose = mode == "Procedural", DriveLean = true }),
		Assets = nil,
		Watcher = nil,
		Yielding = false,
		OwnTracks = setmetatable({}, { __mode = "k" }),
	}
	local animator: Animator? = context.Animator
	if mode == "Asset" then
		if animator then
			entry.Assets = AssetPlayer.new(animator, config.Animation, entry.OwnTracks)
		else
			Util.Warn("El Humanoid no tiene Animator: el modo Asset no puede reproducir animaciones.")
		end
	end
	if animator then
		local onForeignCore = nil
		if config.Animation.StopForeignCoreTracks then
			onForeignCore = function(track: AnimationTrack)
				track:Stop(0)
				Util.WarnOnce(
					"ForeignCoreTrack",
					"Se detuvo una animación Core ajena al controlador. ¿Sigue activo el script Animate "
						.. "predeterminado? Coloca el LocalScript 'Animate' vacío en StarterCharacterScripts."
				)
			end
		end
		entry.Watcher = TrackWatcher.new(animator, entry.OwnTracks, onForeignCore)
	end
	local character = context.Character
	if character then
		entry.HitConnection = character:GetAttributeChangedSignal("HitStamp"):Connect(function()
			if localEntry == entry then
				playHit(entry)
			end
		end)
	end
	localEntry = entry
end

function AnimationController.UnbindLocalCharacter()
	local entry = localEntry
	if not entry then
		return
	end
	localEntry = nil
	if entry.HitConnection then
		entry.HitConnection:Disconnect()
	end
	if entry.Assets then
		entry.Assets:Destroy()
	end
	if entry.Watcher then
		entry.Watcher:Destroy()
	end
	stopHybridTracks(entry)
	entry.Procedural:Destroy()
end

function AnimationController.Step(dt: number, snapshot)
	local entry = localEntry
	if entry and snapshot then
		applyYield(entry)
		entry.Procedural:SetSuppressed(next(suppressTokens) ~= nil)
		if entry.HitUntil and os.clock() < entry.HitUntil then
			snapshot = table.clone(snapshot)
			snapshot.Velocity = Vector3.zero
		end
		if entry.Assets then
			entry.Assets:Update(dt, snapshot)
		end
		local root = entry.Rig.Root
		if root then
			entry.Procedural:Step(dt, {
				Mode = MODE_BY_STATE[snapshot.State] or "Ground",
				Velocity = snapshot.Velocity,
				RootCFrame = root.CFrame,
				LandImpulse = snapshot.LandImpulse,
				HoldingTool = snapshot.HoldingTool,
			})
		end
		updateHybridLocomotion(entry, snapshot)
	end

	if next(remoteEntries) then
		local camera = workspace.CurrentCamera
		local cameraPosition = if camera then camera.CFrame.Position else Vector3.zero
		for _, remote in remoteEntries do
			stepRemote(remote, dt, cameraPosition)
		end
	end
end

-- Dash del personaje local ("Forward" | "Back" | "Left" | "Right").
function AnimationController.PlayLocalDash(direction: string)
	if localEntry then
		playDash(localEntry, direction)
	end
end

-- Slide del personaje local (AbilitiesClient, tecla C)
function AnimationController.PlayLocalSlide()
	if localEntry then
		playSlide(localEntry)
	end
end

-- Ataque del personaje local con el clip indicado (nombre en ReplicatedStorage.Shared.Animations).
function AnimationController.PlayLocalAttack(clipName: any, speed: number?)
	if localEntry then
		playAttack(localEntry, clipName, speed or 1)
	end
end

-- Emote del personaje local (EmotesClient): en bucle hasta StopLocalEmote
function AnimationController.PlayLocalEmote(clipName: any, speed: number?)
	if localEntry then
		playEmote(localEntry, clipName, speed or 1)
	end
end

function AnimationController.StopLocalEmote()
	if localEntry then
		stopEmote(localEntry)
	end
end

function AnimationController.IsLocalEmoting(): boolean
	return localEntry ~= nil and tagPlaying(localEntry, EMOTE_TAG)
end

-- Suspende la pose procedural del personaje local mientras exista algún token
-- (p. ej. durante una cinemática que anima al personaje con su propio sistema).
function AnimationController.SetSuppressed(token: string, suppressed: boolean)
	suppressTokens[token] = if suppressed then true else nil
end

return AnimationController
