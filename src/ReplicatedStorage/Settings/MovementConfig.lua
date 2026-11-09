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

	-- Primera persona: acercar con la rueda / el pellizco hasta el final (alejar sale).
	-- Adaptación de los scripts "put in startergui (f to unlock mouse)" y "Bobbing Camera":
	-- mismos valores de sensibilidad, suavizado, posición (cabeza + Offset), FOV y bobbing.
	-- Se ve tu cuerpo (menos la cabeza y lo que lleva en ella) con sus animaciones; el
	-- cuerpo gira con la cámara y el ratón queda en el centro (las armas apuntan al centro).
	FirstPerson = {
		Enabled = true,
		Keys = {}, -- sin tecla (se puede poner una, p. ej. { Enum.KeyCode.P })
		ZoomToEnter = true, -- acercar del todo con la rueda/pellizco entra; alejar sale
		FieldOfView = 90,
		Sensitivity = 0.2, -- como el original: más alto = más difícil mirar arriba/abajo
		Smoothness = 0.05,
		AngleSmoothing = 0.35, -- suavizado del giro por frame (a 60 FPS), como el original
		PitchLimit = 80, -- grados arriba/abajo
		Offset = Vector3.new(0, 0.8, 0), -- desde el centro de la cabeza
		Bobbing = true, -- el script "Bobbing Camera"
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
	-- Las animaciones las reproduce el Animator predeterminado de Roblox (AnimatorModule).
	-- Cuáles se usan se elige en Settings > AnimationsConfig; aquí solo se ajusta cómo.

	-- Velocidad (studs/s) a la que cada animación de locomoción va a velocidad 1; más
	-- rápido o más lento, el track se acelera o frena entre Min y MaxPlaybackSpeed
	ReferenceSpeed = {
		Walk = 14.5,
		Run = 16,
		Sprint = 25,
		Climb = 12,
		Swim = 14,
	},
	MinPlaybackSpeed = 0.4,
	MaxPlaybackSpeed = 2.2,

	-- Si una animación de locomoción falta o falla, se usa la primera de su lista que funcione
	Fallbacks = {
		Run = { "Walk" },
		Sprint = { "Run", "Walk" },
		Swim = { "Walk" },
		Climb = { "Walk" },
		Fall = { "Idle" },
		Jump = { "Fall", "Idle" },
		Sit = { "Idle" },
	},

	FadeTime = 0.18, -- transición entre animaciones de locomoción
	LoadTimeout = 4, -- s sin cargar (Length == 0) antes de dar una animación por fallida

	-- Ataques de armas (atributos AttackClip/AttackSpeed/AttackStamp del servidor)
	Attack = {
		FadeIn = 0.05,
		FadeOut = 0.18,
	},

	-- Muñecos con la etiqueta AnimatedNPC: cada cliente los anima hasta esta distancia
	OtherPlayersMaxDistance = 220,

	-- Detiene tracks Core ajenos en el personaje local (señal de que el script Animate
	-- predeterminado sigue activo). Desactívalo si tu juego usa tracks Core propios.
	StopForeignCoreTracks = true,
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
