--[[
	ProceduralAnimator
	Tipo: ModuleScript
	Ruta: StarterPlayer > StarterPlayerScripts > CustomMovementController > Modules > ProceduralAnimator

	Animación procedural para el rig R6 clásico. Solo trabaja con los seis Motor6D de R6
	(RootJoint, Neck, Right/Left Shoulder, Right/Left Hip) a través de R6Rig.

	Dos capas independientes:
	  1. Pose → Motor6D.Transform. Se escribe en RunService.PreSimulation, que ocurre
	     DESPUÉS de que el Animator actualice Transform, así que la pose prevalece sin
	     pelear con él. Solo se activa con DrivePose (Animation.Mode = "Procedural").
	     Caminar/correr usan los clips de Animation.Clips (KeyframeClip) sincronizados con
	     la distancia recorrida; las acciones (dash, ataques) se superponen con PlayAction.
	  2. Inclinación dinámica → Motor6D.C0. Se compone con cualquier Transform
	     (procedural o AnimationTrack), por lo que funciona en ambos modos.

	La pose se calcula desde cero cada frame (no se acumulan transformaciones): no hay
	deriva. Las transiciones se suavizan mezclando pesos, nunca las poses resultantes.

	Entrada de Step(dt, input):
	  Mode          "Ground" | "Air" | "Climb" | "Swim" | "Sit" | "Dead"
	  Velocity      Vector3 en mundo, relativa al suelo
	  RootCFrame    CFrame del HumanoidRootPart
	  LandImpulse   número 0–1 solo en el frame del aterrizaje (o nil)
	  HoldingTool   boolean
]]

local Modules = script.Parent
local Util = require(Modules:WaitForChild("Util"))
local ClipLibrary = require(Modules:WaitForChild("ClipLibrary"))

local ProceduralAnimator = {}
ProceduralAnimator.__index = ProceduralAnimator

local rad = math.rad
local sin = math.sin
local cos = math.cos
local abs = math.abs
local clamp = math.clamp
local lerp = Util.Lerp
local expAlpha = Util.ExpAlpha
local ANGLES = CFrame.Angles
local IDENTITY = CFrame.identity
local TAU = 2 * math.pi

local JOINTS = { "Root", "Neck", "RightShoulder", "LeftShoulder", "RightHip", "LeftHip" }
local MODES = { "Ground", "Air", "Climb", "Swim", "Sit" }
local GAIT_FIELDS = { "LegSwing", "ArmSwing", "ArmOut", "ArmForward", "Bob", "Lean", "SideLean", "Twist", "CycleLength" }
local LEG_LENGTH = 2 -- distancia cadera → pie en R6
local CLIP_RETRY_INTERVAL = 2 -- s entre intentos si los clips aún no han llegado al cliente

local function newPose()
	return {
		Root = IDENTITY,
		Neck = IDENTITY,
		RightShoulder = IDENTITY,
		LeftShoulder = IDENTITY,
		RightHip = IDENTITY,
		LeftHip = IDENTITY,
	}
end

-- Rotación de extremidad en grados: abducción (Z) seguida de balanceo (X).
-- X positivo lleva la extremidad hacia delante; Z positivo hacia +X (derecha del personaje).
local function limb(swingDegrees: number, outDegrees: number): CFrame
	return ANGLES(rad(swingDegrees), 0, rad(outDegrees))
end

local function copyPose(target, source)
	for _, joint in JOINTS do
		target[joint] = source[joint]
	end
end

local function lerpPose(target, from, to, alpha: number)
	for _, joint in JOINTS do
		target[joint] = from[joint]:Lerp(to[joint], alpha)
	end
end

