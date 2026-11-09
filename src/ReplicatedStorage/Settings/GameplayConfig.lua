--[[
	GameplayConfig
	Tipo: ModuleScript
	Ruta: ReplicatedStorage > Settings > GameplayConfig

	Valores ajustables de las mecánicas de partida que comparten cliente y servidor:
	silbido, ruidos (sonido + indicador de dirección), huellas y visión del ciego.
	Las habilidades están en AbilitiesConfig, la física del dash en MovementConfig.Dash,
	las armas en WeaponsConfig y el audio en AudioConfig.

	Convenciones: distancias en studs, tiempos en segundos, ángulos en grados.
]]

local GameplayConfig = {}

--------------------------------------------------------------------------------
-- Silbido. Ya no hay tecla: el servidor hace silbar a todos los supervivientes cada
-- ForcedInterval segundos durante la partida (con aviso en el HUD antes).
-- Manual = true vuelve a permitir silbar a mano con Keys/GamepadKeys.
--------------------------------------------------------------------------------
GameplayConfig.Whistle = {
	Enabled = true,
	Manual = false,
	Cooldown = 4,
	Keys = {},
	GamepadKeys = {},
	TouchButton = false,
	Sound = "Whistle",
	Vfx = "WhistlePing",
	ForcedInterval = 30,
	ForcedRoles = { survivor = true }, -- roles obligados (el ciego no; con Fantasma tampoco)
	WarningTime = 3, -- segundos antes: aviso en el HUD y sonido
	-- Atributo del jugador con la hora del servidor del próximo silbido obligatorio
	DeadlineAttribute = "WhistleDeadline",
}

