--[==[
================================================================================
	GUÍA DE SEE OR DIE — 15 · RECETAS (paso a paso, con código)
================================================================================
	Cada receta dice QUÉ tocar, en qué ORDEN y CÓMO probarlo. El código está listo
	para copiar (los nombres de ejemplo: cámbialos por los tuyos). Después de
	cualquier cambio: Play, mira la ventana Output (sin errores rojos) y publica.

	ÍNDICE
	  R1  Cambiar tiempos, mínimo de jugadores o probar solo
	  R2  Una habilidad nueva
	  R3  Un modo de juego nuevo
	  R4  Un arma cuerpo a cuerpo nueva
	  R5  Un arma a distancia nueva (tipo escopeta)
	  R6  Una skin nueva
	  R7  Un emote nuevo
	  R8  Una animación nueva o cambiar una
	  R9  Un mapa nuevo
	  R10 Un comando de admin nuevo
	  R11 Un panel de UI nuevo
	  R12 Un ajuste nuevo en el panel SETTINGS
	  R13 Un código canjeable
	  R14 Un logro nuevo
	  R15 Un pase o producto de Robux nuevo
	  R16 Un ruido nuevo (que oiga el ciego)
	  R17 Un efecto nuevo que mande el servidor
	  R18 Un remoto nuevo (cliente → servidor) bien protegido
	  R19 Cambiar la velocidad de alguien desde el servidor
	  R20 Consejos de carga, créditos, precios y textos
	  R21 Regenerar la Reference después de cambiar código

--------------------------------------------------------------------------------
R1  CAMBIAR TIEMPOS, MÍNIMO DE JUGADORES O PROBAR SOLO
--------------------------------------------------------------------------------
	Settings > RoundConfig. Tiempos en segundos. MIN_PLAYERS = jugadores para empezar.
	Probar solo en Studio: STUDIO_SOLO_TEST = true, STUDIO_SOLO_ROLE = "blind" o
	"survivor", FORCE_MODE = "Classic" (o nil para votar). Si bajas tiempos para
	probar, devuélvelos antes de publicar. (Todo lo de STUDIO_ solo vale en Studio.)

--------------------------------------------------------------------------------
R2  UNA HABILIDAD NUEVA (ejemplo: "Second Wind": cura 20 y corres un 25 % más 3 s)
--------------------------------------------------------------------------------
	1. Settings > AbilitiesConfig > Abilities, añade (en el bloque de supervivientes):

		SecondWind = {
			Category = "Survivor",      -- "Survivor" o "Blind"
			Rarity = "Rare",            -- Common, Uncommon, Rare, Epic, Legendary
			Name = "Second Wind",
			Description = "Heal 20 health and run 25% faster for 3 seconds.",
			Icon = "IconQuestion",      -- clave de AssetIds.Images
			Cooldown = 24,
			Sound = "Heal",             -- lo oye quien la usa (SoundLibrary / Fallbacks)
			Vfx = "HealBloom",          -- partículas en quien la usa
			Amount = 20,
			SpeedMultiplier = 1.25,
			Duration = 3,
		},

	2. Server > Modules > AbilityService, dentro de la tabla HANDLERS (junto a Heal):

		SecondWind = function(player, character, root, ability)
			local humanoid = character:FindFirstChildOfClass("Humanoid")
			if not humanoid then
				return false            -- false = no se gasta el cooldown
			end
			humanoid.Health = math.min(humanoid.MaxHealth, humanoid.Health + ability.Amount)
			DamageService.SetTimed(character, "MovementSpeedMultiplier", ability.SpeedMultiplier, ability.Duration)
			EffectService.Play("Heal", root, player)   -- los DEMÁS ven el efecto
			return true
		end,

	3. ¿Necesita algo instantáneo en tu pantalla (un impulso, apuntar)? Entonces
	   también un handler en AbilitiesClient > HANDLERS (devuelve ok, argumento). Esta
	   no lo necesita: el de por defecto vale.
	4. ¿Que la oiga el ciego? Añade un ruido (R16) y en el handler del servidor:
	   NoiseService.Emit("SecondWind", root.Position, player).
	5. Cómo se consigue: ya entra sola en el giro de habilidades de superviviente y en
	   la tienda diaria (por su Category). Para tenerla de serie, añádela a
	   AbilitiesConfig.Slots.Survivor.StarterOwned.
	6. Probar: Play → consola F2 → giveability me SecondWind → MENU > Abilities →
	   equípala → juega una ronda (STUDIO_SOLO_TEST) → pulsa su tecla.

--------------------------------------------------------------------------------
R3  UN MODO DE JUEGO NUEVO (ejemplo: "Duo Blind": 2 ciegos con arma)
--------------------------------------------------------------------------------
	1. Settings > ModesConfig > Modes, añade:

		DuoBlind = {
			Id = "DuoBlind",          -- IGUAL que el nombre del ModuleScript
			Name = "Duo Blind",
			Short = "DUO BLIND",
			Description = "Two Blind players hunt everyone else. Survivors have no weapons.",
			Icon = "IconQuestion",
			Color = Color3.fromRGB(255, 80, 140),
			MinPlayers = 3,
			Order = 8,
		},

	2. Server > Modules > GameModes: nuevo ModuleScript llamado "DuoBlind":

		--!strict
		--[[
			Duo Blind
			Dos ciegos con arma contra el resto (sin armas).
			  · Ganan los ciegos si no queda ningún superviviente.
			  · Ganan los supervivientes vivos si mueren los dos ciegos o se acaba el tiempo.
		]]
		local GameModes = require(script.Parent)

		local DuoBlind = {}

		local function survivorsWin(ctx: GameModes.Context): GameModes.Result
			return {
				Winners = ctx.Alive("survivor"),
				Title = "SURVIVORS WIN!",
				Subtitle = "They outlasted both Blind players.",
				Color = Color3.fromRGB(110, 220, 140),
			}
		end

		local function blindWin(ctx: GameModes.Context): GameModes.Result
			local winners: { Player } = {}
			for _, player in ctx.Players do
				if player.Parent and player:GetAttribute("Role") == "blind" then
					table.insert(winners, player)
				end
			end
			return { Winners = winners, Title = "THE BLIND WIN!", Color = Color3.fromRGB(255, 95, 95) }
		end

		function DuoBlind.Setup(ctx: GameModes.Context)
			-- 2 ciegos (con su arma) a 1.1 de velocidad; supervivientes sin arma
			GameModes.SetupBlindVsSurvivors(ctx, 2, 1.1, false)
		end

		function DuoBlind.CheckWinner(ctx: GameModes.Context): GameModes.Result?
			if #ctx.Alive("blind") == 0 then
				return survivorsWin(ctx)
			elseif #ctx.Alive("survivor") == 0 then
				return blindWin(ctx)
			end
			return nil
		end

		function DuoBlind.OnTimeUp(ctx: GameModes.Context): GameModes.Result
			if #ctx.Alive("survivor") > 0 then
				return survivorsWin(ctx)
			end
			return blindWin(ctx)
		end

		return DuoBlind

	3. (Opcional) Título del principio: RoundGuiScript > teamText, añade un caso para
	   mode == "DuoBlind" si quieres un texto propio.
	4. (Opcional) Otras reglas: Rule, OnHit, OnKilled, Rescue, Cleanup (parte 05;
	   copia de Tag o King).
	5. Probar: FORCE_MODE = "DuoBlind" en RoundConfig, o el comando nextmode DuoBlind
	   (con 3 jugadores: Prueba > Clientes y servidores > 3 jugadores).

--------------------------------------------------------------------------------
R4  UN ARMA CUERPO A CUERPO NUEVA (ejemplo: "Katana")
--------------------------------------------------------------------------------
	1. La Tool: duplica ServerStorage > Weapons > Espada, llámala "Katana" y cambia
	   su modelo. Tiene que tener "Handle" y la pieza que golpea con el nombre que
	   pongas en HitParts (la espada usa "Blade"), soldadas al Handle.
	2. Settings > WeaponsConfig: duplica el bloque Espada = table.freeze({...}),
	   cámbiale la clave a Katana y DisplayName, Description, Rarity, Order (7), Icon.
	   Quita StarterOwned (así sale en el giro de armas y en la diaria) o ponlo a
	   true (la tiene todo el mundo). Clips = AnimationsConfig.List(
	   AnimationsConfig.Weapons.Katana).
	3. Settings > AnimationsConfig > Weapons: Katana = { "Attack1", "Attack2" },
	4. Settings > MeleeConfig > Weapons (aquí está el daño DE VERDAD):

		Katana = {
			Damage = 30,
			Reach = 10,                 -- distancia máxima que acepta el servidor
			Knockback = 10,
			Hitbox = "Weapon",          -- puntos a lo largo de HitParts
			HitParts = { "Blade" },
			HitEffect = "SwordHit",     -- efecto de EffectsConfig al acertar
			Swings = {                  -- el combo, en orden
				{ Limb = "Right Arm", Pose = "swing1", Speed = 0.33 },
				{ Limb = "Right Arm", Pose = "swing3", Speed = 0.36 },
			},
		},
	   (Block, Counter, Kick, HeavyKick: si no los pones, usa los de DEFAULTS.)
	5. Probar: giveweapon me Katana → MENU > Weapons → equípala → ronda en la que te
	   den arma (Classic como ciego), o en plena ronda: weapon me Katana.

--------------------------------------------------------------------------------
R5  UN ARMA A DISTANCIA NUEVA (tipo escopeta, Kind = "Hitscan")
--------------------------------------------------------------------------------
	1. Tool en ServerStorage > Weapons con Handle (duplica Escopeta).
	2. WeaponsConfig: duplica el bloque Escopeta y cambia: Damage (por perdigón),
	   Pellets, Spread (grados), Range, Cooldown, Knockback, FireSound, MuzzleVfx,
	   ImpactVfx, HitEffect. Kind = "Hitscan" (instantáneo) o "Projectile" (cohete).
	3. Lo dispara WeaponClient/WeaponModule solos: no hay que tocar código.
	Si quieres un arma con su propia lógica (como el RPG): Kind = "Tool" y la Tool
	lleva sus scripts; el daño SIEMPRE con DamageService.Apply / Explode.

--------------------------------------------------------------------------------
R6  UNA SKIN NUEVA
--------------------------------------------------------------------------------
	Settings > SkinsConfig, añade (vale para TODAS las armas):

		Ice = {
			Name = "Ice",
			Description = "Frozen solid.",
			Rarity = "Rare",
			Order = 12,
			Style = "Recolor",           -- "Recolor" | "Rainbow" | "Sausage"
			Swatch = Color3.fromRGB(150, 220, 255),   -- color del icono en la UI
			Color = Color3.fromRGB(150, 220, 255),
			Material = Enum.Material.Ice,
			Effect = "Sparkles",         -- opcional: "Sparkles" | "Fire" | "Particles"
		},
	Sale sola en el giro de skins y en la diaria. Exclusive = "VIP" = solo con el pase
	(no sale en giros). Probar: giveskin me Ice → MENU > Weapons > Skins.

--------------------------------------------------------------------------------
R7  UN EMOTE NUEVO
--------------------------------------------------------------------------------
	1. Haz la animación (R6) y PUBLÍCALA EN EL GRUPO IFD Studios (si la publicas en tu
	   cuenta personal, en el juego del grupo no se ve).
	2. ReplicatedStorage > Shared > Animations > Emotes: nueva Animation con ese
	   AnimationId, llamada como el emote (p. ej. "My Dance").
	3. Settings > EmotesConfig > Emotes:
		MyDance = { Name = "My Dance", Rarity = "Rare", Order = 68, Clip = "Emotes/My Dance" },
	   Opcionales: Speed, StarterOwned = true (lo tiene todo el mundo), Pack =
	   "EmotePack" (lo da ese pase y no sale en los giros).
	4. El icono es automático (tu personaje bailando). Probar: giveemote me MyDance
	   → MENU > Emotes → ponlo en la rueda → G.

--------------------------------------------------------------------------------
R8  UNA ANIMACIÓN NUEVA O CAMBIAR UNA
--------------------------------------------------------------------------------
	Cambiar: Settings > AnimationsConfig, cambia el valor ("Walk", "rbxassetid://…").
	Nueva: publícala en el grupo, crea una Animation en Shared > Animations con ese id
	y pon su ruta en el Config que la use. Si no se ve: mira la consola (AnimatorModule
	avisa una vez de cada animación que no carga) y que esté publicada en el GRUPO.

--------------------------------------------------------------------------------
R9  UN MAPA NUEVO
--------------------------------------------------------------------------------
	1. Constrúyelo donde quieras y agrúpalo en un Model. Muévelo a ServerStorage > Maps
	   (el juego lo copiará a x = 2500 en cada ronda y anclará todas sus piezas).
	2. OBLIGATORIO: una carpeta "RoundSpawns" con dos Parts: "Blind" (salida del ciego)
	   y "Survivors" (salida de los supervivientes). Sin eso el mapa se salta.
	3. Opcional:
	   · carpeta "Spawns" con Parts repartidas: puntos de salida de los modos que
	     reparten a todos (PureBlindness, King) y de reaparición;
	   · carpeta "CoinSpawns" con Parts: dónde salen las monedas (si no, al azar sobre
	     el suelo dentro del mapa; con el atributo "Bounds" (Vector3) limitas la zona);
	   · atributo "Thumbnail" = "rbxassetid://…" en el Model: imagen del cartel de
	     votación.
	4. Cuidado con el VACÍO: la altura de muerte es la parte más baja del mapa menos un
	   margen. No dejes piezas decorativas muy por debajo del suelo o la gente caerá
	   mucho antes de morir. Agrupa las piezas en modelos (mejor para el eco del ciego).
	5. Hacen falta al menos 3 mapas en Maps para la votación. Probar: choosemap
	   <Nombre> y espera a la ronda.

--------------------------------------------------------------------------------
R10 UN COMANDO DE ADMIN NUEVO (ejemplo: "coinsall", monedas a todo el servidor)
--------------------------------------------------------------------------------
	En ServerScriptService > Server > AdminCommands > Economy crea DOS ModuleScripts:

	"coinsall" (la definición):
		return {
			Name = "coinsall",
			Aliases = {},
			Description = "Gives coins to everyone in this server.",
			Group = "Economy",          -- nivel 2 (AdminConfig.CommandLevels)
			Args = {
				{ Type = "integer", Name = "Amount", Description = "How many." },
			},
		}

	"coinsallServer" (lo que hace; el nombre DEBE ser el del comando + "Server"):
		local Players = game:GetService("Players")
		local AdminService = require(game:GetService("ServerScriptService").Server.Modules.AdminService)
		local S = AdminService.Services

		return function(_, amount: number)
			for _, player in Players:GetPlayers() do
				S.DataService.AddCoins(player, amount, false)
			end
			return ("+%d coins to everyone in this server."):format(amount)
		end

	Se registra solo (AdminService registra todo AdminCommands). Probar: F2 →
	coinsall 100. Si mueves jugadores: AdminFun.Move. Textos para otros: filtrados.

--------------------------------------------------------------------------------
R11 UN PANEL DE UI NUEVO (ejemplo: "PatchNotes", novedades)
--------------------------------------------------------------------------------
	1. En Studio: duplica StarterGui > CreditsGui y llámalo "PatchNotesGui"
	   (ResetOnSpawn = false). Ya trae Panel (Title, Back, Close y la lista "List") y
	   Templates. En Templates borra "Row" y renombra "Section" (que es un TextLabel) a
	   "Row": el código de abajo clona un TextLabel. Todo en Scale.
	2. StarterPlayer > StarterPlayerScripts > Client: nuevo LocalScript
	   "PatchNotesClient":

		--!strict
		--[[
			PatchNotesClient
			Tipo: LocalScript
			Ruta: StarterPlayer > StarterPlayerScripts > Client > PatchNotesClient

			Panel de novedades (StarterGui > PatchNotesGui). Lo abre cualquier botón de
			un panel con el atributo OpensPanel = "PatchNotes".
			GUI: Panel > Title · Back · Close · List   Templates > Row (TextLabel)
		]]

		local Players = game:GetService("Players")
		local ReplicatedStorage = game:GetService("ReplicatedStorage")

		local Controllers = ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Controllers")
		local PanelController = require(Controllers:WaitForChild("PanelController"))
		local UiVfxController = require(Controllers:WaitForChild("UiVfxController"))

		-- Lo ideal es moverlo a un Config de Settings (regla: los datos, fuera de la lógica)
		local NOTES = {
			"New mode: Duo Blind!",
			"The Katana is in the weapon spin.",
		}

		local gui = Players.LocalPlayer:WaitForChild("PlayerGui"):WaitForChild("PatchNotesGui")
		local panel = gui:WaitForChild("Panel") :: GuiObject
		local list = panel:WaitForChild("List")
		local rowTemplate = gui:WaitForChild("Templates"):WaitForChild("Row") :: TextLabel

		local function render()
			for _, child in list:GetChildren() do
				if child:IsA("GuiObject") then
					child:Destroy()
				end
			end
			for index, line in NOTES do
				local row = rowTemplate:Clone()
				row.Name = "Row" .. index
				row.LayoutOrder = index
				row.Text = line
				row.Parent = list
			end
		end

		PanelController.Register("PatchNotes", panel, render)

		local closeButton = panel:FindFirstChild("Close")
		if closeButton and closeButton:IsA("GuiButton") then
			UiVfxController.BindButton(closeButton, { Sound = false })
			closeButton.Activated:Connect(function()
				PanelController.Close("PatchNotes")
			end)
		end

	3. El botón para abrirlo: en MenuGui > Hub > Tiles duplica CodesButton, llámalo
	   "PatchNotesButton", cambia su texto y pon su atributo OpensPanel =
	   "PatchNotes". (Funciona solo porque está DENTRO del panel Hub. Un botón fuera
	   de un panel registrado necesita PanelController.Open("PatchNotes") en código.)
	4. Si debe ocultarse con el resto del HUD, añade "PatchNotesGui" a
	   GuiVisibilityController.HUD_SCREENS.

--------------------------------------------------------------------------------
R12 UN AJUSTE NUEVO EN EL PANEL SETTINGS
--------------------------------------------------------------------------------
	1. Settings > PlayerSettingsConfig: copia una entrada de la lista y cambia Key,
	   Name, Description, Section ("Sound", "Camera & controls", "Graphics"), Icon,
	   Kind ("Toggle" o "Slider" con Min, Max, Step, Suffix), Default y Order.
	2. Client > SettingsClient > tabla APPLY: lo que hace al cambiar:
		MiAjuste = function(v)
			-- v = true/false (Toggle) o el número (Slider)
		end,
	Se guarda solo (LoadoutRemote "Setting" → DataService) y llega como atributo
	"Setting_MiAjuste" del jugador. La fila del panel se crea sola.

--------------------------------------------------------------------------------
R13 UN CÓDIGO CANJEABLE
--------------------------------------------------------------------------------
	Fijo (hay que publicar): Settings > RewardsConfig > Codes:
		SPOOKY = { Reward = { Coins = 250, Spin = "SkinNormal" } },
	  (Reward: Coins, Boost = { Multiplier, Minutes }, Spin, Item = { Kind, Id };
	  Expires = hora unix opcional.)
	En directo (sin publicar, en todos los servidores): comando addcode (parte 12).

--------------------------------------------------------------------------------
R14 UN LOGRO NUEVO
--------------------------------------------------------------------------------
	1. Créalo en el Creator Dashboard (5 gratis al día; NO gastes Robux) y copia su Id.
	2. Settings > BadgesConfig > Badges: MiLogro = { Id = 123..., Name = "...",
	   Description = "..." },
	3. Dónde se gana: en BadgeAwardService, llama a
	   BadgeAwardService.Award(jugador, "MiLogro") en el momento justo (al final de la
	   ronda: OnRoundEnd; al cambiar el perfil: el bloque de DataService.Changed; al
	   matar: el de DamageService.Killed). Si su Id es 0, se ignora sin errores.

--------------------------------------------------------------------------------
R15 UN PASE O PRODUCTO DE ROBUX NUEVO
--------------------------------------------------------------------------------
	1. Créalo en el Creator Dashboard (eso lo haces tú) y copia su Id.
	2. Pase: Settings > ShopConfig > Gamepasses (Id, Name, Robux, Icon, Perks) y su
	   clave en GamepassOrder. Qué da: compruébalo donde haga falta con
	   DataService.HasPass(jugador, "MiPase") (servidor) o DataController.HasPass
	   (cliente); si da objetos, en DataService.ApplyPassPerks.
	3. Producto: ShopConfig > Products, con Grant = { Coins = n } / { Boost = n,
	   Minutes = m } / { Spin = "..." } / { Handler = "MiCosa" }. Con Handler:
	   ShopService.RegisterProductHandler("MiCosa", function(jugador) ... return true end)
	   en el Start de tu servicio. Para que salga en la pestaña Currency: su clave en
	   CurrencyOrder.
	4. La tarjeta de la tienda: en ShopGui las tarjetas son instancias fijas con el
	   atributo PassId / ProductId / SpinId; duplica una y cambia el atributo.
	NO cambies los Ids de los que ya existen.

--------------------------------------------------------------------------------
R16 UN RUIDO NUEVO (que oiga el ciego)
--------------------------------------------------------------------------------
	1. Settings > GameplayConfig > Noises (copia Dash):
		MiRuido = { Label = "Firecracker", Icon = "IconQuestion", Sound = "Explosion",
			Vfx = "FireBurst", HearingRange = 120, IndicatorDuration = 2.5,
			Color = Color3.fromRGB(255, 160, 60), BlindRevealTime = 2 },
	2. Desde el servidor: NoiseService.Emit("MiRuido", posición, jugador)
	   (jugador = nil: suena sin revelar a nadie).

--------------------------------------------------------------------------------
R17 UN EFECTO NUEVO QUE MANDE EL SERVIDOR
--------------------------------------------------------------------------------
	1. Settings > EffectsConfig: MiEfecto = { Vfx = "FireBurst", Sound = "Explosion",
	   Scale = 1.5, Shake = { Radius = 30, Power = 0.3 } },
	   (Vfx = una plantilla de ReplicatedStorage > Assets > VFX > Gameplay; para una
	   nueva, duplica una plantilla y retócala.)
	2. Servidor: EffectService.Play("MiEfecto", parteOPosición).

--------------------------------------------------------------------------------
R18 UN REMOTO NUEVO BIEN PROTEGIDO
--------------------------------------------------------------------------------
	1. En Studio: ReplicatedStorage > Shared > Remotes > nuevo RemoteEvent "MiRemote".
	   AntiCheatService vigila solo el spam de todos los RemoteEvents de esa carpeta
	   (30 por segundo por defecto; límite propio en AntiCheatConfig.Remotes.PerSecond).
	2. Cliente:  MiRemote:FireServer("Accion", dato)
	3. Servidor (en el Start de tu servicio):
		local COOLDOWN = 1
		local lastUse: { [Player]: number } = {}
		MiRemote.OnServerEvent:Connect(function(player: Player, action: unknown, dato: unknown)
			if action ~= "Accion" or type(dato) ~= "string" then
				return                              -- datos raros: ignorar
			end
			if player:GetAttribute("Status") ~= "game" then
				return                              -- estado correcto
			end
			local now = os.clock()
			if now - (lastUse[player] or 0) < COOLDOWN then
				return                              -- cooldown en el servidor
			end
			lastUse[player] = now
			-- ... hacer la acción ...
		end)
	   Con RemoteFunction: if not AntiCheatService.Throttle(player, "MiRemote") then
	   return false end al principio y su límite en AntiCheatConfig.Throttle.
	   (Checklist completa: parte 13.)

--------------------------------------------------------------------------------
R19 CAMBIAR LA VELOCIDAD DE ALGUIEN DESDE EL SERVIDOR
--------------------------------------------------------------------------------
	Nunca Humanoid.WalkSpeed. Usa un atributo multiplicador del personaje:
		DamageService.SetTimed(character, "MovementSpeedMultiplier", 1.3, 5) -- 5 s
		character:SetAttribute("SlowMultiplier", 0.6)   -- hasta que lo quites (nil)
	Para mover a alguien: PlayerManager:MoveCharacter / ctx.Teleport / AdminFun.Move
	(si no, el anti-trampas lo devuelve atrás).

--------------------------------------------------------------------------------
R20 CONSEJOS DE CARGA, CRÉDITOS, PRECIOS Y TEXTOS
--------------------------------------------------------------------------------
	Consejos: Settings > TipsConfig · Créditos: CreditsConfig · Precios y
	probabilidades: ShopConfig (Prices, Odds, Spins) · Diarias: RewardsConfig.Daily ·
	Textos de modos: ModesConfig · de habilidades: AbilitiesConfig · Textos fijos de
	las pantallas: directamente en StarterGui (en inglés).

--------------------------------------------------------------------------------
R21 REGENERAR LA REFERENCE DESPUÉS DE CAMBIAR CÓDIGO
--------------------------------------------------------------------------------
	En la barra de comandos de Studio (Ver > Barra de comandos), en modo edición:
		require(game.ServerStorage.Docs.Reference.Generator:Clone())
	Reescribe Docs > Reference (1_Servidor ... 5_Cliente). Para que una función salga
	bien explicada, ponle un comentario justo encima en el código (o una línea en
	Docs > Reference > Descripciones: ["Modulo.funcion"] = "texto").
]==]

return nil
