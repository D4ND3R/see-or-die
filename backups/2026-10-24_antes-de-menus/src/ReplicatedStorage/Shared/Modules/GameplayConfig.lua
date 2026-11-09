--[[
	GameplayConfig
	Tipo: ModuleScript
	Ruta: ReplicatedStorage > Shared > Modules > GameplayConfig

	Valores ajustables de las mecánicas de partida que comparten cliente y servidor:
	silbido, ruidos (sonido + indicador de dirección), huellas y visión del ciego.
	Las habilidades están en AbilitiesConfig, la física del dash en MovementConfig.Dash,
	las armas en WeaponsConfig y el audio en AudioConfig.

	Convenciones: distancias en studs, tiempos en segundos, ángulos en grados.
]]

local GameplayConfig = {}

--------------------------------------------------------------------------------
-- Silbido. Cualquiera puede silbar con la tecla; los que no son el ciego están
-- OBLIGADOS a silbar: si pasan ForcedInterval segundos sin hacerlo durante la partida,
-- el servidor silba por ellos (silbar a mano reinicia la cuenta).
--------------------------------------------------------------------------------
GameplayConfig.Whistle = {
	Enabled = true,
	Cooldown = 4,
	Keys = { Enum.KeyCode.F },
	GamepadKeys = { Enum.KeyCode.ButtonY },
	TouchButton = true,
	Sound = "Whistle",
	Vfx = "WhistlePing",
	ForcedInterval = 10,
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
		Label = "Silbido",
		Icon = "IconWhistle",
		Sound = "Whistle",
		Vfx = "WhistlePing",
		HearingRange = 160,
		IndicatorDuration = 3.2,
		Color = Color3.fromRGB(255, 220, 110),
		BlindRevealTime = 3,
	},
	Leap = {
		Label = "Salto",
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
		Label = "Visión",
		Icon = "IconVision",
		Sound = "Reveal",
		Vfx = "BlindVisionPulse",
		HearingRange = 200,
		IndicatorDuration = 3,
		Color = Color3.fromRGB(255, 110, 110),
		BlindRevealTime = 0,
	},
	Lunge = {
		Label = "Embestida",
		Icon = "IconBlindfold",
		Sound = "Lunge",
		Vfx = "BlindRage",
		VfxDirection = "Back",
		HearingRange = 120,
		IndicatorDuration = 2.5,
		Color = Color3.fromRGB(255, 90, 90),
		BlindRevealTime = 0,
	},
	Scream = {
		Label = "Grito",
		Icon = "IconSonar",
		Sound = "Scream",
		Vfx = "BlindVisionPulse",
		HearingRange = 160,
		IndicatorDuration = 3,
		Color = Color3.fromRGB(255, 80, 140),
		BlindRevealTime = 0,
	},
	Stomp = {
		Label = "Pisotón",
		Icon = "IconMountains",
		Sound = "Stomp",
		Vfx = "MaceSlam",
		HearingRange = 120,
		IndicatorDuration = 2.5,
		Color = Color3.fromRGB(255, 150, 80),
		BlindRevealTime = 0,
	},
	SelfDestruct = {
		Label = "¡Autodestrucción!",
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
		Icon = "IconTarget",
		Sound = "Terminator",
		Vfx = "BlindVisionPulse",
		HearingRange = 400,
		IndicatorDuration = 3,
		Color = Color3.fromRGB(255, 40, 40),
		BlindRevealTime = 0,
	},
	-- Habilidades de supervivientes que hacen ruido
	Grapple = {
		Label = "Gancho",
		Icon = "IconMagnet",
		Sound = "Grapple",
		HearingRange = 90,
		IndicatorDuration = 2.5,
		Color = Color3.fromRGB(140, 220, 255),
		BlindRevealTime = 2,
	},
	Blink = {
		Label = "Parpadeo",
		Icon = "IconTeleporter",
		Sound = "Blink",
		Vfx = "PortalTravel",
		HearingRange = 80,
		IndicatorDuration = 2.5,
		Color = Color3.fromRGB(190, 140, 255),
		BlindRevealTime = 1.5,
	},
	-- Combate: cualquiera los oye y el ciego ve a quien los provoca
	Explosion = {
		Label = "Explosión",
		Icon = "IconBomb",
		Sound = "Explosion",
		Vfx = "FireBurst",
		HearingRange = 220,
		IndicatorDuration = 3,
		Color = Color3.fromRGB(255, 120, 40),
		BlindRevealTime = 1,
	},
	Gunshot = {
		Label = "Disparo",
		Icon = "IconPistol",
		Sound = "Shotgun",
		HearingRange = 200,
		IndicatorDuration = 2.5,
		Color = Color3.fromRGB(255, 230, 140),
		BlindRevealTime = 2,
	},
	CrownSteal = {
		Label = "¡Corona robada!",
		Icon = "IconCrown",
		Sound = "CrownSteal",
		Vfx = "VictoryConfetti",
		HearingRange = 400,
		IndicatorDuration = 3,
		Color = Color3.fromRGB(255, 205, 60),
		BlindRevealTime = 1,
	},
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

	ProximityRange = 9, -- los jugadores más cerca que esto se intuyen siempre (contorno tenue)
	ProximityTransparency = 0.7,

	SelfOutline = true, -- contorno tenue del propio personaje
	RingEnabled = true, -- anillo que se expande con cada eco
	RingColor = Color3.fromRGB(170, 215, 255),
	FootprintHighlight = true,
	HideNameTags = true, -- oculta nombres y vida sobre las cabezas mientras está ciego
}

return GameplayConfig