--------------------------------------------------------------------------------
-- Ruidos: los emite el servidor (NoiseService) y cada cliente los reproduce en 3D y
-- muestra un indicador en pantalla que apunta hacia donde salió el sonido.
--------------------------------------------------------------------------------
GameplayConfig.Noises = {
	-- Sound: clave de SoundLibrary.Sfx · Vfx: efecto en el origen · Icon: AssetIds.Images
	Dash = {
		Label = "Dash",
		Icon = "IconDash",
		Sound = "Dash",
		Vfx = "DashBurst",
		VfxDirection = "Back", -- el efecto sale hacia atrás de quien hizo el ruido
		HearingRange = 90, -- más lejos que esto no aparece indicador
		IndicatorDuration = 2.5,
		Color = Color3.fromRGB(120, 200, 255),
		BlindRevealTime = 2, -- el ciego ve el contorno de quien hizo el ruido durante esto
	},
	Whistle = {
		Label = "Whistle",
		Icon = "IconQuestion",
		Sound = "Whistle",
		Vfx = "WhistlePing",
		HearingRange = 160,
		IndicatorDuration = 3.2,
		Color = Color3.fromRGB(255, 220, 110),
		BlindRevealTime = 3,
	},
	Leap = {
		Label = "Jump",
		Icon = "IconSpring",
		Sound = "Leap",
		Vfx = "SpringJump",
		HearingRange = 90,
		IndicatorDuration = 2.5,
		Color = Color3.fromRGB(140, 240, 190),
		BlindRevealTime = 2,
	},
	-- Habilidades del ciego: los supervivientes las oyen y saben dónde está
	Reveal = {
		Label = "Sight",
		Icon = "IconQuestion",
		Sound = "Reveal",
		Vfx = "BlindVisionPulse",
		HearingRange = 200,
		IndicatorDuration = 3,
		Color = Color3.fromRGB(255, 110, 110),
		BlindRevealTime = 0,
	},
	Lunge = {
		Label = "Lunge",
		Icon = "IconQuestion",
		Sound = "Lunge",
		Vfx = "BlindRage",
		VfxDirection = "Back",
		HearingRange = 120,
		IndicatorDuration = 2.5,
		Color = Color3.fromRGB(255, 90, 90),
		BlindRevealTime = 0,
	},
	Scream = {
		Label = "Scream",
		Icon = "IconQuestion",
		Sound = "Scream",
		Vfx = "BlindVisionPulse",
		HearingRange = 160,
		IndicatorDuration = 3,
		Color = Color3.fromRGB(255, 80, 140),
		BlindRevealTime = 0,
	},
	Stomp = {
		Label = "Stomp",
		Icon = "IconQuestion",
		Sound = "Stomp",
		Vfx = "MaceSlam",
		HearingRange = 120,
		IndicatorDuration = 2.5,
		Color = Color3.fromRGB(255, 150, 80),
		BlindRevealTime = 0,
	},
	SelfDestruct = {
		Label = "Self-destruct!",
		Icon = "IconFire",
		Sound = "SelfDestructCharge",
		Vfx = "FireBurst",
		HearingRange = 200,
		IndicatorDuration = 5,
		Color = Color3.fromRGB(255, 70, 40),
		BlindRevealTime = 0,
	},
	Terminator = {
		Label = "Terminator",
		Icon = "IconQuestion",
		Sound = "Terminator",
		Vfx = "BlindVisionPulse",
		HearingRange = 400,
		IndicatorDuration = 3,
		Color = Color3.fromRGB(255, 40, 40),
		BlindRevealTime = 0,
	},
	-- Habilidades de supervivientes que hacen ruido
	Grapple = {
		Label = "Grapple",
		Icon = "IconQuestion",
		Sound = "Grapple",
		HearingRange = 90,
		IndicatorDuration = 2.5,
		Color = Color3.fromRGB(140, 220, 255),
		BlindRevealTime = 2,
	},
	Blink = {
		Label = "Blink",
		Icon = "IconQuestion",
		Sound = "Blink",
		Vfx = "PortalTravel",
		HearingRange = 80,
		IndicatorDuration = 2.5,
		Color = Color3.fromRGB(190, 140, 255),
		BlindRevealTime = 1.5,
	},
	-- Combate: cualquiera los oye y el ciego ve a quien los provoca
	Explosion = {
		Label = "Explosion",
		Icon = "IconQuestion",
		Sound = "Explosion",
		Vfx = "FireBurst",
		HearingRange = 220,
		IndicatorDuration = 3,
		Color = Color3.fromRGB(255, 120, 40),
		BlindRevealTime = 1,
	},
	Gunshot = {
		Label = "Gunshot",
		Icon = "IconQuestion",
		Sound = "Shotgun",
		HearingRange = 200,
		IndicatorDuration = 2.5,
		Color = Color3.fromRGB(255, 230, 140),
		BlindRevealTime = 2,
	},
	CrownSteal = {
		Label = "Crown stolen!",
		Icon = "IconQuestion",
		Sound = "CrownSteal",
		Vfx = "VictoryConfetti",
		HearingRange = 400,
		IndicatorDuration = 3,
		Color = Color3.fromRGB(255, 205, 60),
		BlindRevealTime = 1,
	},
	-- Sound-o-meter: marca que ve el ciego cerca de un superviviente ruidoso. El alcance,
	-- la opacidad y el tamaño dependen de cuánto ruido hace (GameplayConfig.NoiseMeter)
	Rustle = {
		Label = "Noise",
		Icon = "IconQuestion",
		HearingRange = 120, -- lo recalcula NoiseMeterService con el nivel de ruido
		IndicatorDuration = 1.6,
		Color = Color3.fromRGB(255, 220, 110),
		BlindRevealTime = 0,
		BlindOnly = true, -- solo lo reciben los ciegos
	},
}

