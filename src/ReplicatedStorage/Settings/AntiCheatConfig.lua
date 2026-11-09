--[[
	AntiCheatConfig
	Tipo: ModuleScript
	Ruta: ReplicatedStorage > Settings > AntiCheatConfig

	Ajustes de AntiCheatService (servidor). Cómo funciona, para no echar a nadie legal:
	  · Nunca se fía del cliente: mide lo que ve el servidor (posición replicada del
	    personaje, frecuencia de los RemoteEvents).
	  · Cada infracción suma PUNTOS de sospecha que se perdonan solos con el tiempo
	    (DecayPerSecond). Un pico de lag suma poco y se olvida; un tramposo los acumula.
	  · Primero se CORRIGE (te devuelve a tu última posición válida) y solo con muchos
	    puntos se EXPULSA (Kick). No hay bans permanentes; el ban temporal está apagado.
	  · Las ventanas en las que el propio servidor te mueve rápido (dash, empujones,
	    teletransportes, habilidades) no cuentan.
	  · En Studio solo se registra en la consola (no expulsa).
]]

return {
	Enabled = true,
	KickInStudio = false,
	Log = true, -- avisos "[AntiCheat]" en la consola del servidor
	-- UserIds que no se comprueban nunca (p. ej. el dueño y los testers)
	Exempt = {},

	Score = {
		DecayPerSecond = 0.4, -- puntos que se perdonan por segundo
		Kick = 30, -- con estos puntos se expulsa
	},
	KickMessage = "You were disconnected for unusual activity. If this was a mistake, just rejoin.",

	-- Ban temporal tras varias expulsiones (APAGADO: actívalo solo si lo necesitas)
	Ban = {
		Enabled = false,
		KicksToBan = 3, -- expulsiones dentro de WindowHours
		WindowHours = 24,
		BanHours = 24,
		Message = "You were temporarily banned for unusual activity.",
	},

	-- Movimiento (speed hack, teletransporte, vuelo, súper salto, atravesar paredes)
	Movement = {
		Interval = 0.25, -- s entre comprobaciones
		SpeedTolerance = 1.4, -- margen sobre la velocidad máxima permitida
		SpeedSlack = 8, -- studs/s extra (lag, rampas, inercia al acabar un dash o una habilidad)
		SpeedPoints = 1, -- por cada comprobación demasiado rápida
		StrikesToCorrect = 3, -- comprobaciones rápidas seguidas antes de devolverte atrás
		TeleportDistance = 45, -- studs en una sola comprobación sin permiso del servidor
		TeleportPoints = 8,
		MaxAirTime = 4, -- s en el aire sin caer (vuelo)
		FlyPoints = 6,
		MaxRiseSpeed = 85, -- studs/s hacia arriba (un salto normal llega a ~50)
		RisePoints = 3,
		NoclipCheck = true, -- atravesar paredes ancladas
		NoclipPoints = 3,
		DashGrace = 1.2, -- s sin comprobar tras un dash/empujón (atributo DashStamp)
		TeleportGrace = 2, -- s sin comprobar tras un teletransporte del servidor (TeleportedAt)
	},

	-- Abuso de RemoteEvents (spam para tumbar el servidor o repetir acciones)
	Remotes = {
		DefaultPerSecond = 30,
		PerSecond = {
			RoundRemote = 20,
			RoundGuiRemote = 5,
			WeaponRemote = 25,
			AbilityRemote = 20,
			NoiseRemote = 20,
			MeleeRemote = 40, -- golpes y sus impactos (varios por golpe)
		},
		Points = 4, -- por cada segundo que se pasa del límite
		FloodMultiplier = 6, -- más de límite × esto en un segundo = expulsión directa
	},

	-- Llamadas por segundo a los RemoteFunction (compras, equipar, estado, tablas)
	Throttle = {
		ShopRemote = 6,
		LoadoutRemote = 10,
		ChangeStateRemote = 3,
		StatsRemote = 2,
		RewardsRemote = 4,
		TutorialRemote = 6,
		Points = 2,
	},

	-- Cambios en el cliente (ClientIntegrityService + IntegrityClient): latido con clave
	-- y secuencia, y avisos de lo que solo el cliente ve. Un exploit bueno puede saltarlo;
	-- los normales no.
	Integrity = {
		Enabled = true,
		HeartbeatInterval = 5, -- s entre latidos del cliente
		HeartbeatTimeout = 25, -- s sin latido (ya había llegado alguno) = script borrado o cliente congelado
		FirstHeartbeatTimeout = 90, -- s para el primer latido (carga lenta en móviles)
		StartupGrace = 15, -- s tras entrar antes de apuntar los scripts del juego
		MissingPoints = 10, -- por cada ventana sin latido
		TamperPoints = 15, -- latido falso, script del juego borrado o desactivado
		GravityPoints = 10, -- gravedad local cambiada
		InjectedPoints = 6, -- LocalScript desconocido en tu personaje o PlayerGui
		-- Nombres de LocalScripts que crean los scripts del juego (para no avisar de ellos)
		AllowedScriptNames = { "Animate", "Health", "RbxCharacterSounds", "FreecamScript" },
	},
}
