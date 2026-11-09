--[[
	Animate (vacío a propósito)
	Tipo: LocalScript
	Ruta: StarterPlayer > StarterCharacterScripts > Animate

	Al existir un script llamado "Animate" en StarterCharacterScripts, Roblox NO inserta
	su script Animate predeterminado en el personaje. Así ninguna animación por defecto
	compite con CustomMovementController.

	No añadas código aquí. Las animaciones las gestiona:
	  StarterPlayerScripts > CustomMovementController > Modules > AnimatorModule
	(Animator de Roblox; animaciones en Shared > Animations, elegidas en AnimationsConfig)

	Consecuencias de quitar el Animate predeterminado (ya cubiertas por AnimatorModule):
	  · Idle, salto, caída, escalar, sentarse y pose de herramienta: Shared > Animations > Default.
	  · Emotes de chat (/e dance, /e wave…): NO disponibles. Ver "Limitaciones" en el README.
]]