--------------------------------------------------------------------------------
-- Sound-o-meter: cada superviviente (no ciego) tiene un nivel de ruido de 0 a 100
-- (atributo NoiseLevel del jugador, lo calcula el servidor en NoiseMeterService).
--   · TODO hace ruido, por poco que sea. Moverse (hasta girar sobre ti mismo) lo sube
--     hasta un mínimo según la velocidad; un emote también mantiene un mínimo.
--   · Las acciones lo suben de golpe (Impulses): saltar, aterrizar, dash, slide, atacar,
--     bloquear, sacar el arma, usar habilidades, recoger monedas, recibir golpes...
--   · Baja solo cuando dejas de hacer ruido.
-- Los ciegos cercanos ven marcas de sonido (Noises.Rustle) con más alcance, más
-- frecuencia y más intensidad cuanto más alto es el nivel.
--------------------------------------------------------------------------------
GameplayConfig.NoiseMeter = {
	Enabled = true,
	Attribute = "NoiseLevel",
	Max = 100,
	-- Ruido mínimo mientras te mueves (por velocidad horizontal, studs/s)
	Movement = {
		{ Speed = 0.05, Level = 0 }, -- quieto del todo
		{ Speed = 0.6, Level = 5 }, -- moverse un pelo ya suena
		{ Speed = 3, Level = 12 }, -- andando despacio
		{ Speed = 10, Level = 28 }, -- andando
		{ Speed = 18, Level = 45 }, -- corriendo
		{ Speed = 24, Level = 65 }, -- esprintando
	},
	TurnLevel = 4, -- girar sobre ti mismo (más de TurnSpeed grados/s)
	TurnSpeed = 60,
	EmoteLevel = 22, -- mientras haces un emote
	RiseSpeed = 55, -- puntos/s al subir hacia el mínimo de movimiento
	Decay = 14, -- puntos/s al bajar
	DecayDelay = 0.6, -- s tras un impulso antes de empezar a bajar
	-- Subidas de golpe (claves de GameplayConfig.Noises o acciones propias)
	Impulses = {
		Jump = 14,
		Step = 4, -- aterrizar de un salto normal
		Land = 12, -- caída fuerte
		Equip = 6, -- sacar o guardar el arma
		Ability = 12, -- cualquier habilidad (las ruidosas suman además su ruido)
		Block = 8,
		Hurt = 15, -- recibir un golpe
		Coin = 5, -- recoger una moneda
		Slide = 18,
		Attack = 16,
		Dash = 30,
		Whistle = 55,
		Leap = 30,
		Grapple = 22,
		Blink = 20,
		Gunshot = 45,
		Explosion = 40,
		SelfDestruct = 60,
	},
	-- Marcas para los ciegos
	PulseMinLevel = 15, -- por debajo no hay marcas
	PulseInterval = { Quiet = 1.8, Loud = 0.45 }, -- s entre marcas (según el nivel)
	PulseRange = { Quiet = 25, Loud = 130 }, -- studs de alcance (según el nivel)
	RevealLevel = 85, -- desde aquí, además, el ciego ve tu contorno un momento
	RevealTime = 0.8,
	-- Textos del medidor (el primero cuyo Level supera el nivel actual)
	States = {
		{ Level = 20, Text = "SILENT", Color = Color3.fromRGB(110, 230, 140) },
		{ Level = 45, Text = "QUIET", Color = Color3.fromRGB(196, 255, 90) },
		{ Level = 70, Text = "NOISY", Color = Color3.fromRGB(255, 205, 60) },
		{ Level = 90, Text = "LOUD!", Color = Color3.fromRGB(255, 140, 50) },
		{ Level = 101, Text = "VERY LOUD!", Color = Color3.fromRGB(255, 70, 70) },
	},
}

--------------------------------------------------------------------------------
-- Catch: en los modos de atrapar (ModesConfig.Modes.<Id>.Catch) se atrapa con un clic
-- al vacío (no sobre un botón), un toque en el mundo o RT. El servidor comprueba el
-- alcance con la hitbox con lag compensation (LagCompensation) y aplica la regla del
-- modo como si fuera un golpe (Tag: pasarla · King: robar la corona).
--------------------------------------------------------------------------------
GameplayConfig.Catch = {
	Cooldown = 1.1,
	AnimationSpeed = 1, -- la animación está en AnimationsConfig.Catch
	Range = 6.5, -- studs por delante (centro a centro)
	CloseRange = 3.2, -- tan cerca cuenta aunque esté a un lado
	MinDot = 0.25, -- cono por delante (coseno del ángulo)
	Knockback = 14,
	GamepadKey = Enum.KeyCode.ButtonR2,
	Sound = "PunchSwing",
}

