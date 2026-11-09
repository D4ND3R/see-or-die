--[[
	AudioConfig
	Tipo: ModuleScript
	Ruta: ReplicatedStorage > Settings > AudioConfig

	Ajustes de audio que se editan a mano (dónde está cada sonido lo dice SoundLibrary,
	que se genera). Lo usan MusicController y SfxController.

	SoundGroups: están en SoundService (Music, Ambience, SFX, UI) y se pueden ajustar en
	Studio. Los botones de música/sonido del menú los silencian por jugador.
]]

local AudioConfig = {}

AudioConfig.Groups = {
	Music = "Music",
	Ambience = "Ambience",
	Sfx = "SFX",
	Ui = "UI",
}

--------------------------------------------------------------------------------
-- Música
--------------------------------------------------------------------------------
AudioConfig.Music = {
	CrossfadeTime = 2.5,
	Volume = 0.5,
	FinalSeconds = 30, -- últimos segundos de la ronda: lista "Final"
	-- Contexto -> canciones (claves de SoundLibrary.Music). Se reproducen en orden aleatorio
	-- sin repetir la anterior; cada canción suena entera y pasa a la siguiente.
	Playlists = {
		Lobby = { "WhistlewoodPlaza", "PickAPlayground", "OneMoreRound", "Stage1" },
		Survivor = { "HideAndGiggle", "FootstepsInTheFog", "Stage2" },
		Blind = { "EyesWideOpen", "FootstepsInTheFog" },
		Final = { "BossFight" },
	},
	-- Mientras no estén subidas tus canciones (SoundLibrary.Files.Music/Stage1/... con Id
	-- vacío) suena esta música con licencia de la biblioteca de Roblox (DistroKid y APM,
	-- se puede usar en cualquier experiencia). Length en segundos.
	FallbackPlaylists = {
		Lobby = {
			{ Id = "rbxassetid://115608706300201", Title = "Playful Cartoon Theme Six", Length = 134.6 },
			{ Id = "rbxassetid://118658670882688", Title = "Playful Cartoon Theme Four", Length = 109.9 },
			{ Id = "rbxassetid://130307421986536", Title = "Funny Sneaky Playful Kids", Length = 137.2 },
		},
		Survivor = {
			{ Id = "rbxassetid://1837467266", Title = "Sneaky Ghost", Length = 87.7 },
			{ Id = "rbxassetid://131411533631277", Title = "Sneaky Mischief", Length = 114.9 },
			{ Id = "rbxassetid://124070251933909", Title = "Sneaky Little Mouse", Length = 147.9 },
		},
		Blind = {
			{ Id = "rbxassetid://138001651207846", Title = "Dark Ambient Suspense", Length = 223.4 },
			{ Id = "rbxassetid://1837467266", Title = "Sneaky Ghost", Length = 87.7 },
		},
		Final = {
			{ Id = "rbxassetid://132347366936691", Title = "Boss Fight!", Length = 173.9 },
			{ Id = "rbxassetid://139997523791273", Title = "Boss Battle Burnout", Length = 171.8 },
		},
	},
	-- Fanfarria de la cinemática de victoria (corta, no en bucle)
	VictorySting = { Id = "rbxassetid://1836473422", Length = 10 },
}

AudioConfig.Ambience = {
	Lobby = { Sound = "LobbyAmbience", Volume = 0.25 },
	Round = { Sound = "MapAmbience", Volume = 0.3 },
	FadeTime = 2,
}

--------------------------------------------------------------------------------
-- Efectos: volumen y variación de tono por clave de SoundLibrary.Sfx
--------------------------------------------------------------------------------
AudioConfig.DefaultSfx = { Volume = 0.7, PitchVariation = 0.04, RollOffMin = 8, RollOffMax = 90 }

