--!strict
--[[
	MeleeService
	Tipo: ModuleScript (servidor)
	Ruta: ServerScriptService > Server > Modules > MeleeService

	Sistema de combate cuerpo a cuerpo de TODAS las armas de ese tipo (puños, espada,
	bastón, martillo). Es la arquitectura del sistema de puños de Rufus14, adaptada a este
	juego (cámara propia, animación procedural, reglas de daño de los modos):

	  · Animación por soldaduras: al equipar, el cuello, los hombros y el RootJoint (Motor6D)
	    se desactivan y la cabeza y los brazos se sueldan a una pieza "lrp" que sigue a donde
	    apuntas. Cada pose (Shared > Modules > MeleePoses) se reproduce interpolando el C0 de
	    esas soldaduras desde el servidor, así que todos la ven igual. Las piernas siguen con
	    la animación de andar (solo se sueldan durante patadas y contraataques).
	  · Hitbox: puntos (Attachments "MeleeHitPoint") en brazos y piernas o a lo largo del arma
	    (MeleeConfig.HitParts). El cliente traza rayos entre la posición anterior y la actual
	    de cada punto durante la ventana del golpe y avisa de lo que toca; el servidor lo
	    comprueba (que haya un golpe activo, que no haya pasado su ventana, la distancia y un
	    impacto por objetivo y golpe) y aplica el daño con DamageService (reglas del modo,
	    equipos, escudo, parry, quién mató a quién).
	  · Bloqueo y contraataque: DamageService pregunta a MeleeService.Defense antes de hacer
	    daño (en vez de devolver la vida, como hacía el original).
	  · La velocidad se cambia con el atributo CombatSpeedMultiplier (lo multiplica el
	    movimiento; nunca se toca WalkSpeed).

	Cambios respecto al original (por las reglas del juego):
	  · El contraataque no agarra ni lanza al otro jugador (anclaba su personaje, le quitaba
	    las herramientas y le ponía WalkSpeed 16 / JumpPower 50): ahora haces la animación,
	    le haces el daño del contraataque, lo empujas y lo aturdes.
	  · Golpe en la cabeza: aturdimiento (StunnedUntil) en vez de PlatformStand con giro.
	  · Quien dispara el remoto de otro no muere: suma puntos al anti-trampas.

	MeleeRemote:
	  cliente → servidor  ("Swing") · ("Action", "Block"|"Counter"|"Kick"|"HeavyKick")
	                      · ("Hit", pieza, posición, normal)
	  servidor → cliente  ("init") · ("startray", grupo, segundos, varios) · ("suddenraystop")
	                      · ("bar", nombre, segundos, rellenar) · ("stopbar", nombre)
	                      · ("isholding") · ("trackbool", girar, mirar) · ("showredcross", s)
	                      · ("changestate", estado)

	  MeleeService.Equip(player, tool, weaponName) / MeleeService.Unequip(tool)
	  MeleeService.Defense(objetivo, personajeAtacante?, atacante?, info) -> resultado?
]]

local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

assert(RunService:IsServer(), "MeleeService solo funciona en el servidor")

local SettingsFolder = ReplicatedStorage:WaitForChild("Settings")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local MeleeConfig = require(SettingsFolder:WaitForChild("MeleeConfig")) :: any
local MeleePoses = require(Shared:WaitForChild("Modules"):WaitForChild("MeleePoses")) :: any
local DamageService = require(script.Parent:WaitForChild("DamageService"))
local AntiCheatService = require(script.Parent:WaitForChild("AntiCheatService"))
local LagCompensation = require(script.Parent:WaitForChild("LagCompensation"))
local NoiseMeterService = require(script.Parent:WaitForChild("NoiseMeterService"))
local MeleeRemote = Shared:WaitForChild("Remotes"):WaitForChild("MeleeRemote") :: RemoteEvent

local HIT_POINT = "MeleeHitPoint"
local LOOK_HEIGHT = 0.2 -- altura extra del "lrp" sobre el torso (lookpartheight del original)
local HIT_LATENCY = 0.3 -- s de margen tras la ventana de un golpe para aceptar su impacto
local REACH_MARGIN = 4 -- studs de margen por la latencia
-- El objetivo se comprueba donde estaba cuando el atacante lo vio (LagCompensation).
-- El atacante va por delante de su copia en el servidor: margen según su velocidad
local LAG_COMPENSATION = 0.2 -- s de movimiento que se perdonan
local MAX_LAG_MARGIN = 14 -- studs como mucho
local IMPULSE_WINDOW = 0.8 -- s tras un DashStamp en los que el personaje cuenta como rápido
local IMPULSE_MARGIN = 8 -- studs extra en esa ventana

local function rootOf(model: Instance?): BasePart?
	local root = model and model:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root else nil
end

-- Margen extra por velocidad (y si acaba de hacer un impulso)
local function lagMargin(attacker: Model, target: Model?): number
	local margin = 0
	local clock = workspace:GetServerTimeNow()
	for _, model in { attacker, target } do
		local root = rootOf(model)
		if root and model then
			local velocity = root.AssemblyLinearVelocity
			margin += Vector3.new(velocity.X, 0, velocity.Z).Magnitude * LAG_COMPENSATION
			local stamp = model:GetAttribute("DashStamp")
			if type(stamp) == "number" and clock - stamp < IMPULSE_WINDOW then
				margin += IMPULSE_MARGIN
			end
		end
	end
	return math.min(margin, MAX_LAG_MARGIN)
end
local SPEED_ATTRIBUTE = "CombatSpeedMultiplier"
local UPPER_MOTORS = { "Neck", "Right Shoulder", "Left Shoulder", "RootJoint" }
local HIP_MOTORS = { "Right Hip", "Left Hip" }
local BUSY_STATES = { block = true, counter = true, kick = true }