function ProceduralAnimator.new(rig, config, options)
	local self = setmetatable({}, ProceduralAnimator)
	self.Rig = rig
	self.Config = config
	self.DrivePose = options.DrivePose == true
	self.DriveLean = options.DriveLean == true and config.Animation.Lean.Enabled

	self._proc = config.Animation.Procedural
	self._time = math.random() * 100 -- desincroniza el idle entre personajes
	self._phase = 0
	self._climbPhase = 0
	self._swimPhase = 0
	self._modeWeights = { Ground = 1, Air = 0, Climb = 0, Swim = 0, Sit = 0 }
	self._moveWeight = 0
	self._swimMoveWeight = 0
	self._dirRight = 0
	self._dirForward = 1
	self._airBlend = 1
	self._fallBuild = 0
	self._landTime = math.huge
	self._landIntensity = 0
	self._toolWeight = 0
	self._suppressed = false
	self._jointWeights = {}
	self._jointYield = {}
	for _, joint in JOINTS do
		self._jointWeights[joint] = 1
		self._jointYield[joint] = false
	end
	self._smoothedVelocity = Vector3.zero
	self._previousSmoothedVelocity = Vector3.zero
	self._leanPitch = 0
	self._leanRoll = 0
	self._released = false

	-- Clips de locomoción (caminar/correr) y acción superpuesta (dash, ataques)
	self._walkClip = nil
	self._runClip = nil
	self._nextClipAttempt = 0
	self._cycle = 0 -- fase normalizada 0–1 del ciclo de pasos de los clips
	self._runBlend = 0
	self._clipSample = {}
	self._walkClipPose = newPose()
	self._runClipPose = newPose()
	self._clipLocoPose = newPose()
	self._action = nil
	self:_loadClips()

	self._profileValues = {}
	self._pose = newPose()
	self._idlePose = newPose()
	self._locoPose = newPose()
	self._jumpPose = newPose()
	self._fallPose = newPose()
	self._swimIdlePose = newPose()
	self._swimMovePose = newPose()
	self._modePoses = {}
	for _, mode in MODES do
		self._modePoses[mode] = newPose()
	end
	return self
end

-- Cede (true) o recupera (false) una articulación para AnimationTracks ajenos.
function ProceduralAnimator:SetJointYield(jointName: string, yielding: boolean)
	if self._jointYield[jointName] ~= nil then
		self._jointYield[jointName] = yielding
	end
end

-- Desactiva temporalmente toda la pose procedural (con transición suave).
function ProceduralAnimator:SetSuppressed(suppressed: boolean)
	self._suppressed = suppressed
end

-- Carga (o reintenta cargar) los clips de caminar y correr de Animation.Clips.
function ProceduralAnimator:_loadClips()
	local clips = self.Config.Animation.Clips
	if not clips or not clips.Enabled then
		return
	end
	self._walkClip = self._walkClip or ClipLibrary.Get(clips.Walk and clips.Walk.Name)
	self._runClip = self._runClip or ClipLibrary.Get(clips.Run and clips.Run.Name)
	if self._walkClip then
		ClipLibrary.GetFootPhase(self._walkClip)
	end
	if self._runClip then
		ClipLibrary.GetFootPhase(self._runClip)
	end
end

-- Reproduce un clip de un solo disparo encima de la locomoción (dash, ataque...).
-- options: Speed, FadeIn, FadeOut (s), RootTranslationScale, Mask ("Full" | "UpperBody").
function ProceduralAnimator:PlayAction(clip, options)
	if not clip or clip.Length <= 0 then
		return
	end
	options = options or {}
	self._action = {
		Clip = clip,
		Elapsed = 0,
		Speed = math.max(options.Speed or 1, 0.05),
		FadeIn = math.max(options.FadeIn or 0.06, 0),
		FadeOut = math.max(options.FadeOut or 0.15, 0),
		RootTranslationScale = options.RootTranslationScale or 1,
		Mask = options.Mask or "Full",
		Looped = options.Looped == true, -- se repite hasta StopAction (emotes)
		EndAt = nil :: number?, -- con StopAction(fundido): cuándo termina
		Tag = options.Tag, -- quién la puso (p. ej. "Emote"), para pararla solo si es suya
	}
end

-- Para la acción actual; con fadeOut (s) se desvanece en vez de cortarse
function ProceduralAnimator:StopAction(fadeOut: number?, tag: string?)
	local action = self._action
	if not action or (tag ~= nil and action.Tag ~= tag) then
		return
	end
	if fadeOut and fadeOut > 0 then
		action.Looped = false
		action.FadeOut = fadeOut
		action.EndAt = action.Elapsed + fadeOut
	else
		self._action = nil
	end
end

function ProceduralAnimator:GetActionTag(): string?
	return if self._action then self._action.Tag else nil
end

function ProceduralAnimator:IsPlayingAction(): boolean
	return self._action ~= nil
end

--------------------------------------------------------------------------------
-- Perfil de marcha interpolado por velocidad
--------------------------------------------------------------------------------
function ProceduralAnimator:_profile(speed: number)
	local gaits = self._proc.Gaits
	local movement = self.Config.Movement
	local from, to, t
	if speed <= movement.WalkSpeed then
		from, to, t = gaits.Walk, gaits.Walk, 0
	elseif speed <= movement.RunSpeed then
		from, to = gaits.Walk, gaits.Run
		t = (speed - movement.WalkSpeed) / math.max(movement.RunSpeed - movement.WalkSpeed, 1e-3)
	else
		from, to = gaits.Run, gaits.Sprint
		t = math.min((speed - movement.RunSpeed) / math.max(movement.SprintSpeed - movement.RunSpeed, 1e-3), 1)
	end
	local out = self._profileValues
	for _, field in GAIT_FIELDS do
		out[field] = lerp(from[field], to[field], t)
	end
	return out