-- El aspecto (flecha, icono, texto) está en StarterGui > SoundIndicatorGui > Templates.
GameplayConfig.SoundIndicator = {
	RingRadius = 0.26, -- radio del anillo alrededor del centro (fracción del lado menor de la pantalla)
	LabelInset = 46, -- píxeles entre la flecha y la etiqueta (hacia el centro)
	MinAlpha = 0.25, -- opacidad mínima para los sonidos lejanos
	MaxIndicators = 8,
}

--------------------------------------------------------------------------------
-- Huellas: los jugadores en partida dejan huellas al caminar. Cada cliente las dibuja
-- localmente a partir de la posición replicada (no gastan red).
--------------------------------------------------------------------------------
GameplayConfig.Footprints = {
	Enabled = true,
	Stride = 2.4, -- studs entre huella y huella
	FootOffset = 0.45, -- separación lateral de cada pie
	MinSpeed = 2, -- velocidad horizontal mínima para dejar huellas
	Lifetime = 9,
	FadeTime = 3, -- los últimos segundos se desvanecen
	MaxPrints = 180, -- huellas simultáneas como máximo (se reciclan las más viejas)
	Size = Vector3.new(0.45, 0.04, 0.85),
	-- Aspecto para supervivientes y espectadores
	Color = Color3.fromRGB(45, 38, 32),
	Transparency = 0.35,
	-- Aspecto para el ciego (se ven en la oscuridad con un Highlight de BlindVision)
	BlindColor = Color3.fromRGB(120, 200, 255),
	UpdateInterval = 0.1,
}

--------------------------------------------------------------------------------
-- Visión del ciego. Todo se dibuja con Highlights, lo único que se ve con la
-- oscuridad total. Roblox dibuja como mucho 31 Highlights a la vez: el reparto de
-- abajo (14 + 12 + huellas + anillo + propio) queda por debajo de ese límite.
--------------------------------------------------------------------------------
GameplayConfig.BlindVision = {
	Darkness = { Brightness = -1, Saturation = -1 },

	AutoPulse = { Enabled = true, Interval = 3, Range = 34 }, -- eco del rol: el ciego lo hace solo
	-- El eco sale del suelo del mapa bajo el ciego (raycast hacia abajo), no de sus pies,
	-- para que no tape lo que hay debajo al saltar. La visión total es una habilidad.
	EchoGroundRay = 500, -- studs hacia abajo para buscar el suelo
	TeammateOutline = Color3.fromRGB(110, 255, 170), -- compañeros de equipo (siempre visibles)
	MarkedOutline = Color3.fromRGB(255, 40, 40), -- enemigos marcados por Terminator
	WaveSpeed = 90, -- studs/s a los que avanza la onda
	FadeTime = 1.6, -- lo revelado se desvanece en este tiempo

	MaxGeometryHighlights = 14, -- objetos del mapa revelados a la vez (agrupados por modelo)
	MaxPlayerHighlights = 12,
	MaxQueryParts = 400,

	GeometryOutline = Color3.fromRGB(170, 215, 255),
	GeometryFill = Color3.fromRGB(70, 110, 160),
	GeometryFillTransparency = 0.82,

	PlayerOutline = Color3.fromRGB(255, 255, 255),
	PlayerFill = Color3.fromRGB(200, 220, 255),
	NoiseOutline = Color3.fromRGB(255, 90, 90), -- jugadores revelados por un ruido
	SightOutline = Color3.fromRGB(190, 120, 255), -- jugadores revelados por Visión total (True Sight)

	ProximityRange = 9, -- los jugadores más cerca que esto se intuyen siempre (contorno tenue)
	ProximityTransparency = 0.7,

	SelfOutline = true, -- contorno tenue del propio personaje
	RingEnabled = true, -- anillo que se expande con cada eco
	RingColor = Color3.fromRGB(170, 215, 255),
	FootprintHighlight = true,
	HideNameTags = true, -- oculta nombres y vida sobre las cabezas mientras está ciego
}

return GameplayConfig
