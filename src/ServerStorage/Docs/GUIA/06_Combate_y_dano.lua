--[==[
================================================================================
	GUÍA DE SEE OR DIE — 06 · COMBATE Y DAÑO
	DamageService · WeaponService · MeleeService/MeleeClient · WeaponModule/
	WeaponClient · RPG · LagCompensation/HitboxClient · CatchService · RagdollService
================================================================================

--------------------------------------------------------------------------------
1. LA REGLA DE ORO: TODO EL DAÑO PASA POR DamageService.Apply
--------------------------------------------------------------------------------
	Armas, patadas, minas, explosiones, el RPG, las habilidades, atrapar... nadie
	hace Humanoid:TakeDamage por su cuenta. Todos llaman a:

		DamageService.Apply(atacante, personajeObjetivo, daño, info) → resultado

	info = { Source = "Espada" (arma o habilidad: sale en la pantalla de muerte),
	         Melee = true (cuerpo a cuerpo: se puede bloquear/parar),
	         Knockback = 20 (empujón), From = Vector3 (desde dónde empuja),
	         Effect = "SwordHit" (efecto de EffectsConfig) }

	Lo que pasa dentro, EN ESTE ORDEN:
	  1. ¿Vale? El objetivo tiene que tener Humanoid vivo y raíz. Si no es un jugador,
	     solo cuenta el muñeco de pruebas (atributo WeaponTarget).
	  2. REGLA DEL MODO → "damage" | "push" | "none". La pone RoundModule con
	     DamageService.SetRule. Por defecto (DefaultRule): daño solo si los dos están
	     vivos en partida y son de bandos distintos. "none" → se acaba aquí.
	  3. PARRY (habilidad Parry del superviviente): si es cuerpo a cuerpo y el
	     objetivo tiene la ventana ParryUntil abierta → el atacante sale despedido y
	     aturdido, el objetivo gana velocidad → "parried". Si pulsó tarde
	     (ParryFailUntil), se queda aturdido y el golpe sigue.
	  4. Solo si es "damage":
	     a) cargando la autodestrucción (atributo ChannelEnds) → "blocked"
	     b) DEFENSA CUERPO A CUERPO: DamageService.MeleeDefense (la pone
	        MeleeService) → bloqueo con X → "blocked"; contraataque con V →
	        "countered" (el atacante recibe el golpe)
	     c) ESCUDO (ShieldUntil) → "blocked" con efecto ShieldBlock
	     d) apunta quién golpeó (para saber quién mató: vale 10 s) y TakeDamage
	  5. EMPUJÓN (si info.Knockback): DamageService.Knockback pone una LinearVelocity
	     de 0.16 s en la raíz (se replica al cliente dueño) y marca HitStamp (los
	     clientes reproducen la animación de golpe) y DashStamp (el anti-trampas no
	     cuenta esa velocidad).
	  6. EFECTO (info.Effect) para todos.
	  7. EVENTO DamageService.Hit(atacante, objetivo, info, resultado): lo escuchan
	     RoundModule (→ mode.OnHit), BadgeAwardService, etc.
	Resultados posibles: "damage", "push", "blocked", "parried", "countered", "none".

	Otras funciones útiles de DamageService:
	  Explode(atacante, posición, radio, daño, empujón, info)  daño en área: 100 %
	        en el centro → 40 % en el borde, solo con línea de visión
	  CharactersInRadius(posición, radio)   quién hay cerca
	  Stun(personaje, segundos)   aturde: atributo StunnedUntil (no te mueves, no
	        atacas, no usas habilidades) + efecto "Stunned"
	  IsStunned(personaje)
	  SetTimed(instancia, atributo, valor, segundos, alAcabar?)  pone un atributo y lo
	        quita solo (lo usan Adrenalina, Sigilo, el parry...)
	  GetKiller(humanoid) / GetLastHit(humanoid)  quién y con qué golpeó (≤ 10 s)
	  Eventos: Hit · Killed(asesino, víctima, fuente) · Parried