end

-- Mezcla caminar → correr (0–1) y correr → sprint (0–1) según la velocidad real.
function ProceduralAnimator:_gaitBlend(speed: number): (number, number)
	local movement = self.Config.Movement
	local runBlend = clamp((speed - movement.WalkSpeed) / math.max(movement.RunSpeed - movement.WalkSpeed, 1e-3), 0, 1)
	local sprintBlend = clamp((speed - movement.RunSpeed) / math.max(movement.SprintSpeed - movement.RunSpeed, 1e-3), 0, 1)
	return runBlend, sprintBlend
end

-- Muestrea un clip en la fase de pasos indicada y lo deja en `out` (espacio de poses).
function ProceduralAnimator:_sampleClipPose(clip, phase: number, out)
	local sample = self._clipSample
	table.clear(sample)
	clip:Sample(((phase + clip.FootPhase) % 1) * clip.Length, true, sample)
	local rig = self.Rig
	for _, joint in JOINTS do
		local transform = sample[joint]
		out[joint] = if transform then rig:TransformToPose(joint, transform) else IDENTITY
	end
end

-- Pose de locomoción a partir de los clips. false si no hay clips cargados.
function ProceduralAnimator:_buildClipLocomotion(out, runBlend: number): boolean
	local walkClip = self._walkClip or self._runClip
	local runClip = self._runClip or self._walkClip
	if not walkClip then
		return false
	end
	-- Hacia atrás el ciclo se recorre al revés (las piernas retroceden), salvo que el clip
	-- frontal se use para todas las direcciones
	local universal = self.Config.Animation.Clips.ForwardForAllDirections == true
	local phase = if self._dirForward < 0 and not universal then 1 - self._cycle else self._cycle
	if runBlend <= 0.001 or walkClip == runClip then
		self:_sampleClipPose(if runBlend > 0.5 then runClip else walkClip, phase, out)
	elseif runBlend >= 0.999 then
		self:_sampleClipPose(runClip, phase, out)
	else
		self:_sampleClipPose(walkClip, phase, self._walkClipPose)
		self:_sampleClipPose(runClip, phase, self._runClipPose)
		lerpPose(out, self._walkClipPose, self._runClipPose, runBlend)
	end
	return true
end

-- Capa de acción (dash, ataque) encima de la pose final.
function ProceduralAnimator:_applyAction(final, dt: number)
	local action = self._action
	if not action then
		return
	end
	action.Elapsed += dt
	local clip = action.Clip
	local duration = clip.Length / action.Speed
	local elapsed = action.Elapsed
	local finish = action.EndAt or duration
	if not action.Looped and elapsed >= finish then
		self._action = nil
		return
	end
	local envelope = 1
	if action.FadeIn > 0 then
		envelope = math.min(envelope, elapsed / action.FadeIn)
	end
	if action.FadeOut > 0 and not action.Looped then
		envelope = math.min(envelope, (finish - elapsed) / action.FadeOut)
	end
	envelope = clamp(envelope, 0, 1)
	if envelope <= 0.001 then
		return
	end

	local sample = self._clipSample
	table.clear(sample)
	local clipTime = elapsed * action.Speed
	if action.Looped or action.EndAt then
		clipTime %= math.max(clip.Length, 1e-3)
	end
	clip:Sample(clipTime, action.Looped or action.EndAt ~= nil, sample)

	local moveWeight = self._moveWeight
	local upperBody = action.Mask == "UpperBody"
	local rig = self.Rig
	for _, joint in JOINTS do
		local transform = sample[joint]
		if not transform then
			continue
		end
		local weight = envelope
		if upperBody then
			-- Corriendo, las piernas siguen la locomoción y el torso gira solo en parte
			if joint == "Root" then
				weight *= lerp(1, 0.4, moveWeight)
			elseif joint == "RightHip" or joint == "LeftHip" then
				weight *= 1 - moveWeight
			end
		end
		if weight > 0.001 then
			if joint == "Root" and action.RootTranslationScale ~= 1 then
				transform = CFrame.new(transform.Position * action.RootTranslationScale) * transform.Rotation
			end
			final[joint] = final[joint]:Lerp(rig:TransformToPose(joint, transform), weight)
		end
	end
