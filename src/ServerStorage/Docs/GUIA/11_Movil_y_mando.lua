--[==[
================================================================================
	GUÍA DE SEE OR DIE — 11 · MÓVIL Y MANDO
	InputController · PlatformControlsClient · ContextActionService · PanelController
================================================================================

--------------------------------------------------------------------------------
1. ¿CON QUÉ ESTÁ JUGANDO? (Shared > Controllers > InputController)
--------------------------------------------------------------------------------
	InputController.GetMode() → "Keyboard" | "Touch" | "Gamepad"
	  · Empieza según el dispositivo (un móvil sin teclado = Touch; una consola sin
	    teclado = Gamepad) y CAMBIA en cuanto usas otra cosa (si conectas un mando al
	    PC y lo tocas, pasa a Gamepad).
	  · InputController.Changed:Connect(function(modo) ... end) para reaccionar.
	  · También pone el atributo local "InputMode" en el jugador.

	Insignias de tecla (la letra pequeña encima de cada botón de la UI):
	  InputController.ApplyBadge(etiqueta, teclaTeclado, botónMando)
	    Teclado → la letra ("Q").
	    Mando   → el ICONO real del botón del mando que se está usando (Xbox,
	              PlayStation...: UserInputService:GetImageForKeyCode) en el hijo
	              ImageLabel "PadIcon" de la etiqueta; la letra se borra.
	    Táctil  → nada (la insignia se oculta).
	  Cada TextLabel "Key" de la UI tiene ese hijo PadIcon (oculto por defecto,
	  editable en Studio). Si haces un botón nuevo con insignia, copia uno existente.
	  InputController.KeyLabel(tecla, botón) da solo el texto ("Q", "RB"...).
	  InputController.KeyImage(botón) da solo el icono.

--------------------------------------------------------------------------------
2. MÓVIL (táctil)
--------------------------------------------------------------------------------
	La IZQUIERDA no cambia: joystick de Roblox, barra MENU / SHOP y demás.
	La DERECHA son botones táctiles de Roblox, todos del mismo estilo que el de
	correr, colocados en arcos alrededor del botón de saltar:
	  arco 1 (cerca)   Dash, Slide, Arma, Correr, Shift Lock
	  arco 2           Habilidad 1, 2, 3 (y Silbar si vuelve a ser manual)
	  arco 3 (lejos)   Bloquear, Contraataque, Patada, Patada fuerte (solo con un arma
	                   cuerpo a cuerpo en la mano)
	Cómo se hace:
	  · Cada script crea su botón al enlazar su acción con ContextActionService:
	      ContextActionService:BindAction("AbilitySlot1", función, true, Enum.KeyCode.Q)
	    El "true" = crea botón táctil. Luego SetTitle (texto, p. ej. la cuenta atrás),
	    SetImage (icono). Lo hacen AbilitiesClient (dash, slide, habilidades),
	    WeaponSlotClient (arma), MeleeClient (combate) y CustomMovementController
	    (correr, Shift Lock).
	  · PlatformControlsClient los COLOCA cada 0.3 s (layoutTouch): busca cada acción
	    con ContextActionService:GetButton, mide el botón de saltar de Roblox y los
	    reparte en el arco. Las que no existen en ese momento dejan su hueco.
	    Ajustes en ese script: TOUCH_RINGS (qué acción va en cada arco y a qué
	    distancia), BUTTON_SCALE (0.78 = tamaño respecto a saltar), ARC_FROM / ARC_TO
	    (de 180° = izquierda de saltar a 275° = encima).
	  · En táctil la barra de habilidades del HUD (AbilityBar) y el botón del arma del
	    HUD (WeaponSlot) se ocultan: los sustituyen esos botones.
	  · Habilidades que se mantienen (Self-Destruct) se mantienen con el dedo.
	  · Primera persona: pellizco (abrir del todo entra, cerrar sale).
	  · Atrapar (Tag, King): tocar el mundo. Golpear: tocar el mundo.
	  · Emotes, tienda, menú: los botones de la izquierda.
	Si un botón tapa algo en una pantalla pequeña, cambia TOUCH_RINGS / BUTTON_SCALE.

--------------------------------------------------------------------------------
3. MANDO (consola o mando en PC)
--------------------------------------------------------------------------------
	Movimiento          stick izquierdo · A saltar · L3 esprintar (alterna)
	Cámara              stick derecho · R3 Shift Lock · R3 dos veces = primera persona
	Dash / Slide        B / Y
	Habilidades         X / RB / LB   (las ranuras 1, 2, 3)
	Atacar / atrapar    RT
	Combate cuerpo a    LT bloquear · manteniendo LT: RT contraataque, RB patada,
	cuerpo              LB patada fuerte (sin LT, RB/LB siguen siendo habilidades)
	Arma                cruceta izquierda (sacar / guardar)
	Menú / Tienda       cruceta arriba / cruceta derecha
	Emotes              cruceta abajo (abre la rueda)
	Pestañas de la tienda LB / RB
	En los paneles      cruceta para moverse, A pulsa, B vuelve (PanelController
	                    selecciona el botón principal al abrir)
	Menú principal y pantalla de muerte: se selecciona su botón principal.
	Teclas: Settings > MovementConfig > Keys (…Gamepad), MeleeConfig > Keys,
	AbilitiesConfig > SlotKeys (Gamepad).

	Prioridades: el combo de LT (MeleeClient, acción "MeleePadCombo") se enlaza con
	más prioridad que las habilidades, por eso RB/LB cambian de función solo mientras
	mantienes LT. Si añades otra acción a un botón ya usado, piensa la prioridad
	(ContextActionService:BindActionAtPriority).

--------------------------------------------------------------------------------
4. TECLADO Y RATÓN (para tener la tabla completa)
--------------------------------------------------------------------------------
	WASD moverse · Espacio saltar · Shift esprintar · Alt andar · Ctrl Shift Lock ·
	rueda zoom (del todo = primera persona) · E dash · C slide · Q R T habilidades ·
	F arma · clic atacar / disparar / atrapar · X bloquear · V contraataque ·
	Z patada · Y patada fuerte · G emotes (1-4 para elegir) · M menú · B tienda ·
	Q / E pestañas de la tienda · Tab lista de jugadores · F2 consola de admin

--------------------------------------------------------------------------------
5. TUTORIAL Y DISPOSITIVOS
--------------------------------------------------------------------------------
	El texto de cada paso cambia según el modo (TutorialConfig.Hints: teclado,
	táctil, mando) y en móvil y mando late el botón del HUD que hay que usar.

--------------------------------------------------------------------------------
6. LO QUE NO ESTÁ ADAPTADO (y por qué)
--------------------------------------------------------------------------------
	· La lista de jugadores (Tab) no tiene botón en móvil ni en mando: sale siempre
	  visible por defecto.
	· El "ratón libre" de tu script de primera persona no hace falta: el ratón se
	  suelta solo al abrir cualquier panel.

--------------------------------------------------------------------------------
7. CÓMO PROBARLO
--------------------------------------------------------------------------------
	· Móvil: en Studio, pestaña Prueba (Test) > Dispositivo (Device): elige un móvil y
	  dale a Play. Mira que los botones de la derecha no tapen nada.
	· Mando: conecta uno al PC y dale a Play; al tocarlo, las insignias cambian a los
	  iconos del mando.
	· Lo mejor: probar en un móvil y una consola de verdad con el juego publicado
	  (sigue en privado: solo el grupo).

--------------------------------------------------------------------------------
8. AÑADIR UNA ACCIÓN NUEVA QUE FUNCIONE EN LOS TRES
--------------------------------------------------------------------------------
	1. Tecla y botón de mando en el Config que toque.
	2. En tu LocalScript:
	     ContextActionService:BindAction("MiAccion", alPulsar, true, tecla, botónMando)
	     (el true crea el botón táctil; SetTitle / SetImage para su aspecto)
	3. Añade "MiAccion" a un arco de TOUCH_RINGS en PlatformControlsClient.
	4. Si tiene insignia en la UI: InputController.ApplyBadge(insignia, tecla, botón)
	   y llámala otra vez en InputController.Changed.
]==]

return nil
