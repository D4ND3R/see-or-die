--!strict
--[[
	EmotesConfig
	Tipo: ModuleScript
	Ruta: ReplicatedStorage > Settings > EmotesConfig

	Emotes. Se equipan en la rueda (sección Emotes del menú) y se usan con G: sale la
	rueda y eliges uno. Sin pase hay una rueda de 4; con el pase "Doble capacidad de
	emotes" hay dos ruedas (8 emotes) que se cambian con las flechas de abajo.

	Clip: Animation en ReplicatedStorage > Shared > Animations > Emotes (publicadas en el
	grupo; las fuentes editables están en ServerStorage > AnimationSources > KeyframeSequences).
	Las reproduce el Animator del jugador y se replican solas; EmoteService las valida.
	Todas se repiten en bucle hasta que saltas, recibes daño o sacas un arma.
	StarterOwned = los tiene todo el mundo. Pack = clave del pase que lo da (EmotePack, EmotePack2,
	EmotePack3 en ShopConfig.Gamepasses; 4 emotes cada uno). El resto salen en la tienda diaria.
	Icono: el personaje del jugador haciendo el baile (EmotePreviewController).
	Speed (opcional): velocidad de la animación.
]]

export type EmoteSettings = {
	Name: string,
	Rarity: string,
	Order: number,
	Clip: string,
	Icon: string, -- icono de respaldo (donde se puede, se ve el personaje bailando)
	Speed: number?,
	StarterOwned: boolean?,
	Pack: string?,
}

local EmotesConfig = {}

EmotesConfig.WheelSize = 4
EmotesConfig.Wheels = 1
EmotesConfig.WheelsWithPass = 2 -- pase "Doble capacidad de emotes"
EmotesConfig.ToggleKey = Enum.KeyCode.G
EmotesConfig.GamepadKey = Enum.KeyCode.DPadDown