-- Sonidos (id, volumen, distancia mínima, máxima, se reproduce al quitarlo)
local SFX: { [string]: { any } } = {
	punch1 = { "4306980885", 1.5, 5, 60, true },
	punch2 = { "3932505023", 1.5, 5, 60, true },
	punch3 = { "3932506183", 1.5, 5, 60, true },
	punch4 = { "3932504231", 1.5, 5, 60, true },
	punch5 = { "4306980885", 1.5, 5, 60, true },
	bash = { "2801263", 1, 5, 60, true },
	concrete = { "1476374050", 0.5, 5, 60, true },
	block1 = { "4306994664", 2, 5, 60, true },
	block2 = { "4306995205", 2, 5, 60, true },
	block3 = { "4306994923", 2, 5, 60, true },
	grapple1 = { "4086209510", 2, 5, 60, true },
	grapple2 = { "4086209719", 2, 5, 60, true },
	fabric = { "9114890978", 1, 5, 80, true },
	swing1 = { "8907343824", 1, 5, 80, true },
	swing2 = { "9076453292", 1, 5, 80, true },
	knuckles = { "691183830", 4, 0.2, 60, false },
	hitflesh1 = { "3744371091", 3, 2, 60, true },
	hitflesh2 = { "3744371864", 3, 2, 60, true },
	hitflesh3 = { "3744371342", 3, 2, 60, true },
	bone = { "4086172420", 1, 3, 60, true },
	snap = { "4086190876", 1, 3, 60, true },
	equip = { "4549835866", 2, 1, 60, false },
}
local PUNCHY = { punch1 = true, punch2 = true, punch3 = true, punch4 = true, punch5 = true, hitflesh1 = true, hitflesh2 = true, hitflesh3 = true }

-- Puntos de hitbox en cada extremidad (como el original: 9 columnas × 3 alturas)
local LIMB_POINTS = {
	Vector3.new(0, -1, 0),
	Vector3.new(0, -1, 0.5),
	Vector3.new(0, -1, -0.5),
	Vector3.new(0.5, -1, 0),
	Vector3.new(-0.5, -1, 0),
	Vector3.new(0.5, -1, 0.5),
	Vector3.new(-0.5, -1, -0.5),
	Vector3.new(-0.5, -1, 0.5),
	Vector3.new(0.5, -1, -0.5),
}
local LIMBS = { "Right Arm", "Left Arm", "Right Leg", "Left Leg" }

local random = Random.new()

type Move = { Group: string, Until: number, Hit: { [Instance]: boolean }, Damage: number, Kind: string }

export type Fighter = {
	Player: Player,
	Tool: Tool,
	Weapon: string,
	Config: { [string]: any },
	Character: Model,
	Humanoid: Humanoid,
	Root: BasePart,
	Torso: BasePart,
	Head: BasePart,
	LookRoot: BasePart,
	AimPart: BasePart,
	Welds: { [string]: Weld },
	Sounds: { [string]: Sound },
	Trails: { [string]: Trail },
	Disabled: { [Motor6D]: boolean },
	RequiresNeck: boolean,
	Connections: { RBXScriptConnection },
	State: string,
	AnimTick: number,
	SwingIndex: number,
	CanKick: boolean,
	CanCounter: boolean,
	BlockUntil: number,
	ImmuneUntil: number,
	CounterUntil: number,
	Move: Move?,
	Destroyed: boolean,
}

local MeleeService = {}

local fighters: { [Player]: Fighter } = {}
local byCharacter: { [Model]: Fighter } = {}
local started = false

--------------------------------------------------------------------------------
-- Utilidades (las del original)
--------------------------------------------------------------------------------
local function tween(speed: number, style: Enum.EasingStyle, direction: Enum.EasingDirection, target: Instance, goal: { [string]: any })
	TweenService:Create(target, TweenInfo.new(speed, style, direction, 0), goal):Play()
end

local function playSound(fighter: Fighter, name: string, speed: number?, timePosition: number?)
	local sound = fighter.Sounds[name]
	if not sound then
		return
	end
	sound.PlaybackSpeed = speed or 1
	sound.TimePosition = timePosition or 0
	sound:Play()
end

-- Sonido de un solo uso en una pieza (PlayOnRemove: suena al quitarlo)
local function playAt(fighter: Fighter, name: string, parent: Instance, speed: number?)
	local template = fighter.Sounds[name]
	if not template then
		return
	end
	local sound = template:Clone()
	sound.PlaybackSpeed = speed or 1
	sound.Parent = parent
	sound:Destroy()
end

local function makeSounds(fighter: Fighter)
	for name, data in SFX do
		local sound = Instance.new("Sound")
		sound.Name = "Melee_" .. name
		sound.SoundId = "rbxassetid://" .. data[1]
		sound.Volume = data[2]
		sound.RollOffMinDistance = data[3]
		sound.RollOffMaxDistance = data[4]
		if PUNCHY[name] then
			local eq = Instance.new("EqualizerSoundEffect")
			eq.LowGain = 10
			eq.MidGain = 3
			eq.HighGain = 3
			eq.Parent = sound
		elseif name == "concrete" then
			local eq = Instance.new("EqualizerSoundEffect")
			eq.LowGain = 10
			eq.MidGain = 0
			eq.HighGain = 0
			eq.Parent = sound
		end
		if data[5] then
			sound.PlayOnRemove = true -- plantilla: se clona en playAt
		else
			sound.Parent = fighter.Head
		end
		fighter.Sounds[name] = sound
	end
end

