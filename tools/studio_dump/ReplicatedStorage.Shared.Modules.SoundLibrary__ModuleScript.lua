--!strict
--[[
	SoundLibrary
	Tipo: ModuleScript
	Ruta: ReplicatedStorage > Shared > Modules > SoundLibrary

	Dónde está cada sonido. Todo el audio va en 5 archivos (Files); cada efecto o
	canción es un trozo de uno de ellos y se reproduce con Sound.PlaybackRegion.
	Volúmenes, listas de reproducción y grupos están en AudioConfig.

	Files.<x>.Id vacío = ese archivo aún no está subido (no suena, sin errores).
	Para rellenarlo: assets/audio-ids.json y volver a generar.

	GENERADO por tools/assets/generate_modules.py: no lo edites a mano.
]]

local SoundLibrary = {}

SoundLibrary.Files = {
	Sfx = {
		Id = "",
		Upload = "ECHO_SFX.wav",
		Length = 58.559,
	},
	Music = {
		Id = "",
		Upload = "ECHO_Musica.mp3",
		Length = 344.87,
	},
	Stage1 = {
		Id = "",
		Upload = "ECHO_Stage1.ogg",
		Length = 41.14,
	},
	Stage2 = {
		Id = "",
		Upload = "ECHO_Stage2.ogg",
		Length = 56.1,
	},
	BossFight = {
		Id = "",
		Upload = "ECHO_BossFight.ogg",
		Length = 71.72,
	},
}

SoundLibrary.Sfx = {
	Whistle = {
		File = "Sfx",
		Start = 0.35,
		Length = 0.75,
	},
	WhistleWarning = {
		File = "Sfx",
		Start = 1.45,
		Length = 0.8,
	},
	Decoy = {
		File = "Sfx",
		Start = 2.5999,
		Length = 0.65,
	},
	Dash = {
		File = "Sfx",
		Start = 3.5999,
		Length = 0.43,
	},
	Leap = {
		File = "Sfx",
		Start = 4.3799,
		Length = 0.8,
	},
	Adrenaline = {
		File = "Sfx",
		Start = 5.5299,
		Length = 0.65,
	},
	StealthOn = {
		File = "Sfx",
		Start = 6.5298,
		Length = 0.9,
	},
	StealthOff = {
		File = "Sfx",
		Start = 7.7798,
		Length = 0.85,
	},
	ShieldOn = {
		File = "Sfx",
		Start = 8.9798,
		Length = 0.8,
	},
	ShieldBreak = {
		File = "Sfx",
		Start = 10.1298,
		Length = 0.9,
	},
	Echo = {
		File = "Sfx",
		Start = 11.3798,
		Length = 1.15,
	},
	Reveal = {
		File = "Sfx",
		Start = 12.8797,
		Length = 1.7,
	},
	Lunge = {
		File = "Sfx",
		Start = 14.9297,
		Length = 1.4,
	},
	BlindVision = {
		File = "Sfx",
		Start = 16.6797,
		Length = 1.5,
	},
	SwordSwing1 = {
		File = "Sfx",
		Start = 18.5297,
		Length = 0.29,
	},
	SwordSwing2 = {
		File = "Sfx",
		Start = 19.1696,
		Length = 0.37,
	},
	SwordHit = {
		File = "Sfx",
		Start = 19.8896,
		Length = 0.48,
	},
	StaffSwing = {
		File = "Sfx",
		Start = 20.7196,
		Length = 0.32,
	},
	StaffHit = {
		File = "Sfx",
		Start = 21.3896,
		Length = 0.58,
	},
	FootstepStone1 = {
		File = "Sfx",
		Start = 22.3195,
		Length = 0.18,
	},
	FootstepStone2 = {
		File = "Sfx",
		Start = 22.8495,
		Length = 0.2,
	},
	FootstepGrass = {
		File = "Sfx",
		Start = 23.3995,
		Length = 0.25,
	},
	FootstepWood = {
		File = "Sfx",
		Start = 23.9995,
		Length = 0.24,
	},
	Jump = {
		File = "Sfx",
		Start = 24.5895,
		Length = 0.37,
	},
	LandSoft = {
		File = "Sfx",
		Start = 25.3094,
		Length = 0.25,
	},
	LandHard = {
		File = "Sfx",
		Start = 25.9094,
		Length = 0.5,
	},
	Elimination = {
		File = "Sfx",
		Start = 26.7594,
		Length = 0.95,
	},
	SpawnArrival = {
		File = "Sfx",
		Start = 28.0594,
		Length = 1.2,
	},
	RoundStart = {
		File = "Sfx",
		Start = 29.6093,
		Length = 1.1,
	},
	RoundEnd = {
		File = "Sfx",
		Start = 31.0593,
		Length = 1.2,
	},
	CountdownBeep = {
		File = "Sfx",
		Start = 32.6093,
		Length = 0.2,
	},
	Victory = {
		File = "Sfx",
		Start = 33.1593,
		Length = 1.6,
	},
	Defeat = {
		File = "Sfx",
		Start = 35.1093,
		Length = 1.3,
	},
	MapVote = {
		File = "Sfx",
		Start = 36.7592,
		Length = 0.22,
	},
	UIHover = {
		File = "Sfx",
		Start = 37.3292,
		Length = 0.09,
	},
	UIPress = {
		File = "Sfx",
		Start = 37.7692,
		Length = 0.13,
	},
	UIPanelOpen = {
		File = "Sfx",
		Start = 38.2492,
		Length = 0.35,
	},
	UIPanelClose = {
		File = "Sfx",
		Start = 38.9491,
		Length = 0.3,
	},
	UITab = {
		File = "Sfx",
		Start = 39.5991,
		Length = 0.15,
	},
	UIEquip = {
		File = "Sfx",
		Start = 40.0991,
		Length = 0.8,
	},
	UIDenied = {
		File = "Sfx",
		Start = 41.2491,
		Length = 0.44,
	},
	UIReady = {
		File = "Sfx",
		Start = 42.039,
		Length = 0.85,
	},
	UICountdown = {
		File = "Sfx",
		Start = 43.239,
		Length = 0.17,
	},
	UIRound = {
		File = "Sfx",
		Start = 43.759,
		Length = 0.6,
	},
	UIHealth = {
		File = "Sfx",
		Start = 44.709,
		Length = 0.8,
	},
	LobbyAmbience = {
		File = "Sfx",
		Start = 45.859,
		Length = 6.0,
		Looped = true,
	},
	MapAmbience = {
		File = "Sfx",
		Start = 52.2089,
		Length = 6.0,
		Looped = true,
	},
}

