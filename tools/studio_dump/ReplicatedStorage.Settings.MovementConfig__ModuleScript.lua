--[[
	MovementConfig
	Tipo: ModuleScript
	Ruta: ReplicatedStorage > Settings > MovementConfig

	Configuración central del sistema de movimiento personalizado (exclusivo R6).
	Los módulos solo LEEN estos valores: puedes ajustar el comportamiento sin tocar la lógica.

	Convenciones:
	  · Ángulos en GRADOS, distancias en studs, tiempos en segundos.
	  · "...Responsiveness": constante de suavizado exponencial en 1/s.
	    Más alto = responde más rápido. math.huge = sin suavizado (instantáneo).
]]

local AnimationsConfig = require(script.Parent:WaitForChild("AnimationsConfig"))

local MovementConfig = {}

--------------------------------------------------------------------------------
-- Teclas
--------------------------------------------------------------------------------
MovementConfig.Keys = {
	-- Ctrl solo se pulsa (alterna), así no choca con los atajos Ctrl+tecla de Studio
	ShiftLock = { Enum.KeyCode.LeftControl, Enum.KeyCode.RightControl },
	ShiftLockGamepad = { Enum.KeyCode.ButtonR3 },
	-- Correr con Shift: con Ctrl, Studio se quedaba Ctrl+A/D/S (seleccionar, duplicar,
	-- guardar) y el personaje no giraba ni se movía al soltar
	Sprint = { Enum.KeyCode.LeftShift },
	SprintGamepad = { Enum.KeyCode.ButtonL3 },
	Walk = { Enum.KeyCode.LeftAlt }, -- mantener para caminar en lugar de correr
	-- El dash es parte del movimiento (no una habilidad). La tecla la enlaza
	-- AbilitiesClient, que valida energía y cooldown y avisa al servidor (ruido).
	Dash = { Enum.KeyCode.E },
	DashGamepad = { Enum.KeyCode.ButtonB },
	-- Deslizarse (también lo enlaza AbilitiesClient)
	Slide = { Enum.KeyCode.C },
	SlideGamepad = { Enum.KeyCode.ButtonY },
}

--------------------------------------------------------------------------------
-- Movimiento
--------------------------------------------------------------------------------
MovementConfig.Movement = {
	-- Si es false, el controlador no escribe Humanoid.WalkSpeed (solo detecta estados).
	ManageWalkSpeed = true,

	WalkSpeed = 8,
	RunSpeed = 16, -- velocidad por defecto
	SprintSpeed = 25,
	SwimSpeed = 14,

	SprintEnabled = true,
	SprintMode = "Hold", -- teclado: "Hold" (mantener) o "Toggle" (alternar)
	GamepadSprintMode = "Toggle", -- los botones táctiles siempre alternan
	ToggleSprintCancelOnStop = true, -- el sprint alternado se cancela al dejar de moverse
	KeepSprintToggleOnRespawn = false,
	SprintMaxAngle = 60, -- con Shift Lock: ángulo máx. entre dirección de movimiento y mirada
	SprintRequiresGround = true, -- no se puede EMPEZAR a esprintar en el aire

	-- Multiplicadores direccionales (solo con Shift Lock, cuando el personaje mira a la cámara)
	BackwardSpeedMultiplier = 0.75,
	StrafeSpeedMultiplier = 0.9,

	-- Rampa de WalkSpeed entre marchas (studs/s²). Arrancar desde parado es inmediato.
	Acceleration = 70,
	Deceleration = 90,

	-- Impulso: al empezar a moverte caminas (WalkSpeed) y, tras moverte un poco,
	-- aceleras solo hasta RunSpeed. Solo cuenta el movimiento real (no contra una pared).
	Momentum = {
		Enabled = true,
		RunAfterTime = 0.6, -- segundos moviéndote antes de empezar a acelerar hacia correr
		Acceleration = 20, -- studs/s² de la rampa Walk → Run (más bajo = transición más larga)
		ResetAfterStopTime = 0.25, -- parado más de esto, vuelves a empezar caminando
		ResetTurnAngle = nil, -- grados; un giro más brusco que esto reinicia el impulso (nil = desactivado)
		SprintSkipsMomentum = true, -- true: la tecla de sprint funciona aunque aún estés caminando
	},

	AnalogWalkThreshold = 0.5, -- stick/joystick por debajo de esta magnitud = caminar
	IdleSpeedThreshold = 0.6, -- velocidad horizontal mínima para dejar de estar en Idle
	DirectionHysteresis = 12, -- grados extra antes de cambiar de dirección (evita parpadeos)

	Landing = {
		MinAirTime = 0.15, -- tiempo mínimo en el aire para contar un aterrizaje
		MinImpactSpeed = 20, -- velocidad vertical (studs/s) con intensidad 0
		MaxImpactSpeed = 110, -- velocidad vertical con intensidad 1
		StateDuration = 0.22, -- duración del estado "Land"
		HardLandingIntensity = 0.65, -- a partir de aquí se aplica ralentización
		HardLandingSpeedMultiplier = 0.55,
		HardLandingSlowdownTime = 0.3,
	},

	TouchSprintButton = true, -- botón táctil de sprint en móviles (ContextActionService)
}