--------------------------------------------------------------------------------
2. LAS ARMAS: QUIÉN TE LA DA Y CÓMO LLEGA A TU MANO
--------------------------------------------------------------------------------
	Armas (Settings > WeaponsConfig; la clave = nombre de la Tool en ServerStorage >
	Weapons):
	  Puno "Bare Fists"   Melee      Espada "Sword"   Melee
	  Baston "Staff"      Melee      Martillo "Hammer" Melee
	  Escopeta "Shotgun"  Hitscan (6 perdigones de 9 de daño)
	  Bazuca "RPG"        Tool (lleva sus propios scripts)

	1. QUÉ ARMA: la que tienes equipada en tu inventario de armas (ArmoryClient →
	   LoadoutRemote "EquipWeapon" → LoadoutService), con tu skin ("EquipSkin").
	2. QUIÉN RECIBE: lo decide el modo con ctx.GiveWeapon (p. ej. Classic solo al
	   ciego, Juggernaut a los supervivientes).
	3. WeaponService.Give(jugador, arma, skin):
	   · clona la Tool de ServerStorage > Weapons a tu Backpack (mochila),
	   · le aplica la skin (SkinApplier: así TODOS la ven igual),
	   · le pone atributos: WeaponName, ItemName, ItemIcon, ItemRarity, ItemSkin...
	     (los lee el botón del arma del HUD),
	   · crea su "WeaponModule" (lógica de las armas a distancia),
	   · si es Melee: atributo MeleeWeapon y, al equiparla, MeleeService.Equip.
	4. SACARLA: la mochila de Roblox está apagada. La saca WeaponSlotClient con F
	   (clic en el botón, cruceta izquierda o el botón táctil). Humanoid:EquipTool.
	5. Al acabar la ronda o al morir: WeaponService.StripAll.

--------------------------------------------------------------------------------
3. CUERPO A CUERPO (puños, espada, bastón, martillo): MeleeService + MeleeClient
--------------------------------------------------------------------------------
	Es el sistema de puños de Rufus14 adaptado. Todas las armas melee lo usan; cada
	una cambia sus números en Settings > MeleeConfig > Weapons.

	Al EQUIPAR (MeleeService.Equip, servidor):
	  · Apaga los Motor6D de cuello, hombros y RootJoint (y Humanoid.RequiresNeck =
	    false: si no, el personaje moriría) y suelda cabeza y brazos a una pieza "lrp"
	    que sigue a donde apuntas. Las poses (Shared > Modules > MeleePoses) se
	    reproducen moviendo el C0 de esas soldaduras DESDE EL SERVIDOR: todos ven lo
	    mismo. Las piernas siguen con la animación de andar.
	  · Crea los puntos de golpe (Attachments "MeleeHitPoint") en brazos y piernas o a
	    lo largo del arma (HitParts, p. ej. "Blade").
	  · Avisa a tu cliente ("init"): MeleeClient enseña la mira (Assets > MeleeGui).

	UN GOLPE, PASO A PASO:
	  1. (cliente) MeleeClient: clic / toque / RT → MeleeRemote:FireServer("Swing").
	     Mantener pulsado encadena el combo.
	  2. (servidor) MeleeService.swing: ¿estás quieto ("idle") y puedes actuar (no
	     aturdido, no congelado)? → elige el siguiente golpe del combo (Swings),
	     reproduce la pose y, a los 0.07 s, abre la HITBOX: manda a tu cliente
	     "startray" (qué grupo de puntos y cuánto dura: 1.35 × Speed s).
	  3. (cliente) mientras dura, cada frame traza rayos entre la posición anterior y
	     la actual de cada punto. Lo que toca → MeleeRemote:FireServer("Hit", pieza,
	     posición, normal).
	  4. (servidor) MeleeService.onHit COMPRUEBA: que haya un golpe abierto y no haya
	     pasado su ventana; que no sea tu propio cuerpo; que no te esté esquivando con
	     slide; la distancia (rebobinada con LagCompensation, con un margen por lag);
	     un solo impacto por objetivo y golpe.
	  5. → DamageService.Apply(tú, él, daño, { Melee = true, Knockback, Effect }).
	     A la cabeza: × HeadMultiplier y aturde (HeadStun). Patadas: su empujón y
	     aturdimiento.
	  6. Sonidos de impacto y una onda en el punto del golpe.

	DEFENSAS (teclas en MeleeConfig > Keys):
	  X / LT      Bloquear: 1 s sin recibir daño de nada (te mueves al 30 %);
	              si te golpean durante el bloqueo, esquivas y tienes 0.4 s de inmunidad
	  V           Contraataque: si en 0.7 s te golpean de cerca, devuelves el golpe
	              (10 de daño, empujón y 1.2 s de aturdimiento). Si nadie te golpea,
	              5 s de espera
	  Z           Patada rápida (empuja lejos) · Y  Patada fuerte (más daño, más lenta)
	  (con mando: mantener LT y RT = contraataque, RB = patada, LB = patada fuerte)
	  Todo llega al servidor como MeleeRemote "Action", "Block"|"Counter"|"Kick"|
	  "HeavyKick" y lo resuelve MeleeService (DamageService le pregunta con
	  MeleeService.Defense antes de hacer daño).

	La velocidad mientras peleas se cambia con el atributo CombatSpeedMultiplier
	(nunca se toca WalkSpeed: lo administra el movimiento, parte 08).

