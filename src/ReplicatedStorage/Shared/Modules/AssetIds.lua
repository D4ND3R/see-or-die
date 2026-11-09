--!strict
--[[
	AssetIds
	Tipo: ModuleScript
	Ruta: ReplicatedStorage > Shared > Modules > AssetIds

	Imágenes subidas a Roblox. Images: iconos y piezas de interfaz. VfxTextures: texturas
	de partículas.

	Solo se usan vectores del Free Icon Pack (carpeta del proyecto). Las imágenes que no
	vienen del pack llevan un PLACEHOLDER hasta que se recreen (lista y descripciones en
	proyectgame/VECTORES.md): cuando tengas el vector nuevo, súbelo y cambia aquí su id.
	Originals guarda el id que tenía cada imagen antes del cambio (para volver atrás).
	Placeholders: claves que aún esperan su vector definitivo.
]]

local AssetIds = {}

AssetIds.Images = {
	-- Iconos de habilidades (assets/images/abilities, 256x256)
	AbilityAdrenaline = "rbxassetid://107135862465085",
	AbilityBlink = "rbxassetid://78651314685353",
	AbilityCharge = "rbxassetid://117326648414825",
	AbilityDash = "rbxassetid://73401836904557",
	AbilityDecoy = "rbxassetid://103844195442307",
	AbilityGhost = "rbxassetid://78604980582561",
	AbilityGrapple = "rbxassetid://122759013764866",
	AbilityHeal = "rbxassetid://112116951192907",
	AbilityLeap = "rbxassetid://85526318427237",
	AbilityLunge = "rbxassetid://131855364862142",
	AbilityMine = "rbxassetid://88740285686602",
	AbilityParry = "rbxassetid://138048834026401",
	AbilityQuake = "rbxassetid://137406646578041",
	AbilityReveal = "rbxassetid://90345168891956",
	AbilityRoar = "rbxassetid://111350148921829",
	AbilityScream = "rbxassetid://107283663799381",
	AbilitySelfDestruct = "rbxassetid://124239123043589",
	AbilityShield = "rbxassetid://107500081386847",
	AbilityStealth = "rbxassetid://114015870719536",
	AbilityStomp = "rbxassetid://77814047474100",
	AbilityTerminator = "rbxassetid://116308935307580",
	AbilityWhistle = "rbxassetid://87721215796215",
	PanelInventory = "rbxassetid://98696291437838",
	TabGeneral = "rbxassetid://110614041391739",
	TabSurvivor = "rbxassetid://115043898109690",
	TabBlind = "rbxassetid://101164694587613",
	ButtonConfirm = "rbxassetid://78090987803341", -- fondo original del juego (sin texto)
	ButtonInventory = "rbxassetid://75075437684394",
	CardCream = "rbxassetid://116177252877376", -- fondo original del juego (sin texto)
	CardEmerald = "rbxassetid://138737196981822", -- fondo original del juego (sin texto)
	CardSlate = "rbxassetid://102674179386634", -- fondo original del juego (sin texto)
	CardGold = "rbxassetid://103106063770777", -- fondo original del juego (sin texto)
	CardCoral = "rbxassetid://118610299931348",
	StripSlate = "rbxassetid://94672261146535", -- fondo original del juego (sin texto)
	StatusBase = "rbxassetid://83399337231988", -- fondo original del juego (sin texto)
	BarTimeFrame = "rbxassetid://121423330332786", -- fondo original del juego (sin texto)
	BarTimeFill = "rbxassetid://106877774882190", -- fondo original del juego (sin texto)
	BarHealthFrame = "rbxassetid://79516236354252",
	BarHealthFill = "rbxassetid://105360773555484",
	IconDash = "rbxassetid://126476742911244", -- Free Icon Pack
	IconWhistle = "rbxassetid://114998820491350", -- PLACEHOLDER
	IconSonar = "rbxassetid://120033950604994", -- PLACEHOLDER
	IconVision = "rbxassetid://74797206663478", -- PLACEHOLDER
	IconShield = "rbxassetid://116339982944047", -- Free Icon Pack
	IconSpring = "rbxassetid://85321433522880", -- Free Icon Pack
	IconBoombox = "rbxassetid://132124603493499", -- PLACEHOLDER
	IconBlindfold = "rbxassetid://75503052941591", -- PLACEHOLDER
	IconShadow = "rbxassetid://98975410538281", -- PLACEHOLDER
	IconElectricity = "rbxassetid://87429852218964", -- Free Icon Pack
	IconFire = "rbxassetid://115094800103275", -- Free Icon Pack
	IconKatana = "rbxassetid://128848093770105", -- PLACEHOLDER
	IconStaff = "rbxassetid://120636498361658", -- PLACEHOLDER
	IconSkull = "rbxassetid://100532500972795", -- Free Icon Pack
	IconCamera = "rbxassetid://136985564924749", -- PLACEHOLDER
	IconArrow = "rbxassetid://136966713499336", -- PLACEHOLDER
	IconTimer = "rbxassetid://122928498657310", -- Free Icon Pack
	IconSurvivorShoe = "rbxassetid://78849615651621", -- Free Icon Pack
	IconAbilitiesStar = "rbxassetid://82508667691825", -- Free Icon Pack
	CharacterBlind = "rbxassetid://94832761174380", -- PLACEHOLDER
	CharacterSurvivor = "rbxassetid://139911191106774", -- PLACEHOLDER
	IconMusicOn = "rbxassetid://71228217343589",
	IconMusicOff = "rbxassetid://100351644429307",
	IconSoundOn = "rbxassetid://76101058500104",
	IconSoundOff = "rbxassetid://94506906203385",
	IconClose = "rbxassetid://90849901866901",
	IconLock = "rbxassetid://96485332567999",
	IconWarning = "rbxassetid://88213324031437",
	IconCheck = "rbxassetid://109486194561864",
	IconPlayers = "rbxassetid://82486491740418",
	IconHouse = "rbxassetid://88251657868626",
	IconNoPlay = "rbxassetid://83724805851602",
	CardPlum = "rbxassetid://72183127789850", -- fondo original del juego (sin texto)
	StripSky = "rbxassetid://114282194706856",
	PanelStore = "rbxassetid://105856550662787",
	CardSky = "rbxassetid://110491178954740", -- fondo original del juego (sin texto)
	StripRed = "rbxassetid://111824294115562",
	BarEnergyFrame = "rbxassetid://120320840825872",
	CardRed = "rbxassetid://70889596226583", -- fondo original del juego (sin texto)
	PanelResults = "rbxassetid://87219904618449", -- fondo original del juego (sin texto)
	StripEmerald = "rbxassetid://117422852162284", -- fondo original del juego (sin texto)
	CounterCoins = "rbxassetid://128680154703352",
	BarEnergyFill = "rbxassetid://108002411746277",
	ButtonBack = "rbxassetid://91889989607718", -- fondo original del juego (sin texto)
	CardCobalt = "rbxassetid://79142148203759", -- fondo original del juego (sin texto)
	PanelDaily = "rbxassetid://138486847372868", -- fondo original del juego (sin texto)
	StripGold = "rbxassetid://78535556341356", -- fondo original del juego (sin texto)
	StripPlum = "rbxassetid://130630879376818", -- fondo original del juego (sin texto)
	StripCobalt = "rbxassetid://78260640020166", -- fondo original del juego (sin texto)
	PanelGameModes = "rbxassetid://71089020432278",
	CardPink = "rbxassetid://133703022132156",
	PanelAbilities = "rbxassetid://94123478873591",
	IconTrophyBig = "rbxassetid://107392995314538",
	StripCream = "rbxassetid://72811635052633",
	ButtonStore = "rbxassetid://122966825926914",
	PanelRewards = "rbxassetid://104739293848808",
	ButtonAbilities = "rbxassetid://100271454895297",
	IconCross = "rbxassetid://127501192177246",
	IconPistol = "rbxassetid://96232010691766", -- PLACEHOLDER
	IconGift = "rbxassetid://137764396510277",
	IconTarget = "rbxassetid://93214990638891",
	IconRocket = "rbxassetid://126241846815469",
	IconDiamonds = "rbxassetid://139704412323883",
	IconFists = "rbxassetid://119600508941392", -- PLACEHOLDER
	IconSettings = "rbxassetid://123068508896151", -- Free Icon Pack
	IconBomb = "rbxassetid://103215333346730",
	IconRobux = "rbxassetid://123460539275352",
	IconCart = "rbxassetid://85033599179055",
	IconMore = "rbxassetid://137408083938098",
	IconMountains = "rbxassetid://90017264232556", -- PLACEHOLDER
	IconCrystals = "rbxassetid://107530510677690", -- Free Icon Pack
	IconCoins = "rbxassetid://129007370773744", -- Free Icon Pack
	IconVip = "rbxassetid://134065433715222",
	IconPortal = "rbxassetid://86137230765582",
	IconLess = "rbxassetid://97680384295076",
	IconWheel = "rbxassetid://105706668470913",
	IconCrown = "rbxassetid://82675913987186",
	IconGem = "rbxassetid://108021691022706", -- Free Icon Pack
	IconMace = "rbxassetid://127338142606374", -- PLACEHOLDER
	IconCancel = "rbxassetid://101077802471717", -- Free Icon Pack
	IconHealth = "rbxassetid://77376686364831",
	IconCoinBig = "rbxassetid://129007370773744", -- Free Icon Pack
	IconArm = "rbxassetid://133273843894975",
	IconCoin = "rbxassetid://129007370773744",
	IconTeleporter = "rbxassetid://73813344368820",
	IconDevil = "rbxassetid://99002575589825",
	IconSkip = "rbxassetid://110466245875958",
	IconAura = "rbxassetid://118342130591866",
	IconLightning = "rbxassetid://87429852218964",
	IconRip = "rbxassetid://106322083919765",
	IconLuckyBlock = "rbxassetid://111982999225572",
	IconTrophy = "rbxassetid://103627675450769",
	IconSword = "rbxassetid://130729358666254",
	IconPotion = "rbxassetid://138028318464074",
	IconStar = "rbxassetid://114242971170000",
	IconMedal = "rbxassetid://82210206736430",
	IconEmote = "rbxassetid://123089077272496",
	IconPlus = "rbxassetid://138927314380162",
	IconChest = "rbxassetid://110811851521657",
	IconCalendar = "rbxassetid://138347751235661",
	IconMagnet = "rbxassetid://138282884667548",
	IconPlayer = "rbxassetid://116726113008629",
	IconHammer = "rbxassetid://108008661059303",
	IconInfo = "rbxassetid://127754187906451",
	IconTrail = "rbxassetid://120115791419627",
	IconHeart = "rbxassetid://116912466838329",
	IconClock = "rbxassetid://107911710537960",
	HudHealthFill = "rbxassetid://98815571069824", -- fondo original del juego (sin texto)
	HudEnergyFill = "rbxassetid://132177797853699",
	HudEnergyFrame = "rbxassetid://76648505644653",
	PanelStripes = "rbxassetid://109086786347792", -- patrón de rayas generado (no es un vector)
	HudHealthFrame = "rbxassetid://75606082637087", -- fondo original del juego (sin texto)
	GlyphBack = "rbxassetid://133940536257796", -- PLACEHOLDER
	GlyphClose = "rbxassetid://94691542528176", -- Free Icon Pack
	GlyphPlus = "rbxassetid://133110477329727", -- Free Icon Pack
	GlyphPlay = "rbxassetid://103274115214095",
	IconNut = "rbxassetid://87326750302836",
	IconGear = "rbxassetid://123068508896151", -- Free Icon Pack
	ClockFace = "rbxassetid://138303302274666", -- fondo original del juego (sin texto)
	ClockTicks = "rbxassetid://110574093720121", -- fondo original del juego (sin texto)
	-- IconGamepad: la imagen 129776695171792 fue bloqueada por moderación y no se usaba
	IconFriend = "rbxassetid://127362060072115", -- Free Icon Pack (nuevo)
	IconBrokenHeart = "rbxassetid://135316879279107", -- Free Icon Pack (nuevo)
	IconCodes = "rbxassetid://129354785957479", -- Free Icon Pack (nuevo)
	IconQuestion = "rbxassetid://130071567399276", -- Free Icon Pack (nuevo)
	IconAddPlayer = "rbxassetid://82721208707931", -- Free Icon Pack (nuevo)
}

