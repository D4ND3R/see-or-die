--[[
	AudioConfig
	Tipo: ModuleScript
	Ruta: ReplicatedStorage > Shared > Modules > AudioConfig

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
	UIHover = { Volume = 0.25, PitchVariation = 0.03 },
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

-- Mientras los 5 audios del pack no estén subidos (SoundLibrary.Files.<x>.Id vacío),
-- estas claves usan sonidos públicos para que el juego no quede mudo.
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
}

return AudioConfig