--------------------------------------------------------------------------------
4. ESCOPETA (Hitscan): WeaponClient + WeaponModule
--------------------------------------------------------------------------------
	1. (cliente) WeaponClient apunta con la cámara (el centro de la pantalla con
	   Shift Lock, el ratón sin él), reproduce el sonido y el fogonazo AL MOMENTO
	   (para que no se note el retraso) → WeaponRemote:FireServer("Fire", tool,
	   dirección).
	2. (servidor) WeaponService comprueba que la Tool sea tuya y que la dirección sea
	   un número válido (si no, puntos al anti-trampas) → WeaponModule.Fire: ¿la tienes
	   en la mano, ha pasado el
	   cooldown, no estás aturdido/bloqueado/congelado? → lanza 6 perdigones con
	   dispersión contra las posiciones REBOBINADAS (LagCompensation.Raycast) →
	   DamageService.Apply por cada objetivo (9 × perdigones que le dieron).
	3. (servidor) Marca en tu personaje AttackClip/AttackSpeed/AttackStamp (los demás
	   animan tu disparo) y manda a todos WeaponRemote "Shot" (personaje, arma,
	   origen, puntos de impacto) → cada WeaponClient dibuja las trazadoras.

--------------------------------------------------------------------------------
5. EL RPG (Bazuca, Kind = "Tool")
--------------------------------------------------------------------------------
	Es una Tool con su LocalScript y su Script (ServerStorage > Weapons > Bazuca),
	casi como venía. WeaponService solo la entrega. Cambios para el juego:
	  · el daño de la explosión pasa por DamageService (reglas del modo, equipos,
	    escudo, quién mató a quién) en vez de TakeDamage;
	  · el disparo y la explosión hacen ruido (NoiseService): el ciego los oye;
	  · el cohete, la explosión y la sacudida los DIBUJA CADA CLIENTE: el servidor
	    manda ReplicatedStorage > RPG_GlobalFX ("Rocket" / "Explosion") →
	    ExplosionFxClient → ExplosionFx + GroundFx + CameraShake (no se replican
	    cientos de piezas: menos lag).
	Sus números de verdad (daño 40, radio 12, empujón 30, recarga 5.5 s) están en la
	tabla CONFIG de su Script; los de WeaponsConfig son solo para la tienda.

