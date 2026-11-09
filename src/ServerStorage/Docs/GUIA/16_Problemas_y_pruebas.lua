--[==[
================================================================================
	GUÍA DE SEE OR DIE — 16 · CÓMO PROBAR Y QUÉ HACER CUANDO ALGO FALLA
================================================================================

--------------------------------------------------------------------------------
1. FORMAS DE PROBAR EN STUDIO
--------------------------------------------------------------------------------
	Play (F5)              tú solo. Con Settings > RoundConfig > STUDIO_SOLO_TEST =
	                       true la ronda empieza con 1 jugador y sale un muñeco para
	                       golpear. STUDIO_SOLO_ROLE elige tu papel; FORCE_MODE, el modo.
	Varios jugadores       Prueba (Test) > Clientes y servidores > 2 o 3 jugadores >
	                       Iniciar. Abre un servidor y una ventana por jugador: así se
	                       prueban de verdad rondas, votos, daño entre jugadores, el
	                       sound-o-meter que ve el ciego y la lag compensation.
	Móvil                  Prueba > Dispositivo: elige un móvil y Play.
	Mando                  conecta uno y tócalo durante el Play.
	Ver los dos lados      durante el Play, el botón "Cliente / Servidor" de la barra
	                       de Prueba cambia el Explorador entre lo que ve tu cliente y lo
	                       que ve el servidor (útil para ver si algo se replicó).

	Lo que en Studio funciona distinto:
	  · Admin: los jugadores de prueba locales tienen nivel 3 (AdminConfig.StudioLevel).
	  · Anti-trampas: solo avisa en la consola, nunca expulsa.
	  · Datos: sin "Enable Studio Access to API Services" (Game Settings > Security) no
	    se lee ni se guarda nada (empiezas con un perfil nuevo cada vez). Con eso
	    activado se usan los datos REALES del juego (cuidado).
	  · Compras: con Ids reales salen como compras de PRUEBA (no cobran).
	  · Baneos: no funcionan sin publicar.
	  · Tablas globales, códigos en directo y eventos globales: necesitan el acceso a
	    la API; si no, salen vacíos o no se reparten (sin errores).

--------------------------------------------------------------------------------
2. LEER LA CONSOLA (ventana Output)
--------------------------------------------------------------------------------
	· Los avisos del juego empiezan con el nombre del script: "[RoundModule] ...",
	  "[DataService] ...", "[AntiCheat] ...", "[Admin] ...", "[WeaponService] ...".
	· Rojo = error: el texto dice el script y la línea; haz doble clic para ir allí.
	· Naranja = aviso (warn): algo no estaba como esperaba pero el juego siguió.
	· En el juego publicado: F9 abre la consola de desarrollador (pestaña Server para
	  ver los avisos del servidor, si eres el dueño).

	Para ver el ESTADO de algo: dale a Play y mira atributos en Propiedades:
	  Workspace     RoundStatus, RoundMode, EligiblePlayers, PhaseEndsAt...
	  Players > tú  Status, Role, Team, InMenu, Alive, Blind, AdminLevel...
	  tu personaje  StunnedUntil, Frozen, DashStamp, ShieldUntil...
	Y la consola de admin (F2): roundinfo · info me · acscore me.

--------------------------------------------------------------------------------
3. PROBLEMAS FRECUENTES
--------------------------------------------------------------------------------
	"La ronda no empieza / siempre pone que esperan jugadores"
	  · Hacen falta MIN_PLAYERS (2) ELEGIBLES: que hayan pulsado PLAY (InMenu = false),
	    no estén en "Not playing" ni en el tutorial y tengan personaje.
	  · Solo en Studio: STUDIO_SOLO_TEST = true para jugar solo.
	  · Mira el atributo EligiblePlayers del Workspace.

	"Siempre sale el mismo modo" → RoundConfig.FORCE_MODE tiene un valor (pon nil) o
	  alguien usó nextmode.

	"No hay votación de mapa" → hay menos de 3 mapas en ServerStorage > Maps (se elige
	  uno al azar). "Se salta la ronda al cargar el mapa" → al mapa le falta
	  RoundSpawns > Blind / Survivors (aviso en la consola).

	"El juego me devuelve hacia atrás al moverme" → el anti-trampas. Mira "[AntiCheat]"
	  en la consola. Si lo provoca TU código (mover o acelerar a alguien desde el
	  servidor), usa PlayerManager:MoveCharacter / AdminFun.Move y los atributos de
	  velocidad (receta R19).

	"Un botón no hace nada"
	  · ¿Le cambiaste el nombre? El script ya no lo encuentra (busca avisos).
	  · ¿Hay algo transparente encima que se lleva el clic? (un Frame con Active, otra
	    pantalla con más DisplayOrder, el Blocker de la tienda).
	  · Si usa OpensPanel: tiene que estar DENTRO de un panel registrado.
	  · ¿Su panel es solo del lobby (LobbyOnly) y estás en partida?

	"Una pantalla no aparece"
	  · ¿La está ocultando GuiVisibilityController? (alguien llamó Hide con su clave y
	    nunca Show: suele ser un error a medias; busca el error rojo anterior).
	  · ¿ScreenGui.Enabled o el Panel están en false? (PanelController pone Visible =
	    false a los paneles al registrarlos: se abren con Open).

	"Una animación no se ve" → publicada en tu cuenta en vez de en el GRUPO; ruta mal
	  escrita; mira el aviso de AnimatorModule en la consola.

	"Un arma no aparece" → la Tool de ServerStorage > Weapons no se llama igual que su
	  clave de WeaponsConfig (aviso "[WeaponService] No existe el arma").

	"Una compra no entrega" → en la consola: "Compra de un producto desconocido" = el
	  Id de ShopConfig.Products no coincide con el del Dashboard. Si no se pudo
	  guardar, Roblox la vuelve a intentar más tarde (no se pierde el dinero).

	"Un comando nuevo no sale" → faltan los DOS ModuleScripts ("x" y "xServer"), el
	  nombre no coincide, o tu nivel (atributo AdminLevel) es menor que el de su Group.

	"El ciego no ve bien el mapa" → demasiadas piezas sueltas: agrúpalas en modelos
	  (Roblox dibuja como mucho 31 Highlights).

	"He cambiado algo y en el juego no se ve" → falta PUBLICAR (Archivo > Publicar en
	  Roblox). Los servidores que ya estaban abiertos siguen con la versión vieja hasta
	  que se cierran (o los cierras con shutdown).

	"Hago require desde la barra de comandos durante el Play y no cambia nada" → es
	  OTRA copia del módulo (parte 02). Prueba con los comandos de admin o con el juego.

	"Studio subraya cosas en rojo/naranja en un script (--!strict)" → son avisos de
	  tipos. No siempre son errores al ejecutar, pero conviene arreglarlos.

	AVISOS DE LA CONSOLA QUE PUEDES IGNORAR (salen al darle a Play, son normales):
	  · "[Cmdr] Ignored default command "ban" because a custom developer command is
	    already registered..." → el juego tiene sus propios ban, respawn, unban, bring.
	  · "[Admin] <tu nombre> entra con nivel 3" → AdminService te dio nivel de admin.
	  · "Requiring asset 257460689 ... SkyboxInserter" y "ContentId:
	    rbxassetid://203785492 failed due to: Asset type does not match" → los provoca un
	    plugin de tu Studio (SkyboxInserter), no el juego. En el juego publicado no salen.

--------------------------------------------------------------------------------
4. ANTES DE PUBLICAR (lista)
--------------------------------------------------------------------------------
	[ ] Play sin errores rojos en la consola.
	[ ] Si tocaste rondas, combate o votos: prueba con 2-3 jugadores.
	[ ] Tiempos de RoundConfig como deben estar (los STUDIO_* no afectan al juego
	    publicado, pero INTERMISSION_TIME, ROUND_TIME, etc. sí).
	[ ] Si cambiaste código: regenera la Reference (receta R21).
	[ ] Archivo > Guardar en Roblox y Archivo > Publicar en Roblox.
	[ ] El juego sigue en privado (no cambies el acceso).

--------------------------------------------------------------------------------
5. COSAS QUE SABEMOS QUE ESTÁN PENDIENTES O A MEDIAS (a 2026-11-07)
--------------------------------------------------------------------------------
	· Audio propio sin subir (suenan los de reserva) → parte 14.
	· Iconos: muchas habilidades, modos, armas y emotes usan "IconQuestion".
	· Logros que faltan por crear: TODO.md (carpeta del proyecto).
	· Móvil y mando adaptados pero sin probar en un dispositivo real.
	· La lista de jugadores no tiene botón en móvil ni en mando.
	· Restos sin uso: Shared > Modules > ClickAnimationModule, Server > Modules >
	  ModuleScript (vacío), StarterGui > ScreenGui y StarterGui > Modules (vacíos), y
	  en ServerStorage las carpetas de copias (OldAssets, new, work, UiBackups...).
	· La carpeta src/ del ordenador es una copia exacta de Studio desde el 2026-11-07
	  (también la GUIA). Cada cambio que hagas en Studio la deja atrás otra vez: Studio
	  manda.
]==]

return nil