local function weld(fighter: Fighter, part0: BasePart, part1: BasePart, c0: CFrame, name: string)
	local existing = fighter.Welds[name]
	if existing then
		existing:Destroy()
	end
	local w = Instance.new("Weld")
	w.Name = "Melee_" .. name
	w.Part0 = part0
	w.Part1 = part1
	w.C0 = c0
	w.Parent = part0
	fighter.Welds[name] = w
end

local function removeWeld(fighter: Fighter, name: string)
	local w = fighter.Welds[name]
	if w then
		w:Destroy()
		fighter.Welds[name] = nil
	end
end

local function findMotor(character: Model, name: string): Motor6D?
	local found = character:FindFirstChild(name, true)
	return if found and found:IsA("Motor6D") then found else nil
end

local function setMotors(fighter: Fighter, names: { string }, enabled: boolean)
	for _, name in names do
		local motor = findMotor(fighter.Character, name)
		if motor then
			if enabled then
				if fighter.Disabled[motor] then
					motor.Enabled = true
					fighter.Disabled[motor] = nil
				end
			elseif motor.Enabled then
				motor.Enabled = false
				fighter.Disabled[motor] = true
			end
		end
	end
end

-- Reproduce el fotograma `index` de una pose (si no la ha cortado otra animación)
local function pose(fighter: Fighter, poseName: string, index: number, speed: number, animTick: number)
	if animTick ~= fighter.AnimTick or fighter.Destroyed then
		return
	end
	local frames = MeleePoses[poseName]
	local frame = frames and frames[index]
	if not frame then
		return
	end
	for weldName, data in frame do
		local w = fighter.Welds[weldName]
		if w then
			tween(data[4] * speed, data[2], data[3], w, { C0 = data[1] })
		end
	end
end

local function send(fighter: Fighter, ...: any)
	if fighter.Player.Parent == Players then
		MeleeRemote:FireClient(fighter.Player, ...)
	end
end

local function slow(fighter: Fighter, multiplier: number, seconds: number)
	DamageService.SetTimed(fighter.Character, SPEED_ATTRIBUTE, multiplier, seconds)
end

local function canAct(fighter: Fighter): boolean
	if fighter.Destroyed or fighter.Tool.Parent ~= fighter.Character or fighter.Humanoid.Health <= 0 then
		return false
	end
	local character = fighter.Character
	return not DamageService.IsStunned(character) and character:GetAttribute("MovementLocked") ~= true and character:GetAttribute("Frozen") ~= true
end

-- Pieza del jugador con la que se golpea ahora (para comprobar la distancia)
local function hitSource(fighter: Fighter, group: string): BasePart?
	if group == "Weapon" then
		local parts = fighter.Config.HitParts or {}
		local part = fighter.Tool:FindFirstChild(parts[1] or "Handle", true)
		return if part and part:IsA("BasePart") then part else nil
	end
	local limb = fighter.Character:FindFirstChild(group)
	return if limb and limb:IsA("BasePart") then limb else nil
end

local function shockwave(at: Vector3, normal: Vector3, color: Color3)
	local part = Instance.new("Part")
	part.Name = "MeleeShockwave"
	part.Anchored = true
	part.CanCollide = false
	part.CanTouch = false
	part.CanQuery = false
	part.CastShadow = false
	part.Size = Vector3.new(0.5, 0.5, 0.5)
	part.CFrame = CFrame.new(at, at + normal) * CFrame.Angles(-math.pi / 2, -math.pi / 2, 0)
	part.Color = color
	local mesh = Instance.new("SpecialMesh")
	mesh.MeshId = "rbxassetid://20329976"
	mesh.Scale = Vector3.new(0.5, 1.5, 0.5)
	mesh.Parent = part
	part.Parent = workspace
	Debris:AddItem(part, 0.2)
	tween(0.1, Enum.EasingStyle.Linear, Enum.EasingDirection.Out, part, { Transparency = 1, CFrame = part.CFrame * CFrame.Angles(0, 1, 0) * CFrame.new(0, 0.5, 0) })
	tween(0.1, Enum.EasingStyle.Linear, Enum.EasingDirection.Out, mesh, { Scale = Vector3.new(1.5, 0.15, 1.5) })
end

--------------------------------------------------------------------------------
-- Secuencias de animación (las del original)
--------------------------------------------------------------------------------
local function playSwingSequence(fighter: Fighter, poseName: string, animTick: number, speed: number)
	for i = 1, 3 do
		pose(fighter, poseName, i, speed, animTick)
		task.wait(0.2 * speed)
	end
	for i = 4, 5 do
		pose(fighter, poseName, i, speed, animTick)
		task.wait(0.4 * speed)
	end
	pose(fighter, "idle", 1, speed * 4, animTick)
end

local function playEquip(fighter: Fighter, animTick: number)
	playSound(fighter, "equip", 2 + random:NextInteger(-15, 5) / 50, 0.05)
	for i = 1, 2 do
		pose(fighter, "equip", i, 1, animTick)
		task.wait(0.1)
	end
	if fighter.Tool.Parent == fighter.Character then
		playSound(fighter, "knuckles", 1.25 + random:NextInteger(-15, 5) / 50)
	end
	task.wait(0.05)
	task.delay(0.3, function()
		if animTick == fighter.AnimTick then
			playSound(fighter, "knuckles", 1.25 + random:NextInteger(-15, 5) / 50)
		end
	end)
	for i = 3, 5 do
		pose(fighter, "equip", i, 1, animTick)
		task.wait(0.15)
	end
	task.wait(0.1)
	pose(fighter, "idle", 1, 1, animTick)
end

--------------------------------------------------------------------------------
-- Movimientos
--------------------------------------------------------------------------------
local function beginMove(fighter: Fighter, group: string, seconds: number, damage: number, kind: string)
	fighter.Move = { Group = group, Until = os.clock() + seconds + 0.07, Hit = {}, Damage = damage, Kind = kind }
	NoiseMeterService.Add(fighter.Player, "Attack") -- sound-o-meter
	send(fighter, "startray", group, seconds, true)