end

--------------------------------------------------------------------------------
-- Poses por modo
--------------------------------------------------------------------------------
function ProceduralAnimator:_buildGround(pose, profile, slow: number)
	local proc = self._proc
	local idle = proc.Idle
	local t = self._time

	-- Idle: respiración, balanceo de peso y deriva sutil de la cabeza
	local idlePose = self._idlePose
	local breath = sin(t * TAU / idle.BreathPeriod)
	local sway = sin(t * TAU / idle.SwayPeriod)
	local swayRotation = ANGLES(0, 0, rad(idle.SwayAngle * sway))
	local swayInverse = swayRotation:Inverse()
	local armOut = idle.ArmOut + idle.ArmBreath * breath
	idlePose.Root = CFrame.new(0, idle.BreathAmount * breath, 0) * swayRotation
	idlePose.Neck = swayInverse * ANGLES(rad(idle.HeadDrift * 0.4 * sin(t * 0.83)), rad(idle.HeadDrift * sin(t * 0.37)), 0)
	idlePose.RightShoulder = limb(idle.ArmForward, armOut)
	idlePose.LeftShoulder = limb(idle.ArmForward, -armOut)
	idlePose.RightHip = swayInverse * limb(0, idle.LegStance)
	idlePose.LeftHip = swayInverse * limb(0, -idle.LegStance)

	local moveWeight = self._moveWeight
	if moveWeight < 0.001 then
		copyPose(pose, idlePose)
		return
	end

	-- Locomoción direccional: las piernas oscilan a lo largo de la dirección de movimiento
	local strafe = proc.Strafe
	local phase = self._phase
	local s = sin(phase)
	local c2 = cos(2 * phase)
	local dirForward = self._dirForward
	local dirRight = self._dirRight
	local absRight = abs(dirRight)

	local legAmplitude = rad(profile.LegSwing) * slow
	local sideAmplitude = legAmplitude * strafe.SideSwingScale
	local crossLimit = rad(strafe.CrossLimit)
	local stance = rad(strafe.StanceWidth) * absRight

	local rightLegSwing = legAmplitude * s * dirForward
	local leftLegSwing = -rightLegSwing
	-- Paso lateral: la pierna que va detrás no cruza por delante de la otra
	local rightLegOut = math.max(sideAmplitude * s * dirRight, -crossLimit) + stance
	local leftLegOut = math.min(-sideAmplitude * s * dirRight, crossLimit) - stance

	local armAmplitude = rad(profile.ArmSwing) * slow
	local armDrive = dirForward + strafe.ArmSwingScale * absRight
	local armForward = rad(profile.ArmForward)
	local armOutMove = rad(profile.ArmOut)

	local leanForward = rad(profile.Lean) * slow * dirForward * (if dirForward < 0 then proc.BackwardLeanScale else 1)
	local leanSide = rad(profile.SideLean) * dirRight
	local twist = -rad(profile.Twist) * slow * s * dirForward
	local bob = -profile.Bob * slow * (1 - c2) * 0.5 -- más bajo con las piernas abiertas

	local rootRotation = ANGLES(-leanForward, twist, -leanSide)
	local rootInverse = rootRotation:Inverse()

	local loco = self._locoPose
	loco.Root = CFrame.new(0, bob, 0) * rootRotation
	loco.Neck = IDENTITY:Lerp(rootInverse, proc.HeadStabilization)
	loco.RightShoulder = ANGLES(-armAmplitude * s * armDrive + armForward, 0, armOutMove)
	loco.LeftShoulder = ANGLES(armAmplitude * s * armDrive + armForward, 0, -armOutMove)
	-- Las caderas compensan la inclinación/giro del torso para que las piernas sigan verticales
	loco.RightHip = rootInverse * ANGLES(rightLegSwing, 0, rightLegOut)
	loco.LeftHip = rootInverse * ANGLES(leftLegSwing, 0, leftLegOut)

	-- Con clips: el componente delante/atrás usa caminar/correr y el lateral (strafe con
	-- Shift Lock) la zancada procedural, que sí sabe dar pasos de lado. Con
	-- ForwardForAllDirections el clip frontal se usa tal cual en cualquier dirección.
	local clipLoco = self._clipLocoPose
	if self:_buildClipLocomotion(clipLoco, self._runBlend) then
		local clipsConfig = self.Config.Animation.Clips
		local lateralBlend = if clipsConfig.ForwardForAllDirections then 0 else clipsConfig.LateralBlend or 1
		local lateral = clamp(absRight * absRight * lateralBlend, 0, 1)
		lerpPose(loco, clipLoco, loco, lateral)
	end

	lerpPose(pose, idlePose, loco, moveWeight)