AudioConfig.Sfx = {
	Whistle = { Volume = 1, RollOffMin = 12, RollOffMax = 160, PitchVariation = 0.06 },
	WhistleWarning = { Volume = 0.6, PitchVariation = 0 },
	Decoy = { Volume = 1, RollOffMin = 12, RollOffMax = 160 },
	Dash = { Volume = 0.8 },
	Leap = { Volume = 0.8 },
	Echo = { Volume = 0.9, RollOffMin = 15, RollOffMax = 140, PitchVariation = 0 },
	Reveal = { Volume = 0.9, RollOffMin = 15, RollOffMax = 160, PitchVariation = 0 },
	Lunge = { Volume = 1, RollOffMax = 120 },
	BlindVision = { Volume = 0.6, PitchVariation = 0 },
	FootstepStone1 = { Volume = 0.35, RollOffMin = 4, RollOffMax = 45, PitchVariation = 0.08 },
	FootstepStone2 = { Volume = 0.35, RollOffMin = 4, RollOffMax = 45, PitchVariation = 0.08 },
	FootstepGrass = { Volume = 0.35, RollOffMin = 4, RollOffMax = 45, PitchVariation = 0.08 },
	FootstepWood = { Volume = 0.35, RollOffMin = 4, RollOffMax = 45, PitchVariation = 0.08 },
	Jump = { Volume = 0.35 },
	LandSoft = { Volume = 0.35 },
	LandHard = { Volume = 0.55 },
	Victory = { Volume = 0.8, PitchVariation = 0 },
	Defeat = { Volume = 0.8, PitchVariation = 0 },
	RoundStart = { Volume = 0.7, PitchVariation = 0 },
	RoundEnd = { Volume = 0.7, PitchVariation = 0 },
	CountdownBeep = { Volume = 0.5, PitchVariation = 0 },
	UIHover = { Volume = 0.18, PitchVariation = 0.05 },
	TransitionIn = { Volume = 0.55, PitchVariation = 0 },
	TransitionOut = { Volume = 0.4, PitchVariation = 0 },
	Ragdoll = { Volume = 0.8, RollOffMin = 10, RollOffMax = 120 },
	HotbarEquip = { Volume = 0.5 },
	HotbarUnequip = { Volume = 0.35 },
	UIPress = { Volume = 0.5 },
	UIPanelOpen = { Volume = 0.5, PitchVariation = 0 },
	UIPanelClose = { Volume = 0.5, PitchVariation = 0 },
	UITab = { Volume = 0.45 },
	UIEquip = { Volume = 0.6, PitchVariation = 0 },
	UIDenied = { Volume = 0.5, PitchVariation = 0 },
	UIReady = { Volume = 0.4, PitchVariation = 0 },
	UICountdown = { Volume = 0.45, PitchVariation = 0 },
	UIRound = { Volume = 0.6, PitchVariation = 0 },
	UIHealth = { Volume = 0.5, PitchVariation = 0 },
	-- Nuevos (de momento con sonidos de respaldo, ver Fallbacks)
	CoinPickup = { Volume = 0.55, PitchVariation = 0.08 },
	Purchase = { Volume = 0.7, PitchVariation = 0 },
	SpinTick = { Volume = 0.35, PitchVariation = 0.05 },
	SpinReveal = { Volume = 0.8, PitchVariation = 0 },
	Explosion = { Volume = 1, RollOffMin = 15, RollOffMax = 220, PitchVariation = 0.08 },
	Shotgun = { Volume = 0.9, RollOffMin = 12, RollOffMax = 200 },
	RocketLaunch = { Volume = 0.9, RollOffMin = 12, RollOffMax = 160 },
	PunchSwing = { Volume = 0.5 },
	PunchHit = { Volume = 0.7 },
	HammerHit = { Volume = 0.9 },
	GunHit = { Volume = 0.6 },
	Grapple = { Volume = 0.8 },
	Blink = { Volume = 0.8 },
	Heal = { Volume = 0.6, PitchVariation = 0 },
	ParryReady = { Volume = 0.6 },
	ParrySuccess = { Volume = 1, RollOffMax = 120 },
	Stunned = { Volume = 0.7 },
	MinePlace = { Volume = 0.5 },
	MineBeep = { Volume = 0.35, RollOffMin = 4, RollOffMax = 30, PitchVariation = 0 },
	Scream = { Volume = 1, RollOffMin = 15, RollOffMax = 160 },
	Stomp = { Volume = 1, RollOffMax = 120 },
	SelfDestructCharge = { Volume = 0.9, RollOffMin = 15, RollOffMax = 200, PitchVariation = 0 },
	Terminator = { Volume = 0.9, RollOffMin = 30, RollOffMax = 400, PitchVariation = 0 },
	CrownSteal = { Volume = 0.9, RollOffMax = 300, PitchVariation = 0 },
	Infected = { Volume = 0.8 },
}

-- Superficie (Humanoid.FloorMaterial / material del suelo) -> pasos
AudioConfig.Footsteps = {
	Default = { "FootstepStone1", "FootstepStone2" },
	[Enum.Material.Grass] = { "FootstepGrass" },
	[Enum.Material.LeafyGrass] = { "FootstepGrass" },
	[Enum.Material.Ground] = { "FootstepGrass" },
	[Enum.Material.Mud] = { "FootstepGrass" },
	[Enum.Material.Sand] = { "FootstepGrass" },
	[Enum.Material.Snow] = { "FootstepGrass" },
	[Enum.Material.Wood] = { "FootstepWood" },
	[Enum.Material.WoodPlanks] = { "FootstepWood" },
}
AudioConfig.OwnFootstepVolume = 0.5 -- multiplicador para los pasos propios