end

local function backToIdle(fighter: Fighter, animTick: number)
	if fighter.AnimTick == animTick and not BUSY_STATES[fighter.State] then
		fighter.State = "idle"
		send(fighter, "isholding")
	end
end

local function swing(fighter: Fighter)
	if fighter.State ~= "idle" or not canAct(fighter) then
		return
	end
	local config = fighter.Config
	local swings = config.Swings
	local data = swings[fighter.SwingIndex]
	fighter.SwingIndex = fighter.SwingIndex % #swings + 1
	fighter.State = "swing"
	fighter.AnimTick = os.clock()
	local animTick = fighter.AnimTick
	send(fighter, "bar", "fist", 1.45 * data.Speed + 0.05, false)
	playAt(fighter, "swing2", fighter.Head, 0.7 + random:NextInteger(-5, 20) / 50)
	playAt(fighter, "fabric", fighter.Head, 1 + random:NextInteger(-5, 20) / 50)
	local group = if config.Hitbox == "Weapon" then "Weapon" else data.Limb
	-- La hitbox no se abre durante la preparación del golpe
	task.delay(0.07, function()
		if fighter.State == "swing" and fighter.AnimTick == animTick and canAct(fighter) then
			beginMove(fighter, group, 1.35 * data.Speed, config.Damage, "swing")
		end
	end)
	local trail = fighter.Trails[if config.Hitbox == "Weapon" then "Weapon" else data.Limb]
	if trail then
		trail.Enabled = true
	end
	playSwingSequence(fighter, data.Pose, animTick, data.Speed)
	if trail then
		trail.Enabled = false
	end
	task.wait(0.05)
	if fighter.State == "swing" then
		fighter.State = "idle"
		send(fighter, "isholding")
	end
end

local function block(fighter: Fighter)
	if (fighter.State ~= "idle" and fighter.State ~= "swing") or not canAct(fighter) then
		return
	end
	local settings = fighter.Config.Block
	fighter.State = "block"
	NoiseMeterService.Add(fighter.Player, "Block") -- sound-o-meter
	fighter.AnimTick = os.clock()
	local animTick = fighter.AnimTick
	fighter.Move = nil
	send(fighter, "suddenraystop")
	fighter.BlockUntil = os.clock() + settings.Duration
	slow(fighter, settings.SpeedMultiplier, settings.Duration)
	playSound(fighter, "equip", 2 + random:NextInteger(-5, 20) / 50, 0)
	pose(fighter, "block", 1, 1, animTick)
	send(fighter, "bar", "block", settings.Duration + settings.Cooldown, false)
	task.wait(settings.Duration)
	if fighter.State == "block" and fighter.AnimTick == animTick then
		fighter.BlockUntil = 0
		pose(fighter, "idle", 1, 1, animTick)
		task.wait(settings.Cooldown)
		if fighter.State == "block" and fighter.AnimTick == animTick then
			fighter.State = "idle"
			send(fighter, "isholding")
		end
	end
end

local function blockSuccess(fighter: Fighter)
	local settings = fighter.Config.Block
	fighter.BlockUntil = 0
	fighter.ImmuneUntil = os.clock() + settings.Immunity
	fighter.State = "idle"
	DamageService.SetTimed(fighter.Character, SPEED_ATTRIBUTE, 1, 0.05)
	send(fighter, "stopbar", "block")
	local animTick = fighter.AnimTick
	playAt(fighter, "block" .. random:NextInteger(1, 3), fighter.Head, 1 + random:NextInteger(-10, 10) / 30)
	pose(fighter, "block", 2, 0.6, animTick)
	task.delay(0.08, function()
		send(fighter, "changestate", Enum.HumanoidStateType.GettingUp)
		if fighter.State == "idle" and fighter.AnimTick == animTick then
			pose(fighter, "idle", 1, 1, animTick)
			send(fighter, "isholding")
		end
	end)
end

local function kick(fighter: Fighter, heavy: boolean)
	if (fighter.State ~= "idle" and fighter.State ~= "swing") or not fighter.CanKick or not canAct(fighter) then
		return
	end
	local settings = if heavy then fighter.Config.HeavyKick else fighter.Config.Kick
	local leg = if heavy then "Left Leg" else "Right Leg"
	fighter.State = "kick"
	fighter.CanKick = false
	fighter.AnimTick = os.clock()
	local animTick = fighter.AnimTick
	send(fighter, "bar", "kick", settings.HitboxTime + 0.5 + settings.Cooldown, false)
	-- Con los puños la patada golpea con la pierna; con un arma, también (la pierna)
	beginMove(fighter, leg, settings.HitboxTime, fighter.Config.Damage * settings.DamageMultiplier, if heavy then "heavykick" else "kick")
	playAt(fighter, "swing2", fighter.Head, 0.7 + random:NextInteger(-5, 20) / 50)
	playAt(fighter, "fabric", fighter.Head, 1 + random:NextInteger(-5, 20) / 50)
	slow(fighter, settings.SpeedMultiplier, settings.HitboxTime + 0.4)
	-- Las piernas pasan a las soldaduras mientras dura la patada
	setMotors(fighter, HIP_MOTORS, false)
	weld(fighter, fighter.Torso, fighter.Character:FindFirstChild("Left Leg") :: BasePart, CFrame.new(-0.5, -2, 0), "llegweld")
	weld(fighter, fighter.Torso, fighter.Character:FindFirstChild("Right Leg") :: BasePart, CFrame.new(0.5, -2, 0), "rlegweld")
	local trail = fighter.Trails[leg]
	if trail then
		trail.Enabled = true
	end
	if heavy then
		pose(fighter, "kick", 1, 0.75, animTick)
		task.wait(0.2 * 0.75)
		for i = 2, 3 do
			pose(fighter, "kick", i, 0.225, animTick)
			task.wait(0.15 * 0.3)
		end
		pose(fighter, "kick", 4, 1.05, animTick)
		task.wait(0.2 * 1.05)
	else
		pose(fighter, "rlegkick", 1, 0.6, animTick)
		task.wait(0.2 * 0.6)
		for i = 2, 3 do
			pose(fighter, "rlegkick", i, 0.48, animTick)
			task.wait(0.2 * 0.48)
		end
	end
	pose(fighter, "idle", 1, 1.4, animTick)
	pose(fighter, "resetkicklegs", 1, 1.5, animTick)
	if trail then
		trail.Enabled = false
	end
	task.delay(0.25, function()
		if not fighter.Destroyed then
			removeWeld(fighter, "llegweld")
			removeWeld(fighter, "rlegweld")
			setMotors(fighter, HIP_MOTORS, true)
		end
		task.wait(settings.Cooldown)
		fighter.CanKick = true
	end)
	task.wait(0.25)
	if fighter.State == "kick" and fighter.AnimTick == animTick then
		fighter.State = "idle"
		send(fighter, "isholding")
	end