--------------------------------------------------------------------------------
-- Dash (cualquier jugador, en cualquier dirección)
--------------------------------------------------------------------------------
-- Parte del movimiento de todos los jugadores (tecla E). Solo tiene Cooldown. El
-- servidor lo valida para el ruido (AbilityService).
MovementConfig.Dash = {
	Enabled = true,
	Cooldown = 3,
	Sound = "Dash",
	Vfx = "DashBurst",
	Noise = "Dash",
	Speed = 95, -- studs/s al empezar
	Duration = 0.3, -- segundos de impulso
	EndSpeedFraction = 0.45, -- velocidad final = Speed * esto (evita un frenazo brusco)
	ForceFactor = 2500, -- fuerza máxima = masa del personaje * esto (no lanza a otros jugadores)
	AllowInAir = true,
	-- Sin Shift Lock el personaje gira hacia la dirección del dash y usa la animación frontal.
	-- Con Shift Lock mantiene la mirada y usa la animación de esa dirección (izq./der./atrás).
	FaceDirectionWithoutShiftLock = true,
	FieldOfViewKick = 12, -- grados extra de FOV durante el dash
	Animation = {
		Clips = {
			-- Se cambian en AnimationsConfig.Dash
			Forward = AnimationsConfig.Dash.Forward, -- se alternan
			Back = AnimationsConfig.Dash.Back,
			Left = AnimationsConfig.Dash.Left,
			Right = AnimationsConfig.Dash.Right,
		},
		Speed = 1.3,
		FadeIn = 0.04,
		FadeOut = 0.22,
		-- Los clips de dash desplazan el torso varios studs; aquí se reduce ese desplazamiento
		-- porque el movimiento real ya lo hace la física.
		RootTranslationScale = 0.3,
		Mask = "Full",
	},
}

--------------------------------------------------------------------------------
-- Slide (tecla C): deslizamiento por el suelo hacia donde te mueves. Usa la física del
-- dash (DashController) con otros valores y la animación AnimationsConfig.Slide.
-- No hace ruido (a diferencia del dash).
--------------------------------------------------------------------------------
MovementConfig.Slide = {
	Enabled = true,
	Cooldown = 1.5,
	Speed = 42, -- studs/s al empezar
	Duration = 0.65,
	EndSpeedFraction = 0.35,
	RequiresGround = true,
	FieldOfViewKick = 6,
	Animation = {
		Clip = AnimationsConfig.Slide,
		Speed = 1,
		FadeIn = 0.06,
		FadeOut = 0.2,
		RootTranslationScale = 1, -- el clip baja el torso hacia el suelo
		Mask = "Full",
	},
}

