--!strict
--[[
	AnimationsConfig
	Tipo: ModuleScript
	Ruta: ReplicatedStorage > Settings > AnimationsConfig

	TODAS las animaciones del juego en un solo sitio. Para cambiar una, cambia aquí su
	valor; los demás módulos (WeaponsConfig, EmotesConfig, MovementConfig y la cinemática
	de los ganadores) leen de aquí.

	ANIMADOR HÍBRIDO: cualquier animación de esta lista (y el campo Clip de EmotesConfig)
	puede ser de cualquiera de los dos tipos. Se escribe así:

	  { FromRoblox = true,  Id = "rbxassetid://123456" }   animación R6 publicada en Roblox
	                                                       (tuya, de tu grupo o de Roblox):
	                                                       AnimationTrack, se replica sola
	  { FromRoblox = false, Path = "Attack1" }             KeyframeSequence guardado en
	                                                       ReplicatedStorage > Shared >
	                                                       Animations (ClipFolder);
	                                                       "Carpeta/Nombre" para subcarpetas.
	                                                       No hace falta publicarlo
	  Atajos: "rbxassetid://123456" (Roblox) · "Attack1" (clip) · "" (sin animación)
	  Opcionales en la tabla: Speed, Looped, Priority (solo Roblox), FadeIn, FadeOut.
	  También vale AnimationsConfig.Roblox(id) / AnimationsConfig.Clip(ruta).

	Las de Roblox conviven con la pose procedural: esta solo cede las articulaciones que
	la animación mueve (una animación de brazos deja las piernas con la procedural).
	Detalles: ReplicatedStorage > Shared > Modules > AnimationSpec.
	Limitación: las celebraciones (Victory) las reproduce el servidor, así que ahí solo
	sirven animaciones de Roblox.
]]

local AnimationSpec = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Modules"):WaitForChild("AnimationSpec"))

local AnimationsConfig = {}

-- Constructores (opcionales): AnimationsConfig.Roblox("rbxassetid://…") / AnimationsConfig.Clip("Ruta")
AnimationsConfig.Roblox = AnimationSpec.Roblox
AnimationsConfig.Clip = AnimationSpec.Clip

-- Carpeta de los clips (ruta dentro de ReplicatedStorage)
AnimationsConfig.ClipFolder = { "Shared", "Animations" }

-- Andar y correr (el resto de poses, como saltar o caer, son procedurales). Con clips se
-- sincronizan con los pasos; con animaciones de Roblox se ajusta su velocidad a la tuya
AnimationsConfig.Locomotion = {
	Walk = "Walk",
	Run = "Run",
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

-- Catch: atrapar en los modos de atrapar (Tag, King). Animación de Roblox: se replica sola
AnimationsConfig.Catch = "rbxassetid://82309824450824"

-- Slide (tecla C). Clip de cuerpo entero; dura lo que MovementConfig.Slide.Duration
AnimationsConfig.Slide = "Slide"

-- Reacción al recibir un golpe con empujón (cuerpo entero, ~0.45 s)
AnimationsConfig.Hit = "Hit"

-- Emotes: ya no van aquí. Son KeyframeSequences en Shared > Animations > Emotes y se
-- eligen en Settings > EmotesConfig (campo Clip).

-- Celebraciones de los ganadores en la cinemática de fin de ronda (solo de Roblox)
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