end

local function counter(fighter: Fighter)
	if (fighter.State ~= "idle" and fighter.State ~= "swing") or not fighter.CanCounter or not canAct(fighter) then
		return
	end
	local settings = fighter.Config.Counter
	fighter.State = "counter"
	fighter.CanCounter = false
	fighter.Move = nil
	send(fighter, "suddenraystop")
	fighter.AnimTick = os.clock()
	local animTick = fighter.AnimTick
	fighter.CounterUntil = os.clock() + settings.Window
	slow(fighter, settings.SpeedMultiplier, settings.Window + 1.25)
	pose(fighter, "attemptcounter", 1, 0.9, animTick)
	playSound(fighter, "equip", 3 + random:NextInteger(-5, 20) / 50, 0)
	send(fighter, "bar", "counter", settings.Window + settings.FailCooldown, false)
	task.wait(settings.Window)
	if fighter.State == "counter" and fighter.AnimTick == animTick then
		-- Nadie te golpeó: falló
		fighter.CounterUntil = 0
		pose(fighter, "idle", 1, 1, animTick)
		task.delay(settings.FailCooldown, function()
			fighter.CanCounter = true
		end)
		task.wait(1.25)
		if fighter.State == "counter" and fighter.AnimTick == animTick then
			fighter.State = "idle"
			send(fighter, "isholding")
		end
	end
end

-- El contraataque salió: animación completa y golpe devuelto al atacante
local function counterSuccess(fighter: Fighter, attackerCharacter: Model, attacker: Player?)
	local settings = fighter.Config.Counter
	fighter.CounterUntil = 0
	fighter.ImmuneUntil = os.clock() + 2
	fighter.AnimTick = os.clock()
	local animTick = fighter.AnimTick
	send(fighter, "changestate", Enum.HumanoidStateType.GettingUp)
	send(fighter, "trackbool", false, false)
	send(fighter, "stopbar", "counter")
	DamageService.Stun(attackerCharacter, settings.Stun + 0.6)
	setMotors(fighter, HIP_MOTORS, false)
	weld(fighter, fighter.Torso, fighter.Character:FindFirstChild("Left Leg") :: BasePart, CFrame.new(-0.5, -2, 0), "llegweld")
	weld(fighter, fighter.Torso, fighter.Character:FindFirstChild("Right Leg") :: BasePart, CFrame.new(0.5, -2, 0), "rlegweld")
	task.spawn(function()
		local speed = 0.9
		playAt(fighter, "block" .. random:NextInteger(1, 3), fighter.Head, 1 + random:NextInteger(-10, 10) / 30)
		pose(fighter, "counter", 1, speed, animTick)
		task.wait(speed * 0.15)
		pose(fighter, "counter", 2, speed, animTick)
		task.wait(speed * 0.2)
		pose(fighter, "counter", 3, speed, animTick)
		task.wait(speed * 0.15)
		pose(fighter, "counter", 4, speed, animTick)
		task.wait(speed * 0.2)
		playAt(fighter, "swing2", fighter.Head, 0.7 + random:NextInteger(-5, 20) / 50)
		playAt(fighter, "fabric", fighter.Head, 1 + random:NextInteger(-5, 20) / 50)
		pose(fighter, "counter", 5, speed, animTick)
		task.wait(speed * 0.1)
		playAt(fighter, "grapple" .. random:NextInteger(1, 2), fighter.Head, 0.8 + random:NextInteger(-10, 10) / 30)
		pose(fighter, "counter", 6, speed, animTick)
		-- El golpe devuelto
		if attackerCharacter.Parent then
			local result = DamageService.Apply(fighter.Player, attackerCharacter, settings.Damage, {
				Source = fighter.Weapon,
				Knockback = settings.Knockback,
				Effect = fighter.Config.HitEffect,
			})
			if result == "damage" or result == "push" then
				DamageService.Stun(attackerCharacter, settings.Stun)
				local head = attackerCharacter:FindFirstChild("Head")
				if head then
					playAt(fighter, "hitflesh" .. random:NextInteger(1, 3), head, 1)
				end
				send(fighter, "showredcross", 0.5)
			end
		end
		for i = 7, 9 do
			task.wait(speed * 0.125)
			pose(fighter, "counter", i, speed, animTick)
		end
		task.wait(speed * 0.15)
		pose(fighter, "idle", 1, speed, animTick)
		pose(fighter, "resetkicklegs", 1, speed, animTick)
		task.wait(0.25)
		if not fighter.Destroyed then
			removeWeld(fighter, "rlegweld")
			removeWeld(fighter, "llegweld")
			setMotors(fighter, HIP_MOTORS, true)
			fighter.State = "idle"
			send(fighter, "trackbool", true, true)
			send(fighter, "isholding")
			send(fighter, "changestate", Enum.HumanoidStateType.GettingUp)
		end
		fighter.CanCounter = true
	end)
	local _ = attacker
