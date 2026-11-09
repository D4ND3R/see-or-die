--[==[
================================================================================
	GUÍA DE SEE OR DIE — 09 · DATOS, TIENDA Y PREMIOS
	DataService/DataController · LoadoutService · ShopService/ShopClient ·
	RewardService · LiveOpsService · BadgeAwardService · GlobalStatsService
================================================================================

--------------------------------------------------------------------------------
1. EL PERFIL: LO QUE SE GUARDA DE CADA JUGADOR (DataService)
--------------------------------------------------------------------------------
	DataService es el ÚNICO que lee y escribe el DataStore de jugadores
	("PlayerData_v1", clave = UserId). En memoria: DataService.Get(jugador).

	  Coins          monedas
	  Wins           victorias (también atributo público "Wins": lista de jugadores)
	  Stats          Kills, Deaths, Rounds, CoinsEarned (para las clasificaciones)
	  Owned          lo que tienes: Abilities, Skins, Emotes, Weapons ({ [id] = true })
	  Loadout        habilidades equipadas: { Survivor = {...}, Blind = {...} }
	  Weapon / Skin  arma y skin equipadas (por defecto "Espada" y "Default")
	  EmoteSlots     emotes de la rueda (huecos "1".."8")
	  Settings       ajustes del panel SETTINGS (también atributos "Setting_<clave>")
	  Boost          multiplicador de monedas temporal { Multiplier, Until }
	  Receipts       compras con Robux ya entregadas (para no entregarlas dos veces)
	  DailyBought    lo comprado hoy en la tienda diaria
	  GrantedPasses  pases dados por comando o comprados (se guardan: no se pierden)
	  StudioPasses   pases simulados en Studio (solo en Studio)
	  Rewards        Daily { Streak, LastDay } · Group · Codes (canjeados) · Invites ·
	                 Tutorial
	Valores iniciales: defaultProfile (250 monedas, habilidades de serie, emotes Wave,
	Point, Laugh, Cheer...). Al leer, "sanitize" arregla y completa lo guardado.

	EL CLIENTE NO VE EL DATASTORE: recibe una COPIA por DataRemote ("Profile") cada vez
	que algo cambia (DataService.Publish). La guarda DataController:
		local DataController = require(Shared.Controllers.DataController)
		DataController.Get().Coins           -- mis monedas
		DataController.Owns("Skins", "Rainbow")
		DataController.HasPass("VIP")
		DataController.Changed:Connect(function(perfil) ... end)   -- redibujar
		DataController.On("Toast", function(datos) ... end)        -- otros avisos
	Otros avisos por DataRemote (DataService.Notify): "Toast" (aviso en el HUD),
	"CoinGain" (el +5), "SpinResult" (resultado de un giro premium), "Tutorial".
	Las monedas solo las ve su dueño.

	Funciones para cambiar datos (úsalas SIEMPRE; guardan y avisan al cliente):
	  AddCoins(jugador, n, cuentaComoGanadas?)  ganadas = suman a Stats.CoinsEarned
	  SpendCoins(jugador, n) → true/false       false si no le llega
	  Grant(jugador, tipo, id) → true/false      false si ya lo tenía
	  Owns(jugador, tipo, id) · AddStat(jugador, stat, n) · AddWin(jugador)
	  AddBoost(jugador, multiplicador, minutos)
	  HasPass / GrantPass / RevokePass(jugador, clave del pase)
	  MarkDirty(jugador)   si cambiaste la tabla a mano: marca para guardar y publica
	  Notify(jugador, tipo, datos)   aviso a su interfaz
	  IsLoaded(jugador)    ¿ya cargó? (las tiendas y premios esperan a esto)

--------------------------------------------------------------------------------
2. MONEDAS: DE DÓNDE SALEN Y EL MULTIPLICADOR
--------------------------------------------------------------------------------
	Se ganan con:
	  · Monedas del mapa (CoinService): 5 cada una; 18 + 3 por jugador (máx. 45);
	    reaparecen en otro sitio a los 12 s. Solo las recogen los vivos en partida.
	  · Premios de la ronda (RoundStats.Finish, ShopConfig.Economy.Rewards): participar
	    15 · ganar 60 · cada eliminación 15 · cada minuto vivo 10 · cada 10 s de rey 4.
	  · Recompensas diarias, grupo, invitaciones, tutorial, códigos (RewardService).
	  · Repetidos de un giro (devolución por rareza).
	  · Comandos y eventos de admin.
	El multiplicador de cada jugador (DataService.GetCoinMultiplier) multiplica las
	monedas del mapa y los premios de la ronda:
	  global (globalcoinmultiplier) × VIP 1.2 × pase "Coins x2" 2 × boost temporal

--------------------------------------------------------------------------------
3. LA TIENDA (ShopService + ShopClient, Settings > ShopConfig)
--------------------------------------------------------------------------------
	Pestañas: DAILY · ROLLS · PASSES · CURRENCY. Solo en el lobby.
	El cliente SOLO PIDE por ShopRemote (RemoteFunction):
	  ("GetShop")                    → la tienda diaria de hoy y cuánto falta
	  ("BuyDaily", hueco, "Coins"|"Robux")
	  ("Spin", clave del giro)       → resultado (o abre la compra si es premium)
	  ("BuyPass", clave del pase)
	  ("BuyProduct", clave)          monedas y multiplicadores
	El servidor limita (Throttle + 1 petición cada poco) y espera a que tus datos
	estén cargados.

	TIENDA DIARIA: 6 huecos (habilidad de superviviente, de ciego, 2 skins, emote,
	arma). Es LA MISMA en todos los servidores: la semilla es el día UTC (cambia a las
	00:00 UTC). Se paga según la rareza: Common/Uncommon monedas, Rare/Epic las dos,
	Legendary Robux. Precio en monedas = base × 0.85.

	GIROS (ROLLS):
	  Normales (monedas): Survivor 500 · Blind 500 · Weapon 600 · Skin 400 · Emote 350
	  Premium (Robux, productos Spin*Premium): mejores probabilidades
	  Probabilidades (ShopConfig.Odds):
	    Normal   Common 50 · Uncommon 30 · Rare 14 · Epic 5 · Legendary 1
	    Premium  Common 0 · Uncommon 30 · Rare 38 · Epic 22 · Legendary 10
	  Cómo decide el servidor (ShopService.performSpin): tira la rareza, busca objetos
	  de esa rareza (si no hay, baja de rareza), elige uno al azar, te lo da. Si ya lo
	  tenías: devolución en monedas (ShopConfig.DuplicateRefund: 60/120/250/500/1000).
	  Los emotes de los packs no salen en los giros.
	  El cliente recibe el resultado y SOLO ENTONCES anima la ruleta para que pare en
	  lo que ya te tocó (el resultado nunca lo decide la animación). REROLL = otro
	  giro igual.

	PASES (ShopConfig.Gamepasses, con sus Id reales):
	  VIP 299 R$          voto doble, nombre dorado en la lista de jugadores, +20 %
	                      monedas, skin "Golden VIP", etiqueta [VIP] en el chat
	  3 Abilities 149     llevas 3 habilidades de cada tipo
	  Double emote capacity 99   dos ruedas de emotes (8)
	  Party / Viral / Legend pack 149/149/199   4 emotes exclusivos cada uno
	  Coins x2 249        monedas dobles para siempre
	  (Los nombres sobre la cabeza son los normales de Roblox: el nombre dorado del VIP
	  sale en la lista de jugadores. El texto del pase lo dice así desde el 2026-11-07,
	  en ShopConfig y en la tarjeta fija ShopGui > Panel > Pages > Passes > Grid > VIP.)

	PRODUCTOS (ShopConfig.Products, se pueden comprar muchas veces):
	  Coins500/1500/4000/10000 · Boost2x15 / Boost2x60 / Boost3x30 · giros premium ·
	  Daily19..Daily199 (precios de la tienda diaria) · DailyRestore · DailySkip ·
	  Revive

--------------------------------------------------------------------------------
4. UNA COMPRA CON ROBUX, PASO A PASO
--------------------------------------------------------------------------------
	PRODUCTO (ej.: 500 monedas)
	  1. (cliente) ShopClient → ShopRemote:InvokeServer("BuyProduct", "Coins500").
	  2. (servidor) ShopService → MarketplaceService:PromptProductPurchase(jugador, Id).
	     Sale la ventana de Roblox. (En la tienda diaria, el servidor se apunta QUÉ
	     objeto quieres: el producto solo dice el precio.)
	  3. El jugador paga. Roblox llama a DataService.processReceipt (ProcessReceipt):
	     · si sus datos no han cargado → "NotProcessedYet" (Roblox lo reintentará),
	     · si ese recibo ya se entregó → "PurchaseGranted" (no se da dos veces),
	     · busca qué producto es por su Id y llama a ShopService (deliverProduct): da
	       las monedas / el boost / el giro / el objeto diario, o el manejador
	       registrado (Revive, DailyRestore, DailySkip con RegisterProductHandler),
	     · apunta el recibo y GUARDA AL MOMENTO. Solo si se guardó → "PurchaseGranted".
	  Así nunca se cobra sin entregar ni se entrega dos veces.
	PASE
	  ShopRemote "BuyPass" → MarketplaceService:PromptGamePassPurchase →
	  PromptGamePassPurchaseFinished → DataService.GrantPass (se guarda en
	  GrantedPasses) + aviso "pass activated!". Al entrar, HasPass también pregunta a
	  Roblox si lo tienes.
	En Studio las compras con Id real salen como compras de prueba (no cobran). Un
	Id = 0 en Studio se simula y en el juego publicado responde "Coming soon".

--------------------------------------------------------------------------------
5. EQUIPAR (LoadoutService, LoadoutRemote) — solo en el lobby
--------------------------------------------------------------------------------
	("SetAbilities", "Survivor"|"Blind", { ids })   InventoryClient
	("EquipWeapon", arma) · ("EquipSkin", skin)       ArmoryClient
	("SetEmoteSlot", hueco, emote | false)            EmotesClient
	("Setting", clave, valor)                         SettingsClient (en cualquier sitio)
	El servidor comprueba que lo tengas y que estés en el lobby (habilidades y arma)
	y devuelve (ok, motivo). Lo que se ve en la partida sale de aquí:
	LoadoutService.GetActiveAbilities, GetWeapon, GetSkin.

--------------------------------------------------------------------------------
6. RECOMPENSAS FUERA DE LA RONDA (RewardService, Settings > RewardsConfig)
--------------------------------------------------------------------------------
	RewardsRemote (RemoteFunction): ClaimDaily · RestoreDaily · SkipDaily ·
	ClaimGroup · Redeem(código). Un premio (Reward) puede llevar Coins, Boost, Spin
	(un giro gratis con su animación) y/o Item { Kind, Id } (si ya lo tiene, monedas).

	DIARIAS: 30 días seguidos, cada uno mejor (RewardsConfig.Daily.Days); el 31 vuelve
	al 1. El día cambia a las 00:00 UTC. Si faltas un día la racha se rompe: desde que
	vuelves tienes 24 h para salvarla con Robux (DailyRestore, 49 R$) o empiezas en el
	día 1. Con Robux también puedes adelantar el día siguiente (DailySkip, 29 R$). El
	panel se abre solo al entrar si hay premio (salvo que te vayan a ofrecer el
	tutorial). Datos: Rewards.Daily = { Streak, LastDay }.
	GRUPO: una vez por estar en el grupo IFD Studios: 750 monedas + x2 30 min
	(cabina del lobby, SocialRewardsClient).
	INVITACIONES: 300 por cada amigo distinto que entra por tu invitación o
	siguiéndote, más extras al llegar a ciertos totales. Se apunta en el DataStore
	"InviteCredits_v1" aunque estés desconectado; se cobra al entrar.
	TUTORIAL: 500 monedas + un giro de superviviente, una vez.
	CÓDIGOS: los fijos de RewardsConfig.Codes (RELEASE, SEEORDIE, WHISTLE) + los
	creados en directo con el comando addcode (LiveOpsService, parte 12). Cada
	código, una vez por cuenta. Se canjean en el menú principal (CODES) o en
	MENU > CODES (CodesClient).

--------------------------------------------------------------------------------
7. LOGROS (BadgeAwardService, Settings > BadgesConfig)
--------------------------------------------------------------------------------
	Cada logro: Id (del Creator Dashboard), Name, Description. Id = 0 = aún no
	creado (no se da, sin errores). Los umbrales están en BadgesConfig.Goals.
	Cuándo se dan:
	  · al entrar (First Time Playing, Met the Owner),
	  · cuando cambia tu perfil (rondas, victorias, eliminaciones, monedas, skins,
	    racha diaria, tutorial, VIP),
	  · al eliminar a alguien (DamageService.Killed: First Kill, Kamikaze, Bonk),
	  · al acabar la ronda (RoundModule → BadgeAwardService.OnRoundEnd: First Win,
	    Survivor, Untouchable, Speedrun, Silent Ninja, Coin Rush, Pacifist...),
	  · raros: Loudmouth (sound-o-meter al máximo), Disco Danger (emote junto al
	    ciego), Rubber Duck (tocar una pieza con la etiqueta "SecretDuck"), Touch
	    Grass (3 minutos quieto en el lobby).
	Crear logros: 5 gratis al día en el Creator Dashboard. NO gastes Robux. Lista de
	los que faltan: TODO.md en la carpeta del proyecto.

--------------------------------------------------------------------------------
8. CLASIFICACIONES GLOBALES (GlobalStatsService, Settings > LeaderboardsConfig)
--------------------------------------------------------------------------------
	Tablas: WINS (Wins) · ELIMINATIONS (Stats.Kills) · COINS (Stats.CoinsEarned) ·
	ROUNDS (Stats.Rounds). Una OrderedDataStore por tabla
	("Leaderboard_<Id>_<StoreVersion>"). Cada 120 s se suben las de los conectados
	(si cambiaron; también al salir) y cada 180 s se descargan los 50 primeros.
	Los clientes las piden con StatsRemote "Leaderboards": el panel LEADERBOARDS
	(LeaderboardClient, mosaico STATS del MENU) y los tableros del lobby
	(LobbyLeaderboardClient, Workspace > Leaderboards > Board_Wins, Board_Kills).
	Cambiar StoreVersion empieza las tablas de cero.
	Si el DataStore falla (o en Studio sin acceso a la API), salen vacías.
]==]

return nil
