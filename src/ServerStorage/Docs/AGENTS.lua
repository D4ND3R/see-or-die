--[=[
================================================================================
	AGENTS — instrucciones para asistentes de IA (como AGENTS.md / CLAUDE.md)
	Ruta: ServerStorage > Docs > AGENTS   (lee también ServerStorage > Docs > README)
================================================================================

REGLAS
	1. Este place de Studio es la FUENTE DE VERDAD. El dueño también edita a mano:
	   antes de cambiar un script, léelo en Studio (no te fíes de copias locales).
	   Si mantienes un espejo local (src/), actualízalo DESDE Studio, nunca al revés
	   sin comparar.
	2. Toda la UI vive en StarterGui como instancias editables. No generes interfaces
	   por código; los scripts solo rellenan textos, imágenes y visibilidad.
	3. La UI es 100 % Scale. No añadas scripts que reescalen o recoloquen la UI
	   (se quitaron a propósito). Para tamaños usa Scale + UIAspectRatioConstraint.
	4. Texto que ve el jugador: inglés. Comentarios y avisos de consola: español.
	   Habla con el dueño en español.
	5. Ajustes en ReplicatedStorage > Settings (*Config). No metas números mágicos en
	   los scripts si encajan en un Config.
	6. El servidor decide todo lo importante (daño, monedas, compras, cooldowns).
	   Nunca te fíes del cliente; valida y limita los remotes
	   (AntiCheatService.Throttle en RemoteFunctions).
	7. Iconos: solo arte del "Free Icon Pack" (marcado en AssetIds). Lo que no lo sea
	   usa IconQuestion como placeholder.
	8. No publiques el place ni cambies Ids de pases/productos sin permiso: lo hace el dueño.
	9. Prueba en Play (consola sin errores) antes de decir que algo funciona, y di
	   claramente lo que no pudiste probar.

	10. ScriptEditorService:UpdateSourceAsync es asíncrono: haz TODAS las sustituciones de un
	    script sobre un mismo texto y llama una sola vez (si no, solo queda la última).
	11. Comandos de admin: Server > AdminCommands (Cmdr). Todo lo peligroso pasa por
	    AdminConfig.CommandLevels; no saltes el hook BeforeRun de AdminService.

	12. Armas cuerpo a cuerpo: SIEMPRE con MeleeService (no crees otro sistema de golpes).
	    Nunca toques WalkSpeed (usa el atributo CombatSpeedMultiplier u otro de
	    MovementConfig.SpeedAttributes) ni escribas HumanoidRootPart.CFrame en el cliente
	    cada frame (pelea con el movimiento; usa AlignOrientation).
	13. Desde la barra de comandos / execute_luau, require() da OTRA copia de los módulos:
	    para probar en Play usa el juego real (comandos de admin, remotos), no esas copias.

ESTILO DE CÓDIGO
	--!strict, cabecera --[[ Nombre / Tipo / Ruta / qué hace ]] en cada script,
	servicios con GetService arriba, requires de Settings con
	ReplicatedStorage:WaitForChild("Settings"). Sigue el estilo del archivo que tocas.

MAPA RÁPIDO
	Rondas      Server/Modules/RoundModule (+ GameState, GameConfig, Settings/RoundConfig)
	Votos       VotationManager (mapa, plataformas MapChoose), ModeVoteService (modo)
	Paneles     Shared/Controllers/PanelController (+ atributo OpensPanel en botones)
	Barra izq.  StarterGui/MenuGui/Menu (MenuClient, PlatformControlsClient)
	HUD         StarterGui/HudGui (HudClient, AbilitiesClient, WeaponSlotClient)
]=]

return nil