end

--------------------------------------------------------------------------------
-- Impactos (los avisa el cliente; aquí se comprueban)
--------------------------------------------------------------------------------
local function onHit(fighter: Fighter, part: Instance, position: Vector3, normal: Vector3)
	local move = fighter.Move
	if not move or os.clock() > move.Until + HIT_LATENCY or not part:IsA("BasePart") then
		return
	end
	if part:IsDescendantOf(fighter.Character) then
		return
	end
	local source = hitSource(fighter, move.Group)
	if not source then
		return
	end
	local model = part:FindFirstAncestorOfClass("Model")
	local rewind = LagCompensation.RewindTime(fighter.Player, model)
	-- Deslizándose, los golpes altos le pasan por encima
	if model and LagCompensation.DodgedBySlide(model, position, rewind) then
		return
	end
	local reach = fighter.Config.Reach + REACH_MARGIN + lagMargin(fighter.Character, nil) + part.Size.Magnitude / 2
	local seen = LagCompensation.PartPositionAt(part, rewind)
	local distance = math.min((seen - source.Position).Magnitude, (part.Position - source.Position).Magnitude)
	if distance > reach then
		return
	end
	local humanoid = model and model:FindFirstChildOfClass("Humanoid")
	local key: Instance = if humanoid then humanoid else part
	if move.Hit[key] then
		return
	end
	move.Hit[key] = true
	local color = part.Color
	if humanoid and model and humanoid.Health > 0 then
		color = Color3.new(1, 1, 1)
		local damage = move.Damage
		local stun: number? = nil
		local knockback = fighter.Config.Knockback
		if part.Name == "Head" then
			color = Color3.new(1, 0, 0)
			damage *= fighter.Config.HeadMultiplier
			stun = fighter.Config.HeadStun
			send(fighter, "showredcross", 0.5)
			playAt(fighter, "snap", part, 1 + random:NextInteger(-20, 20) / 70)
			playAt(fighter, "bone", part, 1 + random:NextInteger(-20, 20) / 70)
		end
		if move.Kind == "heavykick" then
			knockback = fighter.Config.HeavyKick.Knockback
			stun = math.max(stun or 0, fighter.Config.HeavyKick.Stun)
			playAt(fighter, "bash", part, 0.5 + random:NextInteger(0, 20) / 70)
		elseif move.Kind == "kick" then
			knockback = fighter.Config.Kick.Knockback
			stun = math.max(stun or 0, fighter.Config.Kick.Stun)
		end
		local result = DamageService.Apply(fighter.Player, model, damage, {
			Source = fighter.Weapon,
			Melee = true,
			Knockback = knockback,
			Effect = fighter.Config.HitEffect,
		})
		if result == "damage" or result == "push" then
			playAt(fighter, "punch" .. random:NextInteger(1, 5), part, 1 + random:NextInteger(-20, 20) / 70)
			playAt(fighter, "hitflesh" .. random:NextInteger(1, 3), part, 1 + random:NextInteger(-20, 20) / 70)
			if stun and result == "damage" then
				DamageService.Stun(model, stun)
			end
		end
	else
		playAt(fighter, "concrete", source, 1 + random:NextInteger(-20, 20) / 70)
	end
	local toHit = source.Position - position
	local distance = math.clamp(toHit.Magnitude, 0, 4)
	local at = source.Position - (if toHit.Magnitude > 0.01 then toHit.Unit else Vector3.zero) * distance
	shockwave(at, if normal.Magnitude > 0.01 then normal.Unit else Vector3.yAxis, color)
end

--------------------------------------------------------------------------------
-- Equipar / desequipar
--------------------------------------------------------------------------------
local function addPoints(part: BasePart, positions: { Vector3 }): { Attachment }
	local list = {}
	for _, position in positions do
		local attachment = Instance.new("Attachment")
		attachment.Name = HIT_POINT
		attachment.Position = position
		attachment.Parent = part
		table.insert(list, attachment)
	end
	return list
end

local function makeTrail(parent: BasePart, a0: Attachment?, a1: Attachment?): Trail?
	if not a0 or not a1 or a0 == a1 then
		return nil
	end
	local trail = Instance.new("Trail")
	trail.Name = "MeleeTrail"
	trail.Attachment0 = a0
	trail.Attachment1 = a1
	trail.Lifetime = 0.1
	trail.Enabled = false
	trail.Transparency = NumberSequence.new(0.7, 1)
	trail.FaceCamera = true
	trail.WidthScale = NumberSequence.new(1, 0)
	trail.Parent = parent
	return trail
end

