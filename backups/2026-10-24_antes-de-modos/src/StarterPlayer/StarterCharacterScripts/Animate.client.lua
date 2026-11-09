--[[
	Animate (vacío a propósito)
	Tipo: LocalScript
	Ruta: StarterPlayer > StarterCharacterScripts > Animate

	Al existir un script llamado "Animate" en StarterCharacterScripts, Roblox NO inserta
	su script Animate predeterminado en el personaje. Así ninguna animación por defecto
	compite con CustomMovementController (ni en el jugador local ni en lo que se replica
	a los demás).

	No añadas código aquí. Las animaciones las gestiona:
	  StarterPlayerScripts > CustomMovementController > Modules > AnimationController

	Consecuencias de quitar el Animate predeterminado (ya cubiertas por el controlador):
	  · Pose de herramienta (brazo derecho al frente): ProceduralAnimator (Procedural.Tool).
	  · Emotes de chat (/e dance, /e wave…): NO disponibles. Ver "Limitaciones" en el README.
]]
