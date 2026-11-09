--[==[
================================================================================
	GUÍA DE SEE OR DIE — 08 · MOVIMIENTO, CÁMARA Y ANIMACIONES
	StarterPlayerScripts > CustomMovementController (+ Modules) · Settings >
	MovementConfig y AnimationsConfig
================================================================================

--------------------------------------------------------------------------------
1. LA PIEZA: CustomMovementController
--------------------------------------------------------------------------------
	Es un LocalScript con una carpeta Modules dentro. Corre UNA vez por sesión
	(StarterPlayerScripts no se reinicia al morir) y se engancha a cada personaje
	nuevo (bindCharacter le pasa a cada módulo un "context": Character, Humanoid,
	Root, Head, Rig, Animator).

	Modules
	  MovementController    velocidad (WalkSpeed) y estado del movimiento
	  DashController        impulsos: dash, slide, supersalto, embestida
	  ShiftLockController   el Shift Lock propio
	  CameraController      la cámara (el ÚNICO que la escribe) y la primera persona
	  CrosshairController   el punto del centro con Shift Lock
	  AnimatorModule        todas las animaciones del personaje local y de los NPC
	  R6Rig                 comprueba que el personaje sea R6 (6 Motor6D)
	  Util                  utilidades: Maid (limpieza), Signal, suavizados, avisos

	ORDEN DE CADA FRAME (fijo, para que nadie pelee con nadie):
	  Antes de dibujar (BindToRenderStep, prioridad Camera + 1):
	    1. ShiftLockController.Update          ¿Shift Lock activo? transición 0..1
	    2. CameraController.Update             coloca la cámara y el ratón
	    3. ShiftLockController.ApplyOrientation  gira el cuerpo hacia la cámara
	    4. CrosshairController.Update          enseña u oculta el punto
	  Antes de la física (PreSimulation):
	    5. DashController.Update               curva de velocidad del impulso
	    6. MovementController.Update           WalkSpeed y estado → "snapshot"
	    7. AnimatorModule.Step                 animaciones según el snapshot

	Otros LocalScripts usan sus funciones con require:
		local Modules = Players.LocalPlayer.PlayerScripts.CustomMovementController.Modules
		require(Modules.ShiftLockController).RequestMouseRelease("MiMenu", true)

	Qué NO hace: no sustituye la física del Humanoid ni el ControlModule de Roblox.
	WASD, joystick táctil, mando y saltar siguen siendo los de Roblox; el movimiento
	es relativo a la cámara porque CameraController escribe la cámara.

--------------------------------------------------------------------------------
2. VELOCIDAD Y ESTADOS (MovementController)
--------------------------------------------------------------------------------
	Velocidades (MovementConfig.Movement): andar 8 · correr 16 (la normal) ·
	esprintar 25 · nadar 14. Con "Momentum" arrancas andando y, tras moverte un poco,
	aceleras solo hasta correr. Shift izquierdo = esprintar (mantener; en mando, L3
	alterna). Alt = andar.

	WalkSpeed lo escribe SOLO MovementController, cada frame. Para cambiar la
	velocidad de alguien desde otro sistema NUNCA toques WalkSpeed: pon un atributo
	multiplicador en su personaje (MovementConfig.SpeedAttributes, se multiplican):
	  RoleSpeedMultiplier      la del papel (el ciego 1.15; lo pone ctx.SetRole)
	  MovementSpeedMultiplier  habilidades (Adrenalina), parry, comandos de admin
	  SlowMultiplier           ralentizaciones (el Grito del ciego)
	  CombatSpeedMultiplier    combate cuerpo a cuerpo (bloquear, patadas)
	Atributos que paran el movimiento: StunnedUntil (aturdido), MovementLocked,
	Frozen. MovementSprintDisabled = no se puede esprintar.

	El "snapshot": cada frame MovementController publica una tabla con el estado
	(Idle, Walk, Run, Sprint, StrafeLeft/Right, BackwardWalk/Run, Jump, Fall, Land,
	Climb, Swim, SwimIdle, Seated, Dead), la velocidad, si estás en el suelo... La
	leen la cámara (FOV al esprintar, hundimiento al aterrizar) y AnimatorModule.

--------------------------------------------------------------------------------
3. IMPULSOS (DashController)
--------------------------------------------------------------------------------
	Un LinearVelocity "plano" (solo X/Z; la gravedad sigue) con fuerza limitada (no
	lanza a otros jugadores). Dirección: la de tu movimiento; quieto, hacia delante.
	Se corta en seco si te golpean (HitStamp), te aturden o te bloquean.
	Si llevas el arma en la mano, se guarda durante el impulso y vuelve al final
	(atributo local "WeaponStashed").
	No tiene teclas ni cooldowns: eso es de AbilitiesClient, que valida con el
	servidor (parte 07).

--------------------------------------------------------------------------------
4. SHIFT LOCK (ShiftLockController)
--------------------------------------------------------------------------------
	Ctrl (izquierdo o derecho) en teclado, R3 en mando, botón propio en móvil
	(MovementConfig.Keys.ShiftLock). Es propio: el de Roblox nunca recibe la tecla.
	  · Gira el cuerpo hacia donde mira la cámara con un AlignOrientation
	    (Humanoid.AutoRotate = false mientras está activo). No escribe el CFrame de
	    la raíz: la física no se altera.
	  · Con Shift Lock el ratón va al centro y se apunta al centro (armas, MeleeClient).
	  · RequestMouseRelease(nombre, true/false): una interfaz pide que se suelte el
	    ratón mientras está abierta (PanelController lo hace con cada panel).

--------------------------------------------------------------------------------
5. LA CÁMARA (CameraController)
--------------------------------------------------------------------------------
	Es el ÚNICO script que escribe workspace.CurrentCamera y
	UserInputService.MouseBehavior. Pone la cámara en Scriptable (la de Roblox deja
	de moverla) y cada frame calcula:
	  · órbita en tercera persona con suavizado y límites arriba/abajo,
	  · zoom con la rueda / pellizco (MinDistance 2.5 · MaxDistance 26),
	  · desplazamiento al hombro con Shift Lock (ShoulderOffset),
	  · colisión con las paredes (Spherecast) y fundido del personaje al acercarse,
	  · FOV 70, +6 al esprintar, golpe de FOV al hacer dash,
	  · pequeño hundimiento al aterrizar.
	Ajustes del jugador que le afectan: sensibilidad, FOV y "efectos de cámara"
	(panel SETTINGS → SettingsClient).

	Funciones que usan otros:
	  BlendFrom(cframe, duración, fov?)  llegar volando desde ese punto (botón PLAY)
	  Suspend(clave, sí/no)              dejar la cámara a otro (menú principal,
	                                     cinemática, pantalla de muerte, espectear)
	  SetFirstPerson(sí/no) · IsFirstPerson() · FirstPersonChanged

	PRIMERA PERSONA (MovementConfig.Camera.FirstPerson)
	  · Se entra acercando del todo con la rueda o con el pellizco (ZoomToEnter) y se
	    sale alejando. En mando: R3 dos veces seguidas (en 0.35 s). Sin tecla
	    (Keys = {}; puedes poner una, p. ej. { Enum.KeyCode.P }).
	  · Adaptado de tus scripts "put in startergui" y "Bobbing Camera"
	    (Workspace > first person use): misma posición (cabeza + Offset 0, 0.8, 0),
	    FieldOfView 90, Sensitivity 0.2, Smoothness 0.05, AngleSmoothing 0.35 y el
	    balanceo (Bobbing) con las mismas fórmulas.
	  · Fuerza el Shift Lock (cuerpo hacia la cámara, ratón al centro). Se ve tu
	    cuerpo, menos la cabeza y lo que lleva en ella (solo en tu pantalla).
	  · EXCEPCIÓN a la regla del Shift Lock: aquí el cuerpo se gira escribiendo el
	    CFrame de la raíz cada frame, igual que tu script original (es lo que pediste
	    para que no tiemble). No lo copies en otros sistemas.

--------------------------------------------------------------------------------
6. LAS ANIMACIONES (AnimatorModule + AnimationsConfig + AnimationSpec)
--------------------------------------------------------------------------------
	Todas son instancias Animation (con su AnimationId publicado en el grupo IFD
	Studios) dentro de ReplicatedStorage > Shared > Animations:
	  Walk, Run, RunAlt, DashForward/Back/Left/Right, Attack1..5, Hit, Slide...
	  Default/   idle, salto, caída, escalar, sentarse, herramienta (R6 de Roblox)
	  Emotes/    los 67 emotes
	Las fuentes editables (KeyframeSequence) están en ServerStorage >
	AnimationSources.

	Cómo se nombran en los Config (Shared > Modules > AnimationSpec):
	  "Walk" o "Emotes/Griddy"      una Animation de Shared > Animations (ruta)
	  "rbxassetid://123"            un id directo
	  { Path = "Walk", Speed = 1.2 } / { Id = "rbxassetid://…", Looped = true }
	  ""                            sin animación
	  Opcionales: Speed, Looped, Priority, FadeIn, FadeOut.

	Qué reproduce AnimatorModule (con el Animator de Roblox):
	  · Locomoción según el snapshot (idle, andar, correr, saltar, caer, escalar,
	    nadar, sentarse), con velocidad ajustada a lo rápido que vas.
	  · Acciones: dash (PlayLocalDash), slide, golpe recibido (cuando cambia HitStamp),
	    ataques (AttackStamp/AttackClip), emotes (PlayLocalEmote / StopLocalEmote).
	  · Los tracks del jugador LOCAL se replican solos: los demás ven tus animaciones
	    sin hacer nada.
	  · Los NPC con la etiqueta "AnimatedNPC" (muñecos del tutorial) los anima cada
	    cliente a partir de su física replicada.
	  · Si una animación no carga (id malo, no publicada en el grupo, ruta que no
	    existe), avisa UNA vez en la consola y usa la de reserva (Fallbacks).
	El Animate de Roblox está anulado: StarterCharacterScripts > Animate existe pero
	está vacío. Consecuencia: los emotes de chat (/e dance) no funcionan.

	Combate cuerpo a cuerpo: mientras llevas un arma melee, cabeza y brazos los mueve
	MeleeService con soldaduras (parte 06), no AnimatorModule.

	Cambiar una animación: su valor en Settings > AnimationsConfig. Añadir una nueva:
	15_Recetas.
]==]

return nil