SoundLibrary.Music = {
	WhistlewoodPlaza = {
		File = "Music",
		Start = 1.0,
		Length = 73.8461,
		Title = "Whistlewood Plaza",
	},
	PickAPlayground = {
		File = "Music",
		Start = 75.8461,
		Length = 48.8136,
		Title = "Pick a Playground",
	},
	HideAndGiggle = {
		File = "Music",
		Start = 125.6597,
		Length = 58.1818,
		Title = "Hide & Giggle",
	},
	FootstepsInTheFog = {
		File = "Music",
		Start = 184.8415,
		Length = 51.4286,
		Title = "Footsteps in the Fog",
	},
	EyesWideOpen = {
		File = "Music",
		Start = 237.2701,
		Length = 48.0,
		Title = "Eyes Wide Open",
	},
	OneMoreRound = {
		File = "Music",
		Start = 286.2701,
		Length = 57.6,
		Title = "One More Round",
	},
	Stage1 = {
		File = "Stage1",
		Start = 0,
		Length = 41.14,
		Title = "Stage 1 (Juhani Junkala, CC0)",
	},
	Stage2 = {
		File = "Stage2",
		Start = 0,
		Length = 56.1,
		Title = "Stage 2 (Juhani Junkala, CC0)",
	},
	BossFight = {
		File = "BossFight",
		Start = 0,
		Length = 71.72,
		Title = "Boss Fight (Juhani Junkala, CC0)",
	},
}

return SoundLibrary