end

function ProceduralAnimator:_buildAir(pose)
	local proc = self._proc
	local jump = proc.Jump
	local fall = proc.Fall
	local t = self._time

	local jumpPose = self._jumpPose
	local jumpRotation = ANGLES(rad(jump.TorsoLeanBack), 0, 0)
	local jumpInverse = jumpRotation:Inverse()
	jumpPose.Root = jumpRotation
	jumpPose.Neck = ANGLES(rad(jump.HeadPitch), 0, 0)
	jumpPose.RightShoulder = limb(jump.ArmRaise, jump.ArmOut)
	jumpPose.LeftShoulder = limb(jump.ArmRaise, -jump.ArmOut)
	jumpPose.RightHip = jumpInverse * limb(jump.LegForward, 0)
	jumpPose.LeftHip = jumpInverse * limb(-jump.LegBack, 0)

	local airBlend = self._airBlend
	if airBlend > 0.999 then
		copyPose(pose, jumpPose)
		return
	end

	local build = self._fallBuild
	local flail = fall.Flail * build
	local wave1 = sin(t * fall.FlailSpeed)
	local wave2 = sin(t * fall.FlailSpeed * 1.37 + 1.3)
	local kick = sin(t * fall.KickSpeed) * fall.LegKick * build
	local armOut = fall.ArmOut * (0.55 + 0.45 * build)

	local fallPose = self._fallPose
	local fallRotation = ANGLES(rad(-fall.TorsoLean), 0, 0)
	local fallInverse = fallRotation:Inverse()
	fallPose.Root = fallRotation
	fallPose.Neck = ANGLES(rad(-fall.HeadPitch), 0, 0)
	fallPose.RightShoulder = limb(fall.ArmForward + flail * wave1, armOut + flail * 0.6 * wave2)
	fallPose.LeftShoulder = limb(fall.ArmForward - flail * wave2, -(armOut + flail * 0.6 * wave1))
	fallPose.RightHip = fallInverse * limb(fall.LegForward + kick, fall.LegSpread)
	fallPose.LeftHip = fallInverse * limb(-fall.LegForward * 0.5 - kick, -fall.LegSpread)

	lerpPose(pose, fallPose, jumpPose, airBlend)
end

function ProceduralAnimator:_buildClimb(pose)
	local climb = self._proc.Climb
	local cs = sin(self._climbPhase)
	local c2 = cos(2 * self._climbPhase)
	local rootRotation = ANGLES(rad(-climb.Lean), 0, 0)
	local rootInverse = rootRotation:Inverse()
	pose.Root = CFrame.new(0, climb.Bob * c2, 0) * rootRotation
	pose.Neck = ANGLES(rad(climb.HeadPitch), 0, 0)
	pose.RightShoulder = limb(climb.ArmBase + climb.ArmSwing * cs, climb.ArmOut)
	pose.LeftShoulder = limb(climb.ArmBase - climb.ArmSwing * cs, -climb.ArmOut)
	pose.RightHip = rootInverse * limb(climb.LegBase - climb.LegSwing * cs, 0)
	pose.LeftHip = rootInverse * limb(climb.LegBase + climb.LegSwing * cs, 0)
end

