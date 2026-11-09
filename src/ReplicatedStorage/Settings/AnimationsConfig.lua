--!strict
--[[
	AnimationsConfig
	Tipo: ModuleScript
	Ruta: ReplicatedStorage > Settings > AnimationsConfig

	TODAS las animaciones del juego en un solo sitio. Para cambiar una, cambia aquí su
	valor; los demás módulos (WeaponsConfig, EmotesConfig, MovementConfig y la cinemática
	de los ganadores) leen de aquí.

	Todas son instancias Animation (con su AnimationId publicado en el grupo IFD Studios)
	dentro de ReplicatedStorage > Shared > Animations, y las reproduce el Animator de Roblox
	(StarterPlayerScripts > CustomMovementController > Modules > AnimatorModule). Se escriben:

	  "Attack1"                     Animation en Shared > Animations ("Carpeta/Nombre" para
	                                subcarpetas, p. ej. "Emotes/Griddy" o "Default/Idle")
	  "rbxassetid://123456"         ID directo (tuyo, del grupo o de Roblox)
	  { Path = "Attack1", Speed = 1.2 }  /  { Id = "rbxassetid://…", Looped = true }
	  ""                            sin animación
	  Opcionales en la tabla: Speed, Looped, Priority, FadeIn, FadeOut.

	Para añadir una animación nueva: publícala en el grupo, crea una Animation en
	Shared > Animations con ese AnimationId y escribe aquí su nombre. Las fuentes editables
	(KeyframeSequence) están en ServerStorage > AnimationSources > KeyframeSequences.
	Detalles del formato: ReplicatedStorage > Shared > Modules > AnimationSpec.
]]

local AnimationSpec = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Modules"):WaitForChild("AnimationSpec"))

local AnimationsConfig = {}

-- Constructores (opcionales): AnimationsConfig.Roblox("rbxassetid://…") / AnimationsConfig.Clip("Ruta")
AnimationsConfig.Roblox = AnimationSpec.Roblox
AnimationsConfig.Clip = AnimationSpec.Clip

-- Carpeta de las instancias Animation (ruta dentro de ReplicatedStorage)
AnimationsConfig.ClipFolder = { "Shared", "Animations" }

-- Locomoción. Idle, salto, caída, escalar, sentarse y la pose con herramienta usan las
-- animaciones R6 clásicas de Roblox (Shared > Animations > Default). Andar y correr ajustan
-- su velocidad a la del personaje (MovementConfig.Animation.ReferenceSpeed)
AnimationsConfig.Locomotion = {
	Idle = "Default/Idle",
	Walk = "Walk",
	Run = "Run",
	Sprint = "Run",
	Jump = "Default/Jump",
	Fall = "Default/Fall",
	Climb = "Default/Climb",
	Swim = "Walk",
	Sit = "Default/Sit",
	ToolHold = "Default/ToolHold", -- brazo al frente mientras llevas una herramienta
}

-- Dash en cada dirección (si hay varios, se alternan)
AnimationsConfig.Dash = {
	Forward = { "DashForward", "DashForwardAlt" },
	Back = { "DashBack" },
	Left = { "DashLeft" },
	Right = { "DashRight" },
}

-- Golpes de cada arma, encadenados en combo (clave = arma de WeaponsConfig)
AnimationsConfig.Weapons = {
	Puno = { "Attack4", "Attack5" }, -- puños (PLACEHOLDER: usa los del bastón)
	Espada = { "Attack1", "Attack2", "Attack3" },
	Baston = { "Attack4", "Attack5" },
	Martillo = { "Attack2", "Attack3" },
	Escopeta = {},
	Bazuca = {},
}

-- Catch: atrapar en los modos de atrapar (Tag, King)
AnimationsConfig.Catch = "rbxassetid://82309824450824"

-- Slide (tecla C). Cuerpo entero; dura lo que MovementConfig.Slide.Duration
AnimationsConfig.Slide = "Slide"

-- Reacción al recibir un golpe con empujón (cuerpo entero, ~0.45 s)
AnimationsConfig.Hit = "Hit"

-- Emotes: ya no van aquí. Son Animations en Shared > Animations > Emotes y se eligen en
-- Settings > EmotesConfig (campo Clip).

-- Celebraciones de los ganadores en la cinemática de fin de ronda (las reproduce el servidor)
AnimationsConfig.Victory = {
	"rbxassetid://129423030",
	"rbxassetid://182435998",
	"rbxassetid://182436842",
	"rbxassetid://128777973",
}

-- Devuelve una copia congelada de una lista (para usarla en otros módulos de config)
function AnimationsConfig.List(list: { any }?): { any }
	return table.freeze(table.clone(list or {}))
end

return AnimationsConfig
