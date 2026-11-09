--[==[
================================================================================
	GUÍA DE SEE OR DIE — 13 · SEGURIDAD
	AntiCheatService · ClientIntegrityService/IntegrityClient ·
	CorrectionService/CorrectionController · SafetyService/SafetyClient
================================================================================

--------------------------------------------------------------------------------
1. LA IDEA PRINCIPAL: EL SERVIDOR NO SE FÍA DEL CLIENTE
--------------------------------------------------------------------------------
	Un tramposo controla TODO lo que corre en su cliente: puede mandar cualquier
	cosa por los remotos, mover su personaje como quiera, borrar scripts... Por eso:
	  · Lo que da ventaja (daño, monedas, compras, cooldowns, quién gana, qué tienes)
	    se decide en el servidor. Ya está hecho en todos los servicios.
	  · Cada remoto comprueba lo que le llega: tipos, que exista en el Config, que el
	    jugador lo tenga, su estado, cooldowns... (mira cualquier OnServerEvent: lo
	    primero que hacen es comprobar).
	  · Las RemoteFunctions llaman a AntiCheatService.Throttle(jugador, "NombreRemoto")
	    al empezar: si llama demasiadas veces, devuelve false (y suma puntos).
	  · Lo que no se puede evitar: cambios SOLO VISUALES en su pantalla (p. ej.
	    quitarse la oscuridad del ciego). El servidor no puede ver su pantalla.

--------------------------------------------------------------------------------
2. AntiCheatService (Settings > AntiCheatConfig)
--------------------------------------------------------------------------------
	MOVIMIENTO (cada 0.25 s mira la posición que llega de cada personaje):
	  · velocidad horizontal mayor que la permitida (MovementConfig + multiplicadores
	    del servidor) × 1.4 + 8 studs/s de margen → speed hack
	  · saltos de más de 45 studs de golpe → teletransporte
	  · más de 4 s en el aire sin caer → vuelo; subir a más de 85 studs/s → súper salto
	  · una pared anclada entre dos posiciones → atravesar paredes
	  Al detectarlo: te DEVUELVE a tu última posición válida y suma PUNTOS.
	REMOTOS: cuántas veces por segundo dispara cada uno (spam) + Throttle en las
	RemoteFunctions.

	PUNTOS: cada infracción suma; se perdonan solos (0.4 por segundo). Con 30 → Kick
	(expulsión con un mensaje amable). Un pico de lag suma poco y se olvida; un
	tramposo los acumula. No hay ban automático (el ban temporal está apagado).
	En Studio solo avisa en la consola ("[AntiCheat] ..."), nunca expulsa.

	VENTANAS DE GRACIA (no cuentan): cuando el propio juego te mueve rápido.
	  DashStamp            dash, empujones, supersalto, slide (DashGrace 1.2 s)
	  TeleportedAt         teletransportes del servidor (TeleportGrace 2 s)
	  MovementGraceUntil   ventana libre hasta esa hora (habilidades, comandos)
	  Ragdoll, Frozen      muerto o congelado
	  REGLA: si desde el servidor mueves a alguien, usa PlayerManager:MoveCharacter,
	  ctx.Teleport o AdminFun.Move (ponen TeleportedAt). Si cambias su velocidad,
	  hazlo con los atributos de MovementConfig.SpeedAttributes (el anti-trampas los
	  tiene en cuenta). Si no, el anti-trampas te lo devolverá atrás.

	Para admins: acscore (puntos), acreset, acexempt (exento esta sesión), aclog
	(últimos avisos), acflag (sumar a mano). Los admins conectados ven en pantalla los
	avisos de 3 puntos o más (AdminConfig.AntiCheatAlerts).
	Desde código: Flag(jugador, puntos, motivo, detalle?) · GetScore · ResetScore ·
	SetExempt · IsExempt · GetLog · Ban / Unban · evento Flagged.

--------------------------------------------------------------------------------
3. INTEGRIDAD DEL CLIENTE (ClientIntegrityService + IntegrityClient)
--------------------------------------------------------------------------------
	IntegrityClient manda un LATIDO cada pocos segundos (IntegrityRemote) con una
	clave que el servidor le dio al entrar y un número de secuencia, y dentro, lo raro
	que haya visto en el cliente:
	  Gravity          la gravedad local no es la del servidor
	  ScriptRemoved / ScriptDisabled   falta o se apagó un script del juego
	  InjectedScript   aparece un LocalScript en tu personaje o tu PlayerGui que no
	                   viene del juego
	Si los latidos dejan de llegar (borraron el script, congelaron el cliente) o
	llegan mal, también suma puntos. Límite honesto: un exploit bueno puede falsificar
	esto; sirve para pillar a los normales y dejar rastro. Ajustes:
	AntiCheatConfig.Integrity.

--------------------------------------------------------------------------------
4. CORRECCIONES (CorrectionService + CorrectionController)
--------------------------------------------------------------------------------
	Cancelan algo que estabas haciendo cuando dejas de cumplir lo que hacía falta.
	Servidor:
		local token = CorrectionService.Begin(jugador, "MapVote", requisito, alCancelar)
		  requisito(jugador) → true/false: se vuelve a mirar cada vez que cambia su
		  Status, InMenu o Team, muere, o cambia la fase de la ronda
		  alCancelar(motivo): se llama UNA vez si deja de cumplirse
		CorrectionService.End(token)   terminó bien
	Cliente:
		local stop = CorrectionController.Guard("Nombre", requisito, alCancelar)
		CorrectionController.OnCancel("Nombre", función)  (el servidor manda RoundRemote
		"Cancel" { Operation = "Nombre" })
	Reglas que ya hay: si te pones "Not playing", vuelves al menú principal o entras
	en una partida, se borran tus votos de mapa y de modo; quien abandona la partida
	no ve la cinemática (Exclude / IsExcluded "Cutscene").

--------------------------------------------------------------------------------
5. QUE NADIE SE QUEDE EN EL LIMBO (SafetyService + SafetyClient)
--------------------------------------------------------------------------------
	SafetyService (servidor):
	  · VACÍO: quien cae por debajo del mapa (o del lobby) muere AL MOMENTO (se mira
	    cada frame), salvo que el modo lo rescate (Rescue, parte 05). La altura nunca
	    baja de un mínimo muy por encima de donde Roblox borra las piezas, para que dé
	    tiempo a que salte Humanoid.Died. Atributo del Workspace "VoidHeight".
	  · PERSONAJE ROTO: con vida pero sin HumanoidRootPart un rato → muere.
	  · LIMBO: un jugador sin personaje vivo en el Workspace demasiado tiempo →
	    RoundModule (onLimbo) lo elimina si jugaba y le carga un personaje.
	SafetyClient (cliente): la física de tu personaje es tuya; si EN TU PANTALLA caes
	al vacío, pierdes las piezas o mueres mientras el servidor aún te cree vivo,
	avisa (RoundRemote "Stuck") y el servidor te mata también allí.
	RoundModule además lo protege todo con pcall: pase lo que pase, quien muere acaba
	reapareciendo.

--------------------------------------------------------------------------------
6. CHECKLIST PARA UN REMOTO NUEVO
--------------------------------------------------------------------------------
	[ ] El primer parámetro es el jugador (lo pone Roblox): úsalo, no pidas uno.
	[ ] Comprueba el tipo de cada dato: type(x) == "string", typeof(v) == "Vector3",
	    números que no sean NaN ni gigantes.
	[ ] Comprueba que exista en su Config y que el jugador lo tenga
	    (DataService.Owns).
	[ ] Comprueba su estado (Status, Alive, StunnedUntil, Frozen...) y la fase de la
	    ronda.
	[ ] Cooldown EN EL SERVIDOR (con un pequeño margen por el lag).
	[ ] RemoteFunction: AntiCheatService.Throttle al principio y añade su límite en
	    AntiCheatConfig.Throttle.
	[ ] Nunca InvokeClient desde el servidor.
	[ ] Si lo que manda el cliente es imposible (no un error de lag), suma puntos con
	    AntiCheatService.Flag.
]==]

return nil