function ProceduralAnimator:_buildSwim(pose)
	local swim = self._proc.Swim
	local t = self._time

	-- Flotando en el sitio
	local idlePose = self._swimIdlePose
	local tread = sin(t * TAU / swim.IdlePeriod)
	local treadKick = sin(t * TAU / swim.IdlePeriod * 1.5)
	local armOut = swim.IdleArmOut + swim.IdleArmSweep * tread
	idlePose.Root = CFrame.new(0, swim.IdleBob * tread, 0) * ANGLES(rad(-swim.IdleLean), 0, 0)
	idlePose.Neck = ANGLES(rad(swim.IdleLean), 0, 0)
	idlePose.RightShoulder = limb(swim.IdleArmForward, armOut)
	idlePose.LeftShoulder = limb(swim.IdleArmForward, -armOut)
	idlePose.RightHip = limb(swim.IdleLegKick * treadKick, 3)
	idlePose.LeftHip = limb(-swim.IdleLegKick * treadKick, -3)

	local moveWeight = self._swimMoveWeight
	if moveWeight < 0.001 then
		copyPose(pose, idlePose)
		return
	end

	-- Crol: brazos en rotación continua, patada alterna y balanceo del cuerpo
	local phase = self._swimPhase
	local roll = rad(swim.BodyRoll) * sin(phase)
	local kick = rad(swim.LegKick) * sin(phase * swim.KickFrequency)
	local movePose = self._swimMovePose
	movePose.Root = ANGLES(rad(-swim.Lean), 0, roll)
	movePose.Neck = ANGLES(rad(swim.Lean * 0.7), 0, -roll)
	movePose.RightShoulder = ANGLES(-phase, 0, rad(swim.ArmOut))
	movePose.LeftShoulder = ANGLES(-(phase + math.pi), 0, -rad(swim.ArmOut))
	movePose.RightHip = ANGLES(kick, 0, rad(2))
	movePose.LeftHip = ANGLES(-kick, 0, -rad(2))

	lerpPose(pose, idlePose, movePose, moveWeight)
end

function ProceduralAnimator:_buildSit(pose)
	local proc = self._proc
	local sit = proc.Sit
	local idle = proc.Idle
	local t = self._time
	local breath = sin(t * TAU / idle.BreathPeriod)
	pose.Root = CFrame.new(0, idle.BreathAmount * 0.5 * breath, 0)
	pose.Neck = ANGLES(rad(idle.HeadDrift * 0.3 * sin(t * 0.83)), rad(idle.HeadDrift * sin(t * 0.37)), 0)
	pose.RightShoulder = limb(sit.ArmForward, sit.ArmOut)
	pose.LeftShoulder = limb(sit.ArmForward, -sit.ArmOut)
	pose.RightHip = limb(sit.LegAngle, sit.LegSpread)
	pose.LeftHip = limb(sit.LegAngle, -sit.LegSpread)
end

function ProceduralAnimator:_buildMode(mode: string, pose, profile, slow: number)
	if mode == "Ground" then
		self:_buildGround(pose, profile, slow)
	elseif mode == "Air" then
		self:_buildAir(pose)
	elseif mode == "Climb" then
		self:_buildClimb(pose)
	elseif mode == "Swim" then
		self:_buildSwim(pose)
	elseif mode == "Sit" then
		self:_buildSit(pose)
	end
end

--------------------------------------------------------------------------------
-- Capas aditivas
--------------------------------------------------------------------------------
function ProceduralAnimator:_applyLanding(final, dt: number, groundWeight: number)
	local land = self._proc.Land
	if self._landTime >= land.Duration then
		return
	end
	local elapsed = self._landTime
	self._landTime += dt

	local envelope
	if elapsed < land.AttackTime then
		envelope = elapsed / math.max(land.AttackTime, 1e-3)
	else
		local k = clamp((elapsed - land.AttackTime) / math.max(land.Duration - land.AttackTime, 1e-3), 0, 1)
		envelope = 1 - k * k * (3 - 2 * k)
	end
	local amount = envelope
		* lerp(land.MinAmount, 1, self._landIntensity)
		* lerp(1, land.MovingScale, self._moveWeight)
		* groundWeight
	if amount < 0.001 then
		return
	end

	-- El torso baja y se inclina; las piernas se abren lo justo para que los pies
	-- sigan en el suelo: ángulo = acos(1 - caída / longitud de pierna).
	local drop = land.Drop * amount
	local leanRotation = ANGLES(rad(-land.Lean * amount), 0, 0)
	local rootRotation = final.Root.Rotation
	local compensation = rootRotation:Inverse() * leanRotation:Inverse()
	local splay = math.acos(clamp(1 - drop / LEG_LENGTH, -1, 1))

	final.Root = CFrame.new(0, -drop, 0) * leanRotation * final.Root
	final.RightHip = compensation * ANGLES(splay, 0, 0) * rootRotation * final.RightHip
	final.LeftHip = compensation * ANGLES(-splay * 0.85, 0, 0) * rootRotation * final.LeftHip
	final.RightShoulder = limb(land.ArmForward * amount, land.ArmOut * amount) * final.RightShoulder
	final.LeftShoulder = limb(land.ArmForward * amount, -land.ArmOut * amount) * final.LeftShoulder
	final.Neck = ANGLES(rad(-land.HeadPitch * amount), 0, 0) * final.Neck
end