-- Puntos de hitbox en brazos/piernas (una vez por personaje) y en el arma
local function buildHitPoints(fighter: Fighter)
	local character = fighter.Character
	for _, limbName in LIMBS do
		local limb = character:FindFirstChild(limbName)
		if limb and limb:IsA("BasePart") then
			local existing = limb:FindFirstChild("MeleeTrail")
			if existing and existing:IsA("Trail") then
				fighter.Trails[limbName] = existing
				continue
			end
			local positions = {}
			for _, base in LIMB_POINTS do
				for row = 1, 3 do
					table.insert(positions, base + Vector3.new(0, row - 1, 0))
				end
			end
			-- La estela va de la mano/pie (primer punto) al codo/rodilla (tercero)
			local points = addPoints(limb, positions)
			local trail = makeTrail(limb, points[1], points[3])
			if trail then
				fighter.Trails[limbName] = trail
			end
		end
	end
	if fighter.Config.Hitbox ~= "Weapon" then
		return
	end
	local weaponLowest, weaponHighest = nil, nil
	for _, partName in fighter.Config.HitParts or {} do
		local part = fighter.Tool:FindFirstChild(partName, true)
		if not part or not part:IsA("BasePart") or part:FindFirstChild(HIT_POINT) then
			continue
		end
		-- Puntos cada medio stud a lo largo del eje más largo de la pieza, en tres líneas
		local size = part.Size
		local axis = if size.X >= size.Y and size.X >= size.Z then Vector3.xAxis elseif size.Y >= size.Z then Vector3.yAxis else Vector3.zAxis
		local length = math.max(size.X, size.Y, size.Z)
		local side = if axis == Vector3.yAxis then Vector3.xAxis else Vector3.yAxis
		local width = math.min(size:Dot(side), 1) / 2
		local positions = {}
		local steps = math.max(2, math.ceil(length / 0.5))
		for i = 0, steps do
			local along = axis * (-length / 2 + length * i / steps)
			table.insert(positions, along)
			table.insert(positions, along + side * width)
			table.insert(positions, along - side * width)
		end
		local points = addPoints(part, positions)
		-- La estela recorre el arma de punta a punta (línea central)
		weaponLowest = weaponLowest or points[1]
		weaponHighest = points[#points - 2]
	end
	local trailParent = fighter.Tool:FindFirstChild((fighter.Config.HitParts or {})[1] or "Handle", true)
	if trailParent and trailParent:IsA("BasePart") then
		local existing = trailParent:FindFirstChild("MeleeTrail")
		fighter.Trails.Weapon = if existing and existing:IsA("Trail") then existing else makeTrail(trailParent, weaponLowest, weaponHighest) :: any
	end
end

local function destroyFighter(fighter: Fighter)
	if fighter.Destroyed then
		return
	end
	fighter.Destroyed = true
	fighter.AnimTick = -1
	fighter.Move = nil
	for _, connection in fighter.Connections do
		connection:Disconnect()
	end
	for _, w in fighter.Welds do
		w:Destroy()
	end
	table.clear(fighter.Welds)
	for _, sound in fighter.Sounds do
		sound:Destroy()
	end
	for _, trail in fighter.Trails do
		trail.Enabled = false
	end
	fighter.LookRoot:Destroy()
	fighter.AimPart:Destroy()
	-- Las articulaciones vuelven a su sitio (si ha muerto, el ragdoll se encarga de ellas)
	if fighter.Humanoid.Health > 0 and fighter.Character:GetAttribute("Ragdoll") ~= true then
		for motor in fighter.Disabled do
			motor.Enabled = true
		end
		fighter.Humanoid.RequiresNeck = fighter.RequiresNeck
	end
	table.clear(fighter.Disabled)
	fighter.Character:SetAttribute(SPEED_ATTRIBUTE, nil)
	if fighters[fighter.Player] == fighter then
		fighters[fighter.Player] = nil
	end
	if byCharacter[fighter.Character] == fighter then
		byCharacter[fighter.Character] = nil
	end
end

function MeleeService.Equip(player: Player, tool: Tool, weaponName: string)
	local config = MeleeConfig.Get(weaponName)
	local character = tool.Parent
	if not config or not character or character ~= player.Character then
		return
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local root = character:FindFirstChild("HumanoidRootPart")
	local torso = character:FindFirstChild("Torso")
	local head = character:FindFirstChild("Head")
	local rightArm = character:FindFirstChild("Right Arm")
	local leftArm = character:FindFirstChild("Left Arm")
	if not humanoid or humanoid.Health <= 0 or not root or not torso or not head or not rightArm or not leftArm then
		return
	end
	local previous = fighters[player]
	if previous then
		destroyFighter(previous)
	end

	local lookRoot = Instance.new("Part")
	lookRoot.Name = "lrp"
	lookRoot.Size = Vector3.new(0.5, 0.5, 0.5)
	lookRoot.Transparency = 1
	lookRoot.CanCollide = false
	lookRoot.CanTouch = false
	lookRoot.CanQuery = false
	lookRoot.Massless = true
	lookRoot.CFrame = (torso :: BasePart).CFrame
	lookRoot.Parent = head

	-- Pieza que el cliente mueve hacia donde apunta (es suya en la física); el servidor la
	-- lee para inclinar el "lrp"
	local aimPart = Instance.new("Part")
	aimPart.Name = "aimpartfist"
	aimPart.Shape = Enum.PartType.Ball
	aimPart.Size = Vector3.new(0.5, 0.5, 0.5)
	aimPart.Transparency = 1
	aimPart.CanCollide = false
	aimPart.CanTouch = false
	aimPart.CanQuery = false
	aimPart.Massless = true
	aimPart.CFrame = (head :: BasePart).CFrame * CFrame.new(0, -0.5, 1.5)
	aimPart.Parent = character
	pcall(function()
		aimPart:SetNetworkOwner(player)
	end)

	local fighter: Fighter = {
		Player = player,
		Tool = tool,
		Weapon = weaponName,
		Config = config,
		Character = character :: Model,
		Humanoid = humanoid,
		Root = root :: BasePart,
		Torso = torso :: BasePart,
		Head = head :: BasePart,
		LookRoot = lookRoot,
		AimPart = aimPart,
		Welds = {},
		Sounds = {},
		Trails = {},
		Disabled = {},
		RequiresNeck = humanoid.RequiresNeck,
		Connections = {},
		State = "idle",
		AnimTick = os.clock(),
		SwingIndex = 1,
		CanKick = true,
		CanCounter = true,
		BlockUntil = 0,
		ImmuneUntil = 0,
		CounterUntil = 0,
		Move = nil,
		Destroyed = false,
	}
	fighters[player] = fighter
	byCharacter[character :: Model] = fighter

	makeSounds(fighter)
	-- Sin cuello (Motor6D) el Humanoid muere si RequiresNeck está activo
	humanoid.RequiresNeck = false
	-- Fuera los Motor6D de arriba: mandan las soldaduras (si no, pelean con ellas)
	setMotors(fighter, UPPER_MOTORS, false)
	weld(fighter, lookRoot, head :: BasePart, CFrame.new(0, 1.5 - (1 + LOOK_HEIGHT), 0), "headtorootweld")
	weld(fighter, lookRoot, rightArm :: BasePart, CFrame.new(1.5, -(1 + LOOK_HEIGHT), 0), "rarmweld")
	weld(fighter, lookRoot, leftArm :: BasePart, CFrame.new(-1.5, -(1 + LOOK_HEIGHT), 0), "larmweld")
	weld(fighter, torso :: BasePart, root :: BasePart, CFrame.new(), "rootweld")
	weld(fighter, torso :: BasePart, lookRoot, CFrame.new(0, 1 + LOOK_HEIGHT, 0), "lookrootweld")
	buildHitPoints(fighter)

	-- El "lrp" se inclina hacia donde apuntas (como el original)
	table.insert(fighter.Connections, RunService.Stepped:Connect(function(_, dt)
		local lookWeld = fighter.Welds.lookrootweld
		if not lookWeld or not aimPart.Parent then
			return
		end
		local direction = fighter.Head.Position - aimPart.Position
		if direction.Magnitude < 0.01 then
			return
		end
		local relative = fighter.Root.CFrame:VectorToObjectSpace(direction.Unit)
		local velocity = fighter.Root.CFrame:VectorToObjectSpace(fighter.Root.AssemblyLinearVelocity)
		local tilt = if math.abs(velocity.X) > 5 then 0 else relative.X
		lookWeld.C0 = lookWeld.C0:Lerp(CFrame.new(0, 1 + LOOK_HEIGHT, 0) * CFrame.Angles(-relative.Y / 1.5, tilt / 1.5, 0), math.min(dt * 15, 1))
	end))
	table.insert(fighter.Connections, humanoid.Died:Connect(function()
		destroyFighter(fighter)
	end))
	table.insert(fighter.Connections, character:GetAttributeChangedSignal("Ragdoll"):Connect(function()
		if character:GetAttribute("Ragdoll") == true then
			destroyFighter(fighter)
		end
	end))
	table.insert(fighter.Connections, tool.AncestryChanged:Connect(function()
		if tool.Parent ~= character then
			destroyFighter(fighter)
		end
	end))

	local animTick = fighter.AnimTick
	task.spawn(playEquip, fighter, animTick)
	send(fighter, "init", HIT_POINT, config.Hitbox, config.HitParts or {})
end

function MeleeService.Unequip(tool: Tool)
	for _, fighter in fighters do
		if fighter.Tool == tool then
			destroyFighter(fighter)
		end
	end
end

-- Bloqueo y contraataque (lo llama DamageService.Apply antes de hacer daño)
function MeleeService.Defense(targetModel: Model, attackerCharacter: Model?, attacker: Player?, info: { [string]: any }): string?
	local fighter = byCharacter[targetModel]
	if not fighter or fighter.Destroyed or fighter.Humanoid.Health <= 0 then
		return nil
	end
	local now = os.clock()
	if now < fighter.ImmuneUntil then
		return "blocked"
	end
	if fighter.State == "block" and now < fighter.BlockUntil then
		task.spawn(blockSuccess, fighter)
		return "blocked"
	end
	if fighter.State == "counter" and now < fighter.CounterUntil and info.Melee and attackerCharacter then
		local attackerRoot = attackerCharacter:FindFirstChild("HumanoidRootPart")
		if attackerRoot and attackerRoot:IsA("BasePart") and (attackerRoot.Position - fighter.Head.Position).Magnitude <= fighter.Config.Counter.Range then
			counterSuccess(fighter, attackerCharacter, attacker)
			return "countered"
		end
	end
	return nil
end

function MeleeService.Start()
	if started then
		return
	end
	started = true
	-- DamageService pregunta aquí antes de hacer daño (bloqueo y contraataque)
	DamageService.MeleeDefense = MeleeService.Defense
	MeleeRemote.OnServerEvent:Connect(function(player: Player, action: unknown, a: unknown, b: unknown, c: unknown)
		local fighter = fighters[player]
		if not fighter then
			return
		end
		if action == "Swing" then
			task.spawn(swing, fighter)
		elseif action == "Action" then
			if a == "Block" then
				task.spawn(block, fighter)
			elseif a == "Counter" then
				task.spawn(counter, fighter)
			elseif a == "Kick" then
				task.spawn(kick, fighter, false)
			elseif a == "HeavyKick" then
				task.spawn(kick, fighter, true)
			end
		elseif action == "Hit" then
			if typeof(a) ~= "Instance" or typeof(b) ~= "Vector3" then
				return
			end
			local position = b :: Vector3
			if position.X ~= position.X or position.Magnitude > 1e6 then
				AntiCheatService.Flag(player, 5, "BadInput", "MeleeRemote")
				return
			end
			onHit(fighter, a :: Instance, position, if typeof(c) == "Vector3" then c :: Vector3 else Vector3.yAxis)
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		local fighter = fighters[player]
		if fighter then
			destroyFighter(fighter)
		end
	end)
end

return MeleeService
