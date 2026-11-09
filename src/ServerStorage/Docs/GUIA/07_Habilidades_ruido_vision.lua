--[==[
================================================================================
	GUÍA DE SEE OR DIE — 07 · HABILIDADES, RUIDO Y VISIÓN DEL CIEGO
	AbilitiesConfig · AbilityService · AbilitiesClient · LoadoutService ·
	NoiseService · NoiseClient · NoiseMeterService · BlindVision · FootprintClient
================================================================================

--------------------------------------------------------------------------------
1. LAS HABILIDADES: QUÉ SON Y CUÁLES LLEVAS
--------------------------------------------------------------------------------
	Hay dos inventarios (AbilitiesConfig.Slots): SURVIVOR (las que usas cuando no
	eres el ciego) y BLIND (cuando eres el ciego, o todos lo son).
	  · Llevas 2 de cada inventario a la partida (3 con el pase "3 Abilities":
	    AbilitiesConfig.MaxEquipped / MaxEquippedWithPass).
	  · Las teclas van en el orden en que las equipaste: Q, R, T
	    (mando: X, RB, LB) → AbilitiesConfig.SlotKeys.
	  · De serie (StarterOwned) tienes Decoy y Super Jump (superviviente) y Lunge y
	    Mine (ciego). Las demás salen en los giros y en la tienda diaria.
	  · Solo se cambian en el LOBBY: InventoryClient → LoadoutRemote
	    ("SetAbilities", "Survivor" | "Blind", { ids }) → LoadoutService comprueba que
	    las tengas, que sean de ese inventario y que no pases del máximo.

	Cuáles están ACTIVAS ahora mismo (AbilitiesConfig.GetActive, lo usa el servidor
	en cada uso):
	  · Solo si estás en partida y vivo. Tu papel elige el inventario.
	  · En el tutorial: las de TutorialConfig.Abilities.
	  · Si el modo impone otras (AbilitiesConfig.ModeOverrides: el juggernaut lleva
	    Brutal Charge, Earthquake y Roar), esas.
	  · Si no, las que equipaste (hasta el máximo).

	La lista (Settings > AbilitiesConfig > Abilities):
	  SUPERVIVIENTE                                      cooldown
	  Decoy        silbido falso donde apuntas (45 studs)        18 s  Common
	  Leap         "Super Jump": gran salto hacia delante        14 s  Common
	  Stealth      6 s sin huellas ni sonido de pasos            25 s  Uncommon
	  Adrenaline   35 % más rápido 4 s, sin ruido                20 s  Uncommon
	  Heal         "Bandage": cura 35 en 3 s                     30 s  Uncommon
	  Grapple      gancho donde apuntas (90 studs) y te lleva    12 s  Rare
	  Blink        teletransporte 24 studs hacia donde vas       16 s  Rare
	  Shield       5 s sin recibir daño (todos ven la barrera)   35 s  Epic
	  Parry        para el siguiente golpe cuerpo a cuerpo /     18 s  Epic
	               atrapar en 0.5 s (detalles en la parte 06)
	  Ghost        6 s indetectable (ni huellas, pasos, eco ni   45 s  Legendary
	               silbidos) y 20 % más rápido
	  CIEGO
	  Lunge        embestida enorme hacia delante                12 s  Common
	  Mine         mina a tus pies (40 de daño, máx. 3)          15 s  Common
	  Scream       ralentiza un 40 % a los enemigos en 30 studs  22 s  Uncommon
	  Stomp        pisotón: empuja y 10 de daño en 18 studs      16 s  Uncommon
	  Reveal       "True Sight": contornos de todos en 140 studs 30 s  Rare
	  SelfDestruct cuenta atrás de 5 s (quieto e invulnerable) y 60 s  Epic
	               explosión de 75 (Channel: no se cancela)
	  Terminator   marca a todos en rojo 15 s                    75 s  Legendary
	  JUGGERNAUT (solo el modo Juggernaut): JuggernautCharge, JuggernautSmash,
	  JuggernautRoar.

	Campos de una habilidad: Category, Rarity, Name, Description, Icon, Cooldown y
	opcionales: Handler (qué código la ejecuta; por defecto su propio id), Sound, Vfx,
	VfxDirection, GroundFx (rocas), Noise (ruido que oyen los demás), Hold (mantener
	HoldTime s; soltar cancela), Channel (se pulsa una vez y carga HoldTime s sin
	poder cancelarla) y los números propios (Range, Duration, Damage...).

--------------------------------------------------------------------------------
2. USAR UNA HABILIDAD, PASO A PASO (ejemplo: Super Jump con Q)
--------------------------------------------------------------------------------
	(cliente) AbilitiesClient
	  1. Pulsas Q → ContextActionService llama a onAction → useSlot(1).
	  2. ¿Tienes esa ranura? ¿cooldown local terminado? ¿no estás inmovilizado?
	     Si no: la ranura tiembla (denied) y no pasa nada.
	  3. Ejecuta el HANDLER DEL CLIENTE de esa habilidad (AbilitiesClient > HANDLERS).
	     Para Leap: lanza el impulso con DashController (la física es tuya: así no hay
	     retraso). Devuelve si se pudo y un "argumento" (para Decoy, Grapple, Blink:
	     a dónde apuntabas).
	  4. Apunta su cooldown local, reproduce sonido, partículas y rocas (para ti, al
	     instante) → AbilityRemote:FireServer("Use", "Leap", argumento).
	(servidor) AbilityService.onUse
	  5. Comprueba: que exista; que esté entre tus ACTIVAS (LoadoutService); que estés
	     vivo; el cooldown (con 0.75 s de margen por el lag); que no estés aturdido,
	     inmovilizado ni congelado.
	  6. Ejecuta el HANDLER DEL SERVIDOR (AbilityService > HANDLERS). Para Leap: marca
	     DashStamp (el anti-trampas no cuenta ese salto rápido), efecto para los demás
	     (EffectService) y el ruido "Leap" (NoiseService: el ciego lo oye).
	  7. Si salió bien: apunta el uso y suma ruido al sound-o-meter.

	¿Por qué dos HANDLERS? El del cliente hace lo que tiene que verse YA y depende de
	tu física (impulsos, gancho, parpadeo, eco). El del servidor hace lo que importa
	y lo que ven los demás (daño, minas, escudo, ruidos, efectos). Si una habilidad
	no necesita nada en el cliente, no tiene handler de cliente (usa el de por
	defecto, que solo dice "vale").

	Habilidades que se MANTIENEN o CARGAN (Hold / Channel): el servidor empieza una
	"carga" (startChannel: barra de estado, quieto e invulnerable en el caso de la
	autodestrucción: atributos MovementLocked y ChannelEnds) y al terminar hace el
	efecto. Soltar la tecla de una Hold manda AbilityRemote "Cancel".

	Al acabar la ronda AbilityService.ResetRound quita minas, cuerdas y cargas y pone
	todos los cooldowns a cero.

--------------------------------------------------------------------------------
3. DASH Y SLIDE (son movimiento, no habilidades)
--------------------------------------------------------------------------------
	Dash (E / B en mando; Settings > MovementConfig > Dash)
	  (cliente) AbilitiesClient.useDash → DashController aplica el impulso en la
	  dirección en la que te mueves → AbilityRemote "Dash", dirección.
	  (servidor) AbilityService.onDash: cooldown, no aturdido → marca DashStamp y
	  DashDir (los demás clientes animan tu dash; el anti-trampas abre su ventana) y
	  el ruido "Dash".
	Slide (C / Y en mando; MovementConfig > Slide)
	  Igual, con AbilityRemote "Slide" → SlideStamp. NO hace ruido para el ciego (solo
	  suma al sound-o-meter). Mientras te deslizas los golpes altos te pasan por
	  encima (LagCompensation).

--------------------------------------------------------------------------------
4. EL SILBIDO OBLIGATORIO (Settings > GameplayConfig > Whistle)
--------------------------------------------------------------------------------
	Los supervivientes silban SOLOS cada 30 s (ForcedInterval). No hay tecla
	(Manual = false). Cómo funciona:
	  · AbilityService.updateForcedWhistles (servidor, cada 0.2 s): a cada
	    superviviente vivo en partida le pone el atributo "WhistleDeadline" = hora del
	    servidor del próximo silbido. Al llegar la hora → NoiseService.Emit("Whistle",
	    ..., { IncludeSource = true }) y vuelve a contar.
	  · Con Ghost activo no silbas.
	  · AbilitiesClient enseña la cuenta atrás (HudGui > ForcedWhistle) y, los últimos
	    3 s (WarningTime), late y suena un aviso.
	  · El ciego no silba (ForcedRoles = { survivor = true }).
	Si algún día quieres silbido manual: Manual = true y una tecla en Keys.

--------------------------------------------------------------------------------
5. LOS RUIDOS: CÓMO OYE EL CIEGO (NoiseService → NoiseClient)
--------------------------------------------------------------------------------
	Un "ruido" es un aviso que manda el servidor a todos los clientes: "en esta
	posición ha pasado ESTO, y lo hizo ESTE jugador".

		NoiseService.Emit(tipo, posición, autor, opciones?)
		  tipo     una clave de GameplayConfig.Noises ("Dash", "Whistle", "Explosion"...)
		  autor    el jugador que lo hizo (nil = sin autor: el Decoy)
		  opciones { IncludeSource = true }: también le llega al autor (por defecto no,
		           porque su cliente ya lo oyó al instante)
		NoiseService.EmitTo(jugadores, tipo, posición, autor, extra)  solo a esos
		NoiseService.OnEmit(función)   avisa de cada ruido (lo usa el sound-o-meter)

	Cada cliente (NoiseClient), al recibirlo:
	  1. Lo hace sonar en 3D en ese punto, con su efecto.
	  2. Si estás dentro de HearingRange, pone una flecha alrededor del centro de la
	     pantalla que apunta hacia el ruido (SoundIndicatorGui) durante
	     IndicatorDuration; la flecha gira contigo cada frame.
	  3. Si eres el ciego: enseña el contorno del autor BlindRevealTime segundos
	     (aunque haya paredes). El Decoy no tiene autor: suena pero no enseña a nadie.

	Campos de un ruido en GameplayConfig.Noises: Label, Icon, Sound, Vfx,
	VfxDirection, HearingRange, IndicatorDuration, Color, BlindRevealTime.

--------------------------------------------------------------------------------
6. EL SOUND-O-METER (NoiseMeterService → atributo NoiseLevel → NoiseMeterClient)
--------------------------------------------------------------------------------
	Cuánto ruido hace cada superviviente, de 0 a 100, calculado en el SERVIDOR:
	  · Moverse lo sube hasta un mínimo según la velocidad replicada (andar < correr <
	    esprintar). Girar sobre ti mismo y bailar un emote, también.
	  · Saltar, aterrizar, sacar/guardar el arma, recoger monedas, recibir golpes,
	    atacar, bloquear, el slide y cualquier ruido de NoiseService suman un impulso
	    (NoiseMeterService.Add(jugador, acción) desde MeleeService, WeaponModule,
	    AbilityService...).
	  · Baja solo con el tiempo.
	  · Cada cierto tiempo (más a menudo cuanto más alto) los ciegos cercanos reciben
	    una marca "Rustle" con alcance según tu nivel; muy alto, además te ven un
	    momento.
	El nivel va en el atributo del jugador "NoiseLevel"; la aguja la mueve
	NoiseMeterClient (HudGui > NoiseMeter). Ajustes: GameplayConfig.NoiseMeter.

--------------------------------------------------------------------------------
7. LO QUE VE EL CIEGO (BlindVision, solo cliente)
--------------------------------------------------------------------------------
	El servidor pone el atributo "Blind" = true al ciego vivo en partida
	(PlayerManager). BlindVisionClient lo escucha y llama a BlindVision.Enable():
	  · OSCURIDAD: un ColorCorrectionEffect local (brillo -1, saturación -1). Solo en
	    su pantalla: los demás ven normal.
	  · ECO automático cada 3 s (GameplayConfig.BlindVision.AutoPulse, alcance 34):
	    una onda sale del suelo bajo el ciego; lo que toca dibuja su contorno y se
	    desvanece.
	  · JUGADORES: el eco los revela; un ruido revela a su autor; muy cerca se intuyen
	    siempre con un contorno tenue; "True Sight" los revela a todos.
	  · HUELLAS de los demás iluminadas.
	  · COMPAÑEROS (Blind War): siempre en verde.
	  · GHOST (atributo Ghost): ni eco ni ruidos lo revelan.
	  · Oculta nombres y barras de vida de los demás.
	Por qué todo son Highlights: con esa oscuridad solo se dibujan los Highlights, y
	Roblox dibuja como mucho 31 a la vez. Por eso se agrupan por modelo y cada tipo
	tiene su presupuesto (GameplayConfig.BlindVision). Si un mapa tiene miles de
	piezas sueltas, el eco se ve peor: agrúpalas en modelos.

	OJO: la oscuridad es local. Un tramposo podría quitársela en su pantalla y el
	servidor no lo puede saber (es un límite de Roblox, parte 13).

--------------------------------------------------------------------------------
8. HUELLAS Y PASOS (FootprintClient, solo cliente)
--------------------------------------------------------------------------------
	Cada cliente dibuja las huellas de los jugadores en partida a partir de su
	posición replicada (no gasta red). Supervivientes y espectadores las ven oscuras
	y semitransparentes; el ciego, opacas e iluminadas. Cada huella suena como un
	paso según el suelo (AudioConfig.Footsteps): el ciego oye por dónde vais. Con
	Stealth o Ghost no hay huellas ni pasos. Ajustes: GameplayConfig.Footprints.

--------------------------------------------------------------------------------
9. EFECTOS VISIBLES DE LAS HABILIDADES (WorldFxClient)
--------------------------------------------------------------------------------
	El servidor solo pone atributos; cada cliente los dibuja:
	  ShieldUntil → barrera azul (para el ciego, una esfera con contorno)
	  Ghost       → personaje medio transparente
	  Minas (Workspace > AbilityObjects > Mine) → parpadean en rojo y pitan cerca
	  ChannelEnds → esfera roja que crece y pitidos cada vez más rápidos
	                (autodestrucción)
]==]

return nil
