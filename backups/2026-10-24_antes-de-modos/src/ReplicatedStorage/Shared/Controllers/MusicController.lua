--!strict
--[[
	MusicController
	Tipo: ModuleScript (solo cliente)
	Ruta: ReplicatedStorage > Shared > Controllers > MusicController

	Banda sonora y ambiente. Elige la lista de AudioConfig.Music.Playlists según la
	situación del jugador y pasa de una canción a otra con un fundido cruzado:

	  Lobby     · en el lobby, sin jugar o esperando
	  Survivor  · en partida como superviviente (también como espectador)
	  Blind     · en partida como ciego
	  Final     · últimos AudioConfig.Music.FinalSeconds de la ronda

	Cada canción suena entera y luego pasa a otra de la misma lista. El ambiente (lobby o
	mapa) es un bucle aparte en el grupo Ambience.

	  MusicController.Start()            empieza a seguir la situación (una sola vez)
	  MusicController.SetEnabled(bool)   botón de música (silencia el grupo Music)
	  MusicController.GetCurrentTitle()  título de la canción que suena
]]

local Players = game:GetService("Players")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Modules = Shared:WaitForChild("Modules")
local SoundLibrary = require(Modules:WaitForChild("SoundLibrary"))
local AudioConfig = require(Modules:WaitForChild("AudioConfig"))
local SfxController = require(script.Parent:WaitForChild("SfxController"))

type Deck = {
	Sound: Sound,
	Tween: Tween?,
}

local MusicController = {}

local player = Players.LocalPlayer
local settings = AudioConfig.Music
local random = Random.new()

local started = false
local context: string? = nil
local currentTrack: string? = nil
local trackStarted = 0
local trackLength = 0
local lastTrackByContext: { [string]: string } = {}
local decks: { Deck } = {}
local activeDeck = 1
local ambienceSound: Sound? = nil
local ambienceKey: string? = nil
local nextCheck = 0

local function newDeck(name: string, group: string): Deck
	local sound = Instance.new("Sound")
	sound.Name = name
	sound.Volume = 0
	sound.Looped = true
	sound.PlaybackRegionsEnabled = true
	sound.SoundGroup = SfxController.GetGroup(group)
	sound.Parent = SoundService
	return { Sound = sound, Tween = nil }
end

local function fade(deck: Deck, volume: number, duration: number, stopAfter: boolean)
	if deck.Tween then
		deck.Tween:Cancel()
	end
	local tween = TweenService:Create(deck.Sound, TweenInfo.new(duration, Enum.EasingStyle.Sine), { Volume = volume })
	deck.Tween = tween
	tween.Completed:Connect(function(state)
		if state == Enum.PlaybackState.Completed and stopAfter then
			deck.Sound:Stop()
		end
	end)
	tween:Play()
end

local function pickTrack(name: string): string?
	local list = (settings.Playlists :: any)[name] :: { string }?
	if not list or #list == 0 then
		return nil
	end
	local available: { string } = {}
	for _, key in list do
		local entry = SoundLibrary.Music[key]
		local file = entry and SoundLibrary.Files[entry.File]
		if file and file.Id ~= "" then
			table.insert(available, key)
		end
	end
	if #available == 0 then
		return nil
	end
	if #available > 1 then
		local last = lastTrackByContext[name]
		local index = table.find(available, last :: string)
		if index then
			table.remove(available, index)
		end
	end
	return available[random:NextInteger(1, #available)]
end

local function playTrack(key: string?)
	local fadeTime = settings.CrossfadeTime
	local previous = decks[activeDeck]
	if previous.Sound.IsPlaying then
		fade(previous, 0, fadeTime, true)
	end
	currentTrack = key
	if not key then
		return
	end
	local entry = SoundLibrary.Music[key]
	local file = SoundLibrary.Files[entry.File]
	activeDeck = activeDeck % 2 + 1
	local deck = decks[activeDeck]
	local region = NumberRange.new(entry.Start, entry.Start + entry.Length)
	deck.Sound:Stop()
	deck.Sound.SoundId = file.Id
	deck.Sound.PlaybackRegion = region
	deck.Sound.LoopRegion = region
	deck.Sound.TimePosition = entry.Start
	deck.Sound.Volume = 0
	deck.Sound:Play()
	fade(deck, settings.Volume, fadeTime, false)
	trackStarted = os.clock()
	trackLength = entry.Length
	if context then
		lastTrackByContext[context] = key
	end
end

local function playAmbience(key: string?)
	if key == ambienceKey then
		return
	end
	ambienceKey = key
	local fadeTime = AudioConfig.Ambience.FadeTime
	local old = ambienceSound
	if old then
		ambienceSound = nil
		local tween = TweenService:Create(old, TweenInfo.new(fadeTime), { Volume = 0 })
		tween.Completed:Connect(function()
			old:Destroy()
		end)
		tween:Play()
	end
	local ambience = key and (AudioConfig.Ambience :: any)[key]
	if not ambience then
		return
	end
	local sound = SfxController.Play(ambience.Sound, { Group = "Ambience", Looped = true, Volume = 0 })
	if sound then
		sound.Volume = 0
		TweenService:Create(sound, TweenInfo.new(fadeTime), { Volume = ambience.Volume }):Play()
		ambienceSound = sound
	end
end

local function computeContext(): string
	local status = player:GetAttribute("Status")
	if status == "game" or status == "spectator" then
		local roundTime = workspace:GetAttribute("RoundTime")
		if workspace:GetAttribute("RoundStatus") == "ingame" and type(roundTime) == "number" and roundTime > 0 and roundTime <= settings.FinalSeconds then
			return "Final"
		end
		if status == "game" and player:GetAttribute("Role") == "blind" then
			return "Blind"
		end
		return "Survivor"
	end
	return "Lobby"
end

local function update()
	local now = os.clock()
	if now < nextCheck then
		return
	end
	nextCheck = now + 0.5
	local newContext = computeContext()
	playAmbience(if newContext == "Lobby" then "Lobby" else "Round")
	if newContext ~= context then
		context = newContext
		playTrack(pickTrack(newContext))
		return
	end
	-- Fin de la canción: siguiente de la misma lista (o reintento si aún no había audio)
	if not currentTrack then
		local key = pickTrack(newContext)
		if key then
			playTrack(key)
		end
	elseif now - trackStarted >= trackLength - settings.CrossfadeTime then
		playTrack(pickTrack(newContext) or currentTrack)
	end
end

function MusicController.Start()
	if started then
		return
	end
	started = true
	decks = { newDeck("MusicA", "Music"), newDeck("MusicB", "Music") }
	RunService.Heartbeat:Connect(update)
end

function MusicController.SetEnabled(enabled: boolean)
	SfxController.SetGroupEnabled("Music", enabled)
end

function MusicController.GetCurrentTitle(): string?
	local entry = currentTrack and SoundLibrary.Music[currentTrack]
	return if entry then entry.Title else nil
end

return MusicController