--------------------------------------------------------------------------------
-- Shift Lock personalizado
--------------------------------------------------------------------------------
MovementConfig.ShiftLock = {
	Enabled = true,
	StartActive = false,
	KeepStateOnRespawn = true,

	ShoulderOffset = Vector3.new(1.75, 0.35, 0), -- X = derecha, Y = arriba, Z = atrás
	TransitionResponsiveness = 12, -- velocidad de la transición de cámara/offset

	-- AlignOrientation que orienta el personaje hacia la cámara
	RotationResponsiveness = 45, -- 5–200
	MaxTorque = math.huge,

	AllowWhileSeated = false, -- la rotación forzada pelearía con el asiento
	AllowWhileClimbing = false, -- girar en una escalera hace caer al personaje
	AllowWhileSwimming = true,

	TouchButton = true, -- botón táctil "Lock" en móviles
	DisableDefaultMouseLock = true, -- intenta Player.DevEnableMouseLock = false
}

--------------------------------------------------------------------------------
-- Cámara
--------------------------------------------------------------------------------
MovementConfig.Camera = {
	-- FieldOfView, las sensibilidades, SprintFieldOfViewBoost, LandingDip y Effects los
	-- cambia SettingsClient según los Ajustes del jugador.
	FieldOfView = 70,
	SprintFieldOfViewBoost = 6,
	Effects = true, -- false: sin zoom al esprintar/dash ni golpe al aterrizar
	FieldOfViewResponsiveness = 8,

	MouseSensitivity = Vector2.new(0.32, 0.26), -- grados por píxel (ya incluye el ajuste del jugador)
	GamepadSensitivity = Vector2.new(250, 170), -- grados por segundo con el stick al máximo
	GamepadDeadzone = 0.14,
	GamepadExponent = 1.6, -- curva de respuesta del stick (1 = lineal)
	TouchSensitivity = Vector2.new(0.4, 0.32), -- grados por píxel arrastrado
	TouchZoomSpeed = 0.04, -- studs por píxel de pellizco
	InvertY = false,

	RotationResponsiveness = 40, -- suavizado de yaw/pitch (math.huge = respuesta cruda)
	FollowResponsiveness = 35, -- seguimiento horizontal del personaje
	VerticalFollowResponsiveness = 18, -- seguimiento vertical (suaviza saltos y escalones)
	SnapDistance = 30, -- si el foco se aleja más que esto (teletransporte) se reposiciona sin suavizado

	Height = 1.5, -- altura del foco sobre el HumanoidRootPart
	Distance = 11,
	MinDistance = 2.5,
	MaxDistance = 26,
	ZoomStep = 2,
	ZoomResponsiveness = 14,
	ShiftLockDistance = nil, -- número para forzar una distancia con Shift Lock; nil = mantener

	PitchMin = -75, -- mirando hacia abajo
	PitchMax = 65, -- mirando hacia arriba
	InitialPitch = -12,
	ResetOrientationOnRespawn = false,

	-- Si otro script cambia CameraType, el controlador lo vuelve a poner en Scriptable.
	-- Para cinemáticas usa CameraController.Suspend(token, true) en vez de cambiar CameraType.
	EnforceScriptable = true,

	Collision = {
		Enabled = true,
		Radius = 0.3,
		MinDistance = 0.6,
		RecoverResponsiveness = 6, -- velocidad con la que la cámara vuelve tras un obstáculo
		IgnoreCharacters = true, -- los personajes de jugadores no empujan la cámara
		IgnoreTransparencyAbove = 0.95,
		IgnoreAttribute = "CameraIgnore", -- BasePart con este atributo = true no bloquea la cámara
	},

	FadeCharacter = {
		Enabled = true,
		StartDistance = 2.2,
		EndDistance = 1.0,
	},

	LandingDip = {
		Enabled = true,
		Amount = 0.35, -- studs de caída de la cámara con intensidad 1
		Frequency = 12, -- rad/s del muelle críticamente amortiguado
	},

	HideMouseIconWhenLocked = true, -- el punto central sustituye al cursor
}

