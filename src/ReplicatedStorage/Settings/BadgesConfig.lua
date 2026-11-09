--[[
	BadgesConfig
	Tipo: ModuleScript
	Ruta: ReplicatedStorage > Settings > BadgesConfig

	Logros (badges) del juego. Los IDs son los del Creator Dashboard (SEE OR DIE,
	universo 10772152763). Id = 0: todavía no creado (no se da). Los da BadgeAwardService.

	Cada logro: Id, Name y Description (los textos del dashboard, en inglés) y cómo se
	consigue (comentario). Los umbrales numéricos están en Goals.
]]

local BadgesConfig = {}

BadgesConfig.Badges = {
	-- Básicos
	FirstTimePlaying = { Id = 748839888806466, Name = "First Time Playing", Description = "Welcome to SEE OR DIE! You joined the game for the first time." },
	MetTheOwner = { Id = 1407319722871331, Name = "Met the Owner", Description = "You played in the same server as the owner of SEE OR DIE!" },
	FirstWin = { Id = 1376576716170985, Name = "First Win", Description = "You won your first round!" },
	FirstKill = { Id = 1593484750129185, Name = "First Kill", Description = "You took down another player for the first time!" },

	-- Progreso (perfil del jugador)
	Rookie = { Id = 272881742294262, Name = "Rookie", Description = "Play 10 rounds." },
	Veteran = { Id = 0, Name = "Veteran", Description = "Play 100 rounds. You live here now." },
	TenWins = { Id = 2942957806295556, Name = "On a Roll", Description = "Win 10 rounds." },
	Champion = { Id = 0, Name = "Champion", Description = "Win 50 rounds." },
	Hunter = { Id = 3241065727212977, Name = "Hunter", Description = "Take down 25 players." },
	Predator = { Id = 0, Name = "Apex Predator", Description = "Take down 100 players." },
	PiggyBank = { Id = 0, Name = "Piggy Bank", Description = "Have 10,000 coins at once." },
	Fashionista = { Id = 0, Name = "Fashionista", Description = "Own 10 skins." },
	WeekStreak = { Id = 0, Name = "Creature of Habit", Description = "Reach a 7 day daily reward streak." },
	Graduate = { Id = 2370016190272188, Name = "Graduate", Description = "Complete the tutorial." },
	VeryImportant = { Id = 0, Name = "Very Important Player", Description = "Own the VIP pass." },

	-- Rondas
	Survivor = { Id = 3291018209923265, Name = "Survivor", Description = "Win a round as a survivor." },
	BlindChampion = { Id = 3736950816632390, Name = "Blind Rage", Description = "Win a round as the Blind." },
	Untouchable = { Id = 3557107180763976, Name = "Untouchable", Description = "Win a round without taking a single hit." },
	Massacre = { Id = 3705877426555278, Name = "Rampage", Description = "Take down 3 players in a single round." },
	Speedrun = { Id = 2259057406585933, Name = "Speedrunner", Description = "Win a round in under a minute." },
	SilentNinja = { Id = 3506706152742036, Name = "Silent Ninja", Description = "Win as a survivor without your noise meter ever passing QUIET." },
	CoinRush = { Id = 761827098063479, Name = "Coin Rush", Description = "Pick up 15 coins in a single round." },

	-- Cosas raras
	Loudmouth = { Id = 1143286982852853, Name = "Loudmouth", Description = "Max out your noise meter. The Blind says thanks." },
	DiscoDanger = { Id = 1841907714369958, Name = "Disco Danger", Description = "Dance right next to the Blind. Bold move." },
	Kamikaze = { Id = 0, Name = "Kamikaze", Description = "Take someone down with Self-Destruct." },
	Bonk = { Id = 0, Name = "Bonk!", Description = "Take someone down with your bare fists." },
	RubberDuck = { Id = 566133436550644, Name = "Quack?", Description = "Find the secret rubber duck hidden in the lobby." },
	TouchGrass = { Id = 3201054694932158, Name = "Touch Grass", Description = "Stand completely still in the lobby for 3 minutes." },
	Pacifist = { Id = 1326076975286569, Name = "Pacifist", Description = "Win a round without attacking anyone." },
}

-- Umbrales
BadgesConfig.Goals = {
	Rookie = 10,
	Veteran = 100,
	TenWins = 10,
	Champion = 50,
	Hunter = 25,
	Predator = 100,
	PiggyBank = 10000,
	Fashionista = 10,
	WeekStreak = 7,
	Massacre = 3,
	Speedrun = 60, -- segundos
	SilentNinja = 45, -- nivel de ruido máximo (QUIET)
	CoinRush = 15,
	DiscoDanger = 15, -- studs hasta el ciego
	TouchGrass = 180, -- segundos quieto
}

-- Dueño del grupo IFD Studios (holandaspeelman2)
BadgesConfig.OwnerUserId = 1335016916

-- Fuentes de daño que cuentan para Kamikaze / Bonk (DamageService: info.Source)
BadgesConfig.SelfDestructSource = "SelfDestruct"
BadgesConfig.FistsSource = "Puno"

return BadgesConfig