--------------------------------------------------------------------------------
6. HITBOX JUSTA CON LAG: LagCompensation + HitboxClient
--------------------------------------------------------------------------------
	El problema: tú ves a los demás un poco en el pasado (tu ping + el suyo + el
	suavizado de Roblox). Si el servidor comprobara el golpe contra donde están
	AHORA, fallarías golpes que en tu pantalla eran buenos.

	La solución:
	  · HitboxClient (cada cliente) manda en CADA frame su posición y giro con la hora
	    del servidor (HitboxRemote, UnreliableRemoteEvent). Es más fresco que la
	    replicación normal. Si se aleja demasiado de lo que ve el servidor
	    (MAX_DRIFT) o deja de llegar, se usa la del servidor.
	  · LagCompensation guarda 1 s de historial de cada personaje.
	  · RewindTime(atacante, objetivo) = ahora − (ping del atacante + medio ping del
	    objetivo + 0.1 s), como mucho 0.45 s atrás. Es "lo que el atacante veía".
	  · RootAt / PartPositionAt / Raycast usan esas posiciones del pasado.
	  · Slide: mientras alguien se desliza (SlideStamp) su caja es baja y alargada: los
	    golpes altos le pasan por encima (DodgedBySlide).
	Lo usan MeleeService, WeaponModule y CatchService.

--------------------------------------------------------------------------------
7. ATRAPAR (Tag y King): CatchClient + CatchService
--------------------------------------------------------------------------------
	No hay armas. Clic al vacío (si el clic cae en un botón de la UI no cuenta), toque
	en el mundo o RT → animación de atrapar → CatchRemote "Catch" → CatchService
	busca al más cercano de OTRO papel en tu alcance (rebobinado) →
	DamageService.Apply con 0 de daño y Melee = true (el Parry también lo para) → la
	regla del modo dice "push" → mode.OnHit hace el cambio. (Detalles: parte 05.)

--------------------------------------------------------------------------------
8. MORIR: RAGDOLL, QUIÉN TE MATÓ Y LA PANTALLA DE MUERTE
--------------------------------------------------------------------------------
	· RagdollService: los personajes no se rompen al morir
	  (BreakJointsOnDeath = false); al morir, cuello, hombros y caderas pasan a ser
	  BallSocketConstraints, cada extremidad recibe un colisionador y todo el cuerpo
	  va al grupo de colisión "Ragdoll" (choca con el mapa, no con los vivos). La
	  física la lleva el servidor (todos ven el mismo cuerpo) y sale despedido desde
	  quien te mató. Atributo "Ragdoll" = true en el personaje.
	· Quién te mató: el último que te golpeó en los 10 s anteriores
	  (DamageService.GetKiller). Con qué: la Source de ese golpe (nombre del arma o
	  de la habilidad). Si caíste al vacío: "fell".
	· RoundModule decide qué pasa contigo (parte 04) y DeathClient enseña el motivo.

--------------------------------------------------------------------------------
9. ESTADOS QUE TE IMPIDEN ACTUAR (atributos del personaje)
--------------------------------------------------------------------------------
	StunnedUntil      aturdido (hora del servidor): ni moverte ni atacar ni habilidades
	MovementLocked    inmovilizado (cargando la autodestrucción)
	Frozen            congelado mientras todos cargan el mapa
	ChannelEnds       cargando la autodestrucción: además eres invulnerable
	ShieldUntil       escudo: ningún daño
	ParryUntil / ParryFailUntil   ventanas del Parry
	Ragdoll           eres un muñeco de trapo (muerto)
	Todos los sistemas (MovementController, AbilityService, WeaponModule,
	MeleeService, CatchService) miran estos mismos atributos antes de dejarte hacer
	algo. Si inventas un estado nuevo que bloquee acciones, hazlo con un atributo y
	añádelo en esas comprobaciones.
]==]

return nil