EmotesConfig.Emotes = {
	Emote67 = { Name = "67", Rarity = "Epic", Order = 1, Clip = "Emotes/67" },
	Area51RunThoseWhoKnow = { Name = "Area 51 Run", Rarity = "Common", Order = 2, Clip = "Emotes/Area 51 run (those who know)" },
	AronaDance = { Name = "Arona Dance", Rarity = "Epic", Order = 3, Clip = "Emotes/Arona Dance" },
	AuraFarm = { Name = "Aura Farm", Rarity = "Legendary", Order = 4, Clip = "Emotes/Aura Farm" },
	AuraSit = { Name = "Aura Sit", Rarity = "Uncommon", Order = 5, Clip = "Emotes/Aura Sit" },
	BigHand = { Name = "Big Hand", Rarity = "Epic", Order = 6, Clip = "Emotes/Big Hand" },
	BroThinksHisInAnEdit = { Name = "In An Edit", Rarity = "Rare", Order = 7, Clip = "Emotes/Bro thinks his in an edit" },
	BubblySit = { Name = "Bubbly Sit", Rarity = "Rare", Order = 8, Clip = "Emotes/Bubbly Sit" },
	CaliforniaGirls = { Name = "California Girls", Rarity = "Epic", Order = 9, Clip = "Emotes/California Girls", Pack = "EmotePack2" },
	Car = { Name = "Car", Rarity = "Common", Order = 10, Clip = "Emotes/Car" },
	CaramellaDance = { Name = "Caramella Dance", Rarity = "Common", Order = 11, Clip = "Emotes/Caramella Dance", StarterOwned = true },
	ConfessToMe = { Name = "Confess to me", Rarity = "Rare", Order = 12, Clip = "Emotes/Confess to me" },
	Dougie = { Name = "Dougie", Rarity = "Rare", Order = 13, Clip = "Emotes/Dougie", Pack = "EmotePack" },
	DruskiPopOut = { Name = "Druski Pop Out", Rarity = "Uncommon", Order = 14, Clip = "Emotes/Druski Pop Out" },
	ElectroSwing = { Name = "Electro Swing", Rarity = "Epic", Order = 15, Clip = "Emotes/Electro Swing", Pack = "EmotePack2" },
	FamilyGuyDeathPose = { Name = "Death Pose", Rarity = "Common", Order = 16, Clip = "Emotes/Family Guy Death Pose" },
	Fis = { Name = "Fis", Rarity = "Uncommon", Order = 17, Clip = "Emotes/Fis" },
	FlashStep = { Name = "Flash Step", Rarity = "Common", Order = 18, Clip = "Emotes/Flash Step" },
	Flight = { Name = "Flight", Rarity = "Epic", Order = 19, Clip = "Emotes/Flight" },
	GangnamStyle = { Name = "Gangnam Style", Rarity = "Epic", Order = 20, Clip = "Emotes/Gangnam Style", Pack = "EmotePack" },
	GetSturdy = { Name = "Get Sturdy", Rarity = "Legendary", Order = 21, Clip = "Emotes/GetSturdy" },
	Gmod = { Name = "Gmod", Rarity = "Epic", Order = 22, Clip = "Emotes/Gmod" },
	GorillazDare = { Name = "Gorillaz Dare", Rarity = "Rare", Order = 23, Clip = "Emotes/Gorillaz Dare" },
	Griddy = { Name = "Griddy", Rarity = "Rare", Order = 24, Clip = "Emotes/Griddy", Pack = "EmotePack" },
	HakiraDance = { Name = "Hakira Dance", Rarity = "Rare", Order = 25, Clip = "Emotes/Hakira Dance" },
	HeadSpin = { Name = "Head Spin", Rarity = "Common", Order = 26, Clip = "Emotes/Head Spin" },
	HeadlessHooper = { Name = "Headless Hooper", Rarity = "Legendary", Order = 27, Clip = "Emotes/Headless Hooper" },
	Headlock = { Name = "Headlock", Rarity = "Rare", Order = 28, Clip = "Emotes/Headlock" },
	Helicopter = { Name = "Helicopter", Rarity = "Common", Order = 29, Clip = "Emotes/Helicopter" },
	IWANNARUNAWAY = { Name = "I Wanna Run Away", Rarity = "Epic", Order = 30, Clip = "Emotes/I WANNA RUN AWAY" },
	JUMPSTYLEPARTYRomanceplanetDance = { Name = "Jumpstyle Party", Rarity = "Rare", Order = 31, Clip = "Emotes/JUMPSTYLE PARTY! (romanceplanet dance)" },
	KickingFeet = { Name = "Kicking feet", Rarity = "Epic", Order = 32, Clip = "Emotes/Kicking feet" },
	KneeSitting = { Name = "Knee Sitting", Rarity = "Uncommon", Order = 33, Clip = "Emotes/Knee Sitting" },
	Kotonai = { Name = "Kotonai", Rarity = "Legendary", Order = 34, Clip = "Emotes/Kotonai" },
	LockedInCursed = { Name = "Locked In", Rarity = "Uncommon", Order = 35, Clip = "Emotes/Locked in (cursed)" },
	LonelyLonely = { Name = "Lonely Lonely", Rarity = "Rare", Order = 36, Clip = "Emotes/Lonely Lonely" },
	Mafiaso = { Name = "Mafiaso", Rarity = "Rare", Order = 37, Clip = "Emotes/Mafiaso" },
	Mesmerizer = { Name = "Mesmerizer", Rarity = "Legendary", Order = 38, Clip = "Emotes/Mesmerizer", Pack = "EmotePack3" },
	MetroMan = { Name = "Metro Man", Rarity = "Common", Order = 39, Clip = "Emotes/MetroMan" },
	MichaelMyersBounce = { Name = "Michael Myers bounce", Rarity = "Uncommon", Order = 40, Clip = "Emotes/Michael Myers bounce" },
	Mosh = { Name = "Mosh", Rarity = "Common", Order = 41, Clip = "Emotes/Mosh" },
	Onion = { Name = "Onion", Rarity = "Common", Order = 42, Clip = "Emotes/Onion" },
	OrangeJustice = { Name = "Orange Justice", Rarity = "Rare", Order = 43, Clip = "Emotes/Orange Justice", Pack = "EmotePack" },
	PBJT = { Name = "PBJT", Rarity = "Common", Order = 44, Clip = "Emotes/P.B.J.T" },
	Possessed = { Name = "Possessed", Rarity = "Rare", Order = 45, Clip = "Emotes/Possessed" },
	RabbitHole = { Name = "Rabbit Hole", Rarity = "Common", Order = 46, Clip = "Emotes/RabbitHole" },
	RatDance = { Name = "Rat Dance", Rarity = "Rare", Order = 47, Clip = "Emotes/Rat Dance", Pack = "EmotePack2" },
	Rollie = { Name = "Rollie", Rarity = "Epic", Order = 48, Clip = "Emotes/Rollie" },
	RunAround = { Name = "Run Around", Rarity = "Epic", Order = 49, Clip = "Emotes/Run Around" },
	RussianDance = { Name = "Russian Dance", Rarity = "Rare", Order = 50, Clip = "Emotes/Russian Dance", Pack = "EmotePack3" },
	ScaryEntity = { Name = "Scary Entity", Rarity = "Epic", Order = 51, Clip = "Emotes/Scary Entity" },
	Shattered = { Name = "Shattered", Rarity = "Legendary", Order = 52, Clip = "Emotes/Shattered" },
	Shuffle = { Name = "Shuffle", Rarity = "Common", Order = 53, Clip = "Emotes/Shuffle", StarterOwned = true },
	Sit = { Name = "Sit", Rarity = "Common", Order = 54, Clip = "Emotes/Sit", StarterOwned = true },
	SpicyLifeDance = { Name = "Spicy Life Dance", Rarity = "Epic", Order = 55, Clip = "Emotes/Spicy Life Dance", Pack = "EmotePack3" },
	SupperMan = { Name = "Super Man", Rarity = "Uncommon", Order = 56, Clip = "Emotes/Supper Man" },
	TakeTheL = { Name = "Take the L", Rarity = "Common", Order = 57, Clip = "Emotes/Take the L", StarterOwned = true },
	TheHonoredOne = { Name = "The Honored One", Rarity = "Legendary", Order = 58, Clip = "Emotes/The Honored One", Pack = "EmotePack3" },
	TripOut = { Name = "Trip Out", Rarity = "Epic", Order = 59, Clip = "Emotes/Trip Out" },
	WATCHITMOVE = { Name = "Watch It Move", Rarity = "Rare", Order = 60, Clip = "Emotes/WATCH IT MOVE!!" },
	WOOFWOOFBARK = { Name = "Woof Woof", Rarity = "Common", Order = 61, Clip = "Emotes/WOOF WOOF BARK" },
	WallyWest = { Name = "Wally West", Rarity = "Uncommon", Order = 62, Clip = "Emotes/Wally West" },
	WallyWestRun = { Name = "Wally West Run", Rarity = "Common", Order = 63, Clip = "Emotes/Wally West Run" },
	WhatYouWant = { Name = "What you want", Rarity = "Epic", Order = 64, Clip = "Emotes/What you want" },
	Worm = { Name = "Worm", Rarity = "Common", Order = 65, Clip = "Emotes/Worm" },
	YourIdol = { Name = "Your Idol", Rarity = "Rare", Order = 66, Clip = "Emotes/Your Idol" },
	ZeroTwoDance = { Name = "Zero Two Dance", Rarity = "Epic", Order = 67, Clip = "Emotes/Zero Two Dance", Pack = "EmotePack2" },
} :: { [string]: EmoteSettings }

for _, emote in EmotesConfig.Emotes do
	emote.Icon = emote.Icon or "IconEmote"
end

-- Huecos totales de la rueda para quien tiene (o no) el pase.
function EmotesConfig.SlotsFor(hasPass: boolean): number
	return EmotesConfig.WheelSize * (if hasPass then EmotesConfig.WheelsWithPass else EmotesConfig.Wheels)
end

return EmotesConfig