-- Sonidos públicos para las claves que no tienen audio subido: los del pack mientras sus 5
-- audios no estén subidos (SoundLibrary.Files.<x>.Id vacío) y los nuevos que no venían
-- en los packs (siempre).
AudioConfig.Fallbacks = {
	Whistle = "rbxassetid://9120675895", -- "Whistle Calling 4" (ProSoundEffects)
	Decoy = "rbxassetid://9120675895",
	Dash = "rbxassetid://9120718689", -- "Whoosh Fast Swish By 2" (ProSoundEffects)
	Lunge = "rbxassetid://9120718689",
	SwordSwing1 = "rbxasset://sounds/swordslash.wav",
	SwordSwing2 = "rbxasset://sounds/swordslash.wav",
	SwordHit = "rbxasset://sounds/hit.wav",
	StaffSwing = "rbxassetid://9126283592", -- "Swish Staff" (ProSoundEffects)
	StaffHit = "rbxasset://sounds/hit.wav",
	-- Sonidos que no venían en los packs (PLACEHOLDER hasta que me pases los tuyos)
	CoinPickup = "rbxassetid://1169806635", -- "Coin Collect 2 - SFX" (Everyedit, uso libre)
	Purchase = "rbxassetid://1169806635",
	SpinTick = "rbxasset://sounds/clickfast.wav",
	SpinReveal = "rbxasset://sounds/victory.wav",
	Explosion = "rbxassetid://138533090376585", -- "Explosion Blast Impact Boom"
	Shotgun = "rbxassetid://132711300701696", -- "shotgun_shoot"
	RocketLaunch = "rbxasset://sounds/Launching rocket.wav",
	PunchSwing = "rbxasset://sounds/swordlunge.wav",
	PunchHit = "rbxasset://sounds/hit.wav",
	HammerHit = "rbxasset://sounds/collide.wav",
	GunHit = "rbxasset://sounds/hit.wav",
	Grapple = "rbxasset://sounds/swordlunge.wav",
	Blink = "rbxassetid://9120718689",
	Heal = "rbxasset://sounds/electronicpingshort.wav",
	ParryReady = "rbxasset://sounds/switch.wav",
	ParrySuccess = "rbxassetid://9119072660", -- "Shield Clang As Hit" (ProSoundEffects)
	Stunned = "rbxassetid://9125819216", -- "Robot Impact Metal Clangs" (ProSoundEffects)
	MinePlace = "rbxasset://sounds/snap.wav",
	MineBeep = "rbxasset://sounds/electronicpingshort.wav",
	Scream = "rbxasset://sounds/HalloweenGhost.wav",
	Stomp = "rbxasset://sounds/bass.wav",
	SelfDestructCharge = "rbxasset://sounds/electronicpingshort.wav",
	Terminator = "rbxasset://sounds/bass.wav",
	CrownSteal = "rbxasset://sounds/victory.wav",
	Infected = "rbxasset://sounds/HalloweenGhost.wav",
	-- Del pack, pero útiles aunque el pack no esté subido
	Elimination = "rbxasset://sounds/uuhhh.mp3",
	Victory = "rbxasset://sounds/victory.wav",
	-- Interfaz: cada botón suena al tocarlo (antes el foco y los paneles no tenían reserva
	-- y no sonaban mientras el pack no esté subido)
	UIPress = "rbxassetid://106984966606682", -- "Cartoon Pop" (DailySoundsFX, uso libre)
	UIHover = "rbxasset://sounds/clickfast.wav",
	UIPanelOpen = "rbxassetid://9120718689", -- "Whoosh Fast Swish By 2" (ProSoundEffects)
	UIPanelClose = "rbxassetid://9120718689",
	UITab = "rbxasset://sounds/clickfast.wav",
	UIEquip = "rbxasset://sounds/switch.wav",
	UIDenied = "rbxassetid://9125819216",
	UIReady = "rbxasset://sounds/electronicpingshort.wav",
	UICountdown = "rbxasset://sounds/clickfast.wav",
	UIRound = "rbxassetid://94978851787238", -- "Deep Impact Boom" (DailySoundsFX)
	UIHealth = "rbxassetid://80890994815283", -- "Warning Beeps" (DailySoundsFX)
	-- Transiciones (pantallas de carga entre partida, lobby y muerte)
	TransitionIn = "rbxassetid://9120718689",
	TransitionOut = "rbxassetid://9120718689",
	Ragdoll = "rbxasset://sounds/uuhhh.mp3",
	HotbarEquip = "rbxasset://sounds/switch.wav",
	HotbarUnequip = "rbxasset://sounds/clickfast.wav",
}

return AudioConfig