--------------------------------------------------------------------------------
-- Punto central
--------------------------------------------------------------------------------
MovementConfig.Crosshair = {
	Enabled = true,
	AlwaysVisible = false,
	Size = 0.01, -- lado del punto, fracción del alto de la pantalla (solo si falta el GUI de StarterGui)
	Color = Color3.fromRGB(255, 255, 255),
	Transparency = 0.05,
	StrokeEnabled = true,
	StrokeColor = Color3.fromRGB(0, 0, 0),
	StrokeThickness = 0.17, -- grosor del borde, fracción del lado del punto
	StrokeTransparency = 0.45,
	FadeInTime = 0.14,
	FadeOutTime = 0.1,
	HiddenScale = 0.4, -- escala inicial/final de la animación de aparición
	DisplayOrder = 10,
}

--------------------------------------------------------------------------------
-- Animaciones
--------------------------------------------------------------------------------
MovementConfig.Animation = {
	-- "Procedural": las animaciones se generan en Luau sobre los Motor6D de R6. Caminar y
	--   correr usan los clips de Animation.Clips (KeyframeSequences leídos directamente,
	--   sin publicar); el resto (idle, salto, caída, nadar…) es procedural.
	-- "Asset": se reproducen AnimationTracks con los IDs de Assets (ver más abajo).
	Mode = "Procedural",

	-- Clips de locomoción. Son KeyframeSequences guardados en ReplicatedStorage (FolderPath).
	-- No hace falta publicarlos: KeyframeClip los muestrea y escribe Motor6D.Transform.
	Clips = {
		Enabled = true,
		FolderPath = AnimationsConfig.ClipFolder, -- ruta dentro de ReplicatedStorage
		-- Los clips se cambian en AnimationsConfig.Locomotion
		Walk = { Name = AnimationsConfig.Locomotion.Walk, CycleLength = 7 }, -- studs recorridos por ciclo completo (2 pasos)
		Run = { Name = AnimationsConfig.Locomotion.Run, CycleLength = 10, SprintCycleLength = 12.5 },
		-- true: el clip de caminar/correr hacia delante se usa en todas las direcciones
		-- (de lado y hacia atrás con Shift Lock), sin la zancada lateral procedural ni el
		-- ciclo invertido al retroceder.
		ForwardForAllDirections = true,
		-- Solo si ForwardForAllDirections = false: 0 = solo clips; 1 = de lado se usa la
		-- zancada lateral procedural
		LateralBlend = 1,
	},

	-- Acciones de un solo disparo que se superponen a la locomoción (ataques de armas).
	-- El dash tiene su propia configuración en MovementConfig.Dash.Animation.
	Actions = {
		Attack = {
			FadeIn = 0.05,
			FadeOut = 0.18,
			RootTranslationScale = 0.5,
			-- "UpperBody": parado usa el clip entero; corriendo, las piernas siguen caminando
			Mask = "UpperBody",
		},
	},

	-- Las poses procedurales (Motor6D.Transform) NO se replican. Cada cliente anima
	-- localmente a los demás jugadores R6 a partir de su física replicada.
	AnimateOtherPlayers = true,
	OtherPlayersMaxDistance = 220,

	-- Cede las articulaciones a AnimationTracks del juego (combate, emotes…) que se
	-- estén reproduciendo con prioridad >= ForeignTrackMinPriority.
	YieldToForeignTracks = true,
	ForeignTrackMinPriority = Enum.AnimationPriority.Action,
	YieldJoints = { "Root", "Neck", "RightShoulder", "LeftShoulder", "RightHip", "LeftHip" },
	YieldResponsiveness = 14,

	-- Detiene tracks Core ajenos en el personaje local (señal de que el script Animate
	-- predeterminado sigue activo). Desactívalo si tu juego usa tracks Core propios.
	StopForeignCoreTracks = true,

	-- Inclinación dinámica por aceleración (Motor6D.C0). Funciona en ambos modos.
	Lean = {
		Enabled = true,
		MaxAngle = 8,
		AccelerationFactor = 0.035, -- grados por stud/s²
		RollMultiplier = 0.8, -- inclinación lateral en curvas
		MaxAcceleration = 400,
		VelocitySmoothing = 10,
		Responsiveness = 9,
		AirMultiplier = 0.35,
		HeadStabilization = 0.7, -- 0 = la cabeza sigue al torso, 1 = la cabeza se mantiene recta
	},

	-- Modo "Asset". IDs VERIFICADOS (API de Roblox, creador "Roblox", UserId 1, AssetTypeId 24):
	-- son las animaciones R6 clásicas del script Animate R6 y Roblox permite usarlas en
	-- cualquier experiencia. Deja Id = "" para los estados sin animación: se usará AssetFallbacks.
	-- Si sustituyes un ID por uno propio, la animación debe pertenecer al dueño de la experiencia.
	-- Los estados que comparten un mismo ID comparten track (prioridad/bucle del primero).
	Assets = {
		Idle = { Id = "rbxassetid://180435571", Priority = Enum.AnimationPriority.Idle, Looped = true },
		Walk = { Id = "rbxassetid://180426354", Priority = Enum.AnimationPriority.Movement, Looped = true, ReferenceSpeed = 14.5 },
		Run = { Id = "", Priority = Enum.AnimationPriority.Movement, Looped = true, ReferenceSpeed = 16 },
		Sprint = { Id = "", Priority = Enum.AnimationPriority.Movement, Looped = true, ReferenceSpeed = 25 },
		BackwardWalk = { Id = "", Priority = Enum.AnimationPriority.Movement, Looped = true, ReferenceSpeed = 8 },
		BackwardRun = { Id = "", Priority = Enum.AnimationPriority.Movement, Looped = true, ReferenceSpeed = 16 },
		StrafeLeft = { Id = "", Priority = Enum.AnimationPriority.Movement, Looped = true, ReferenceSpeed = 14 },
		StrafeRight = { Id = "", Priority = Enum.AnimationPriority.Movement, Looped = true, ReferenceSpeed = 14 },
		Jump = { Id = "rbxassetid://125750702", Priority = Enum.AnimationPriority.Movement, Looped = false },
		Fall = { Id = "rbxassetid://180436148", Priority = Enum.AnimationPriority.Movement, Looped = true },
		Land = { Id = "", Priority = Enum.AnimationPriority.Action, Looped = false },
		Climb = { Id = "rbxassetid://180436334", Priority = Enum.AnimationPriority.Movement, Looped = true, ReferenceSpeed = 12 },
		Swim = { Id = "", Priority = Enum.AnimationPriority.Movement, Looped = true, ReferenceSpeed = 14 },
		SwimIdle = { Id = "", Priority = Enum.AnimationPriority.Movement, Looped = true },
		Seated = { Id = "rbxassetid://178130996", Priority = Enum.AnimationPriority.Movement, Looped = true },
	},
	AssetFallbacks = {
		Run = { "Walk" },
		Sprint = { "Run", "Walk" },
		BackwardWalk = { "Walk" },
		BackwardRun = { "BackwardWalk", "Run", "Walk" },
		StrafeLeft = { "Walk" },
		StrafeRight = { "Walk" },
		Swim = { "Walk" },
		SwimIdle = { "Idle" },
		Climb = { "Walk" },
	},
	ReverseFallbackForBackward = true, -- reproduce Walk/Run al revés para andar hacia atrás
	FadeTime = 0.18,
	MinPlaybackSpeed = 0.4,
	MaxPlaybackSpeed = 2.2,
	AssetLoadTimeout = 4, -- s sin cargar (Length == 0) antes de considerar fallido un asset

	-- Modo "Procedural"
	Procedural = {
		DirectionResponsiveness = 12,
		ModeBlendResponsiveness = 14, -- suelo / aire / escalar / nadar / sentado
		MoveBlendResponsiveness = 10, -- idle ↔ locomoción
		AirBlendResponsiveness = 9, -- salto ↔ caída
		HeadStabilization = 0.6,
		BackwardLeanScale = 0.45,
		AirVerticalBlendRange = 18,

		Idle = {
			BreathPeriod = 3.6,
			BreathAmount = 0.035,
			ArmOut = 4,
			ArmBreath = 1.5,
			ArmForward = 2,
			SwayAngle = 1.2,
			SwayPeriod = 7,
			HeadDrift = 2.5,
			LegStance = 2,
		},

		-- Perfiles interpolados según la velocidad real (WalkSpeed → RunSpeed → SprintSpeed)
		Gaits = {
			Walk = { LegSwing = 32, ArmSwing = 24, ArmOut = 4, ArmForward = 0, Bob = 0.08, Lean = 3, SideLean = 3, Twist = 5, CycleLength = 7 },
			Run = { LegSwing = 50, ArmSwing = 52, ArmOut = 7, ArmForward = 8, Bob = 0.16, Lean = 7, SideLean = 5, Twist = 8, CycleLength = 9.5 },
			Sprint = { LegSwing = 60, ArmSwing = 70, ArmOut = 9, ArmForward = 14, Bob = 0.22, Lean = 13, SideLean = 6, Twist = 9, CycleLength = 11.5 },
		},

		Strafe = {
			SideSwingScale = 0.8,
			CrossLimit = 5, -- grados máximos que una pierna puede cruzar hacia la otra
			StanceWidth = 6, -- apertura extra de las piernas al moverse lateralmente
			ArmSwingScale = 0.4,
		},

		Jump = { ArmRaise = 135, ArmOut = 18, LegForward = 22, LegBack = 12, TorsoLeanBack = 5, HeadPitch = 6 },

		Fall = {
			ArmOut = 100,
			ArmForward = 15,
			Flail = 9,
			FlailSpeed = 9,
			LegSpread = 9,
			LegForward = 8,
			LegKick = 14,
			KickSpeed = 7,
			TorsoLean = 4,
			HeadPitch = 4,
			BuildUpTime = 0.35,
			BuildUpSpeed = 5, -- velocidad de caída a partir de la cual crece la intensidad
		},

		Land = {
			Drop = 0.42, -- studs que baja el torso con intensidad 1
			Lean = 12,
			ArmForward = 25,
			ArmOut = 16,
			HeadPitch = 10,
			AttackTime = 0.05,
			Duration = 0.38,
			MovingScale = 0.45, -- reducción del efecto si se aterriza corriendo
			MinAmount = 0.25, -- intensidad mínima visible en aterrizajes suaves
		},

		Climb = { ArmBase = 150, ArmSwing = 26, ArmOut = 8, LegBase = 22, LegSwing = 28, CycleLength = 4, Lean = 6, HeadPitch = 10, Bob = 0.05 },

		Swim = {
			Lean = 55,
			BodyRoll = 8,
			ArmOut = 10,
			LegKick = 18,
			KickFrequency = 2,
			CycleLength = 8,
			IdleLean = 10,
			IdleBob = 0.06,
			IdleArmForward = 25,
			IdleArmOut = 55,
			IdleArmSweep = 14,
			IdleLegKick = 10,
			IdlePeriod = 1.8,
		},

		Sit = { LegAngle = 90, LegSpread = 2, ArmForward = 12, ArmOut = 4 },

		Tool = { Enabled = true, ArmAngle = 90, Swing = 6, Responsiveness = 12 },
	},
}

--------------------------------------------------------------------------------
-- Velocidad por rol y efectos (atributos del personaje que pone el servidor y que
-- multiplican la velocidad; los leen MovementController y AntiCheatService):
--   RoleSpeedMultiplier (el ciego es más rápido) · MovementSpeedMultiplier (adrenalina,
--   parry) · SlowMultiplier (grito) · StunnedUntil (hora del servidor: no te mueves)
--------------------------------------------------------------------------------
MovementConfig.SpeedAttributes = { "RoleSpeedMultiplier", "MovementSpeedMultiplier", "SlowMultiplier", "CombatSpeedMultiplier" }
MovementConfig.StunAttribute = "StunnedUntil"
MovementConfig.LockAttribute = "MovementLocked" -- true: no te mueves (autodestrucción cargando)
MovementConfig.FreezeAttribute = "Frozen" -- true: congelado mientras todos cargan el mapa

--------------------------------------------------------------------------------
-- Depuración
--------------------------------------------------------------------------------
MovementConfig.Debug = {
	PrintStateChanges = false,
}

return MovementConfig