AssetIds.VfxTextures = {
	badge = "rbxassetid://123186573858642",
	blade = "rbxassetid://134306280324952",
	bolt = "rbxassetid://71795709068302",
	coin = "rbxassetid://86087470383652",
	confetti = "rbxassetid://118885479070368",
	debris = "rbxassetid://105175760358697",
	diamonds = "rbxassetid://107382971658784",
	flame = "rbxassetid://89531599674413",
	gem = "rbxassetid://90441553011294",
	glow = "rbxassetid://86233012104449",
	heart = "rbxassetid://75389941983153",
	leaf = "rbxassetid://105432320490067",
	muzzle = "rbxassetid://133750054997132",
	ring = "rbxassetid://139071507429457",
	scan = "rbxassetid://98572394137219",
	slash = "rbxassetid://90846977410756",
	smoke = "rbxassetid://70488510065469",
	sparkle = "rbxassetid://133314201683526",
	speed = "rbxassetid://74518327717212",
	star = "rbxassetid://74584182028903",
	streak = "rbxassetid://103723537565180",
	swirl = "rbxassetid://122541504947976",
}

-- Id anterior de cada imagen sustituida (Full.zip o dibujada por código)
AssetIds.Originals = {
	IconFire = "rbxassetid://129903475731226",
	IconSpring = "rbxassetid://109941128040255",
	IconGem = "rbxassetid://90441553011294",
	IconCrystals = "rbxassetid://108499966897648",
	IconSettings = "rbxassetid://121207209747499",
	IconCancel = "rbxassetid://95404817375385",
	GlyphClose = "rbxassetid://133696498943404",
	IconSurvivorShoe = "rbxassetid://125263502288009",
	GlyphPlus = "rbxassetid://71095782049736",
	IconAbilitiesStar = "rbxassetid://101952343563553",
	IconTimer = "rbxassetid://105127709673026",
	IconSkull = "rbxassetid://134083618240973",
	IconDash = "rbxassetid://70846208424438",
	IconShield = "rbxassetid://92072736390916",
	IconWhistle = "rbxassetid://112717803706023",
	IconKatana = "rbxassetid://84783534472311",
	IconSonar = "rbxassetid://109702003895626",
	IconBlindfold = "rbxassetid://117427861922789",
	IconMountains = "rbxassetid://84476591994692",
	IconMace = "rbxassetid://89034121698771",
	IconPistol = "rbxassetid://105899987596349",
	IconCamera = "rbxassetid://105010459118587",
	CharacterBlind = "rbxassetid://116673351158137",
	GlyphBack = "rbxassetid://84046617313029",
	IconVision = "rbxassetid://127485671819728",
	IconBoombox = "rbxassetid://118487617316924",
	CharacterSurvivor = "rbxassetid://95074730951534",
	IconArrow = "rbxassetid://96276934767859",
	IconStaff = "rbxassetid://118863412015251",
	IconFists = "rbxassetid://79511797743741",
	IconShadow = "rbxassetid://131518464042487",
	PanelResults = "rbxassetid://87219904618449",
	ClockTicks = "rbxassetid://110574093720121",
	CardSky = "rbxassetid://110491178954740",
	CardGold = "rbxassetid://103106063770777",
	HudHealthFrame = "rbxassetid://75606082637087",
	CardEmerald = "rbxassetid://138737196981822",
	StripPlum = "rbxassetid://130630879376818",
	StripGold = "rbxassetid://78535556341356",
	CardCobalt = "rbxassetid://79142148203759",
	StripSlate = "rbxassetid://94672261146535",
	HudHealthFill = "rbxassetid://98815571069824",
	ButtonBack = "rbxassetid://91889989607718",
	ButtonConfirm = "rbxassetid://78090987803341",
	CardPlum = "rbxassetid://72183127789850",
	StripEmerald = "rbxassetid://117422852162284",
	StripCobalt = "rbxassetid://78260640020166",
	ClockFace = "rbxassetid://138303302274666",
	CardCream = "rbxassetid://116177252877376",
	PanelDaily = "rbxassetid://138486847372868",
	CardRed = "rbxassetid://70889596226583",
	BarTimeFrame = "rbxassetid://121423330332786",
	StatusBase = "rbxassetid://83399337231988",
	BarTimeFill = "rbxassetid://106877774882190",
	CardSlate = "rbxassetid://102674179386634",
	IconGear = "rbxassetid://121207209747499",
	IconCoins = "rbxassetid://136865491202415",
	IconCoinBig = "rbxassetid://86087470383652",
	IconElectricity = "rbxassetid://137847091877614",
}

-- Imágenes que aún son un placeholder
AssetIds.Placeholders = {
	IconWhistle = true,
	IconSonar = true,
	IconVision = true,
	IconBoombox = true,
	IconBlindfold = true,
	IconShadow = true,
	IconKatana = true,
	IconStaff = true,
	IconMace = true,
	IconPistol = true,
	IconFists = true,
	IconCamera = true,
	IconArrow = true,
	IconMountains = true,
	CharacterBlind = true,
	CharacterSurvivor = true,
	GlyphBack = true,
}

return AssetIds