function ProceduralAnimator:_applyTool(final, dt: number, mode: string, holdingTool: boolean)
	local tool = self._proc.Tool
	local target = if tool.Enabled and holdingTool and (mode == "Ground" or mode == "Air") then 1 else 0
	self._toolWeight += (target - self._toolWeight) * expAlpha(tool.Responsiveness, dt)
	if self._toolWeight < 0.001 then
		return
	end
	local swing = rad(tool.Swing) * sin(self._phase) * self._moveWeight
	final.RightShoulder = final.RightShoulder:Lerp(ANGLES(rad(tool.ArmAngle) + swing, 0, rad(4)), self._toolWeight)
end

function ProceduralAnimator:_updateJointWeights(dt: number)
	local alpha = expAlpha(self.Config.Animation.YieldResponsiveness, dt)
	for _, joint in JOINTS do
		local target = if self._suppressed or self._jointYield[joint] then 0 else 1
		local weight = self._jointWeights[joint]
		weight += (target - weight) * alpha
		if abs(target - weight) < 0.002 then
			weight = target
		end
		self._jointWeights[joint] = weight
	end
end

function ProceduralAnimator:_updateLean(dt: number, velocity: Vector3, rootCFrame: CFrame, mode: string)
	local lean = self.Config.Animation.Lean
	local horizontal = Vector3.new(velocity.X, 0, velocity.Z)
	self._smoothedVelocity = self._smoothedVelocity:Lerp(horizontal, expAlpha(lean.VelocitySmoothing, dt))
	local acceleration = (self._smoothedVelocity - self._previousSmoothedVelocity) / dt
	self._previousSmoothedVelocity = self._smoothedVelocity
	if acceleration.Magnitude > lean.MaxAcceleration then
		acceleration = acceleration.Unit * lean.MaxAcceleration
	end

	local localAcceleration = rootCFrame:VectorToObjectSpace(acceleration)
	local modeScale = if mode == "Ground" then 1 elseif mode == "Air" then lean.AirMultiplier else 0
	local maxAngle = lean.MaxAngle
	local targetPitch = clamp(-localAcceleration.Z * lean.AccelerationFactor, -maxAngle, maxAngle) * modeScale
	local targetRoll = clamp(localAcceleration.X * lean.AccelerationFactor * lean.RollMultiplier, -maxAngle, maxAngle) * modeScale
	local alpha = expAlpha(lean.Responsiveness, dt)
	self._leanPitch += (targetPitch - self._leanPitch) * alpha
	self._leanRoll += (targetRoll - self._leanRoll) * alpha

	-- Inclinación hacia la aceleración; caderas y cuello compensan en sus propios C0
	local leanRotation = ANGLES(rad(-self._leanPitch), 0, rad(-self._leanRoll))
	local inverse = leanRotation:Inverse()
	local rig = self.Rig
	rig:SetC0Offset("Root", leanRotation)
	rig:SetC0Offset("RightHip", inverse)
	rig:SetC0Offset("LeftHip", inverse)
	rig:SetC0Offset("Neck", IDENTITY:Lerp(inverse, lean.HeadStabilization))
end

--------------------------------------------------------------------------------
-- Paso por frame
--------------------------------------------------------------------------------
function ProceduralAnimator:Step(dt: number, input)
	if dt <= 0 then
		return
	end
	dt = math.min(dt, 0.1)

	local rig = self.Rig
	if input.Mode == "Dead" or not rig:IsAlive() then
		self:Release()
		return
	end
	self._released = false

	local proc = self._proc
	local movement = self.Config.Movement
	local mode = input.Mode
	local velocity: Vector3 = input.Velocity
	local rootCFrame: CFrame = input.RootCFrame
	self._time += dt

	-- Velocidad en el espacio local del HumanoidRootPart
	local localVelocity = rootCFrame:VectorToObjectSpace(Vector3.new(velocity.X, 0, velocity.Z))
	local right = localVelocity.X
	local forward = -localVelocity.Z
	local speed = math.sqrt(right * right + forward * forward)
	local speed3D = velocity.Magnitude

	if speed > 0.3 then
		local alpha = expAlpha(proc.DirectionResponsiveness, dt)
		self._dirRight = lerp(self._dirRight, right / speed, alpha)
		self._dirForward = lerp(self._dirForward, forward / speed, alpha)
	end

	local weights = self._modeWeights
	local modeAlpha = expAlpha(proc.ModeBlendResponsiveness, dt)
	for _, name in MODES do
		local weight = weights[name]
		weights[name] = weight + ((if name == mode then 1 else 0) - weight) * modeAlpha
	end

	local moveAlpha = expAlpha(proc.MoveBlendResponsiveness, dt)
	self._moveWeight += (clamp((speed - 0.3) / 2, 0, 1) - self._moveWeight) * moveAlpha
	self._swimMoveWeight += (clamp((speed3D - 1) / 4, 0, 1) - self._swimMoveWeight) * moveAlpha

	-- Fase del ciclo: avanza según la distancia recorrida para que los pies no patinen
	local slow = clamp(speed / math.max(movement.WalkSpeed, 0.1), 0.4, 1)
	local profile = self:_profile(speed)
	local cycleLength = math.max(profile.CycleLength * slow, 0.5)
	self._phase = (self._phase + speed / cycleLength * TAU * dt) % TAU

	-- Fase de los clips de caminar/correr (misma idea: distancia recorrida / zancada)
	local runBlend, sprintBlend = self:_gaitBlend(speed)
	self._runBlend = runBlend
	local clipsConfig = self.Config.Animation.Clips
	if clipsConfig and clipsConfig.Enabled then
		if not (self._walkClip and self._runClip) and os.clock() >= self._nextClipAttempt then
			self._nextClipAttempt = os.clock() + CLIP_RETRY_INTERVAL
			self:_loadClips()
		end
		if self._walkClip or self._runClip then
			local runCycle = lerp(clipsConfig.Run.CycleLength, clipsConfig.Run.SprintCycleLength or clipsConfig.Run.CycleLength, sprintBlend)
			local clipCycle = lerp(clipsConfig.Walk.CycleLength, runCycle, runBlend)
			self._cycle = (self._cycle + speed / math.max(clipCycle, 0.5) * dt) % 1
		end
	end
	if weights.Climb > 0.001 then
		self._climbPhase = (self._climbPhase + velocity.Y / math.max(proc.Climb.CycleLength, 0.1) * TAU * dt) % TAU
	end
	if weights.Swim > 0.001 then
		self._swimPhase = (self._swimPhase + speed3D / math.max(proc.Swim.CycleLength, 0.1) * TAU * dt) % TAU
	end

	-- Salto (1) ↔ caída (0) según la velocidad vertical
	local airTarget = clamp(velocity.Y / math.max(proc.AirVerticalBlendRange, 0.1) + 0.35, 0, 1)
	if mode == "Air" then
		self._airBlend += (airTarget - self._airBlend) * expAlpha(proc.AirBlendResponsiveness, dt)
	else
		self._airBlend = airTarget
	end
	if mode == "Air" and velocity.Y < -proc.Fall.BuildUpSpeed then
		self._fallBuild = math.min(1, self._fallBuild + dt / math.max(proc.Fall.BuildUpTime, 0.01))
	else
		self._fallBuild = math.max(0, self._fallBuild - dt * 4)
	end

	-- Mezcla normalizada de los modos activos
	local final = self._pose
	local total = 0
	for _, name in MODES do
		local weight = weights[name]
		if weight > 0.001 then
			local modePose = self._modePoses[name]
			self:_buildMode(name, modePose, profile, slow)
			total += weight
			if total == weight then
				copyPose(final, modePose)
			else
				lerpPose(final, final, modePose, weight / total)
			end
		end
	end
	if total == 0 then
		self:_buildGround(final, profile, slow)
	end

	if input.LandImpulse then
		self._landTime = 0
		self._landIntensity = clamp(input.LandImpulse, 0, 1)
	end
	self:_applyLanding(final, dt, weights.Ground)
	self:_applyTool(final, dt, mode, input.HoldingTool == true)
	self:_applyAction(final, dt)
	self:_updateJointWeights(dt)

	if self.DrivePose then
		for _, joint in JOINTS do
			local weight = self._jointWeights[joint]
			if weight > 0 then
				rig:SetPose(joint, final[joint], weight)
			end
		end
	end

	if self.DriveLean then
		self:_updateLean(dt, velocity, rootCFrame, mode)
	end
end

-- Devuelve las articulaciones a su estado original (Transform identidad y C0 original).
function ProceduralAnimator:Release()
	if self._released then
		return
	end
	self._released = true
	self._action = nil
	local rig = self.Rig
	if self.DrivePose then
		rig:ResetTransforms()
	end
	rig:ResetC0()
	self._leanPitch = 0
	self._leanRoll = 0
	self._smoothedVelocity = Vector3.zero
	self._previousSmoothedVelocity = Vector3.zero
end

function ProceduralAnimator:Destroy()
	self:Release()
end

return ProceduralAnimator
