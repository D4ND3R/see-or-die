--!strict
--[[
	SfxController
	Tipo: ModuleScript (solo cliente)
	Ruta: ReplicatedStorage > Shared > Controllers > SfxController

	Efectos de sonido del juego y de la interfaz.

	  SfxController.Play(name, options?)              sonido 2D (interfaz, avisos propios)
	  SfxController.PlayAt(name, target, options?)    sonido 3D en un Vector3 o una parte
	  SfxController.SetGroupEnabled(group, enabled)   silencia un SoundGroup
	  SfxController.SetGroupVolume(group, 0..1)       volumen del jugador (Ajustes) sobre el de Studio

	name es una clave de SoundLibrary.Sfx. Todos los efectos están en un único audio
	(ECHO_SFX) y cada uno se reproduce con PlaybackRegion. Si ese audio aún no está
	subido, se usan los sonidos públicos de AudioConfig.Fallbacks (o no suena nada).

	options: { Volume, Pitch, Group ("Sfx" | "Ui"), Looped, RollOffMax }
	Devuelve el Sound creado (se destruye solo salvo con Looped = true).
]]

local SoundService = game:GetService("SoundService")
local ContentProvider = game:GetService("ContentProvider")
local Debris = game:GetService("Debris")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SettingsFolder = game:GetService("ReplicatedStorage"):WaitForChild("Settings")

local Modules = ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Modules")
local SoundLibrary = require(Modules:WaitForChild("SoundLibrary"))
local AudioConfig = require(SettingsFolder:WaitForChild("AudioConfig"))

export type Options = {
	Volume: number?,
	Pitch: number?,
	Group: string?,
	Looped: boolean?,
	RollOffMax: number?,
}

type Source = {
	Id: string,
	Region: NumberRange?,
	Length: number,
}

local SfxController = {}

local random = Random.new()
local groupVolumes: { [string]: number } = {}
local warned: { [string]: boolean } = {}
local lastPlayed: { [string]: number } = {}

-- SoundGroup de SoundService (se crea si alguien lo borró en Studio).
function SfxController.GetGroup(key: string): SoundGroup
	local name = (AudioConfig.Groups :: any)[key] or key
	local existing = SoundService:FindFirstChild(name)
	if existing and existing:IsA("SoundGroup") then
		return existing
	end
	local group = Instance.new("SoundGroup")
	group.Name = name
	group.Volume = 0.5
	group.Parent = SoundService
	return group
end

-- Volumen que tiene el grupo en Studio (se recuerda la primera vez)
local function baseVolume(key: string, group: SoundGroup): number
	if groupVolumes[key] == nil then
		groupVolumes[key] = if group.Volume > 0 then group.Volume else 0.5
	end
	return groupVolumes[key]
end

-- Silencia o restaura un grupo conservando el volumen que tenga en Studio.
function SfxController.SetGroupEnabled(key: string, enabled: boolean)
	local group = SfxController.GetGroup(key)
	group.Volume = if enabled then baseVolume(key, group) else 0
end

-- Volumen elegido por el jugador (0 a 1) sobre el que tiene el grupo en Studio.
function SfxController.SetGroupVolume(key: string, fraction: number)
	local group = SfxController.GetGroup(key)
	group.Volume = baseVolume(key, group) * math.clamp(fraction, 0, 1)
end

local function resolve(name: string): Source?
	local entry = SoundLibrary.Sfx[name]
	if entry then
		local file = SoundLibrary.Files[entry.File]
		if file and file.Id ~= "" then
			return {
				Id = file.Id,
				Region = NumberRange.new(entry.Start, entry.Start + entry.Length),
				Length = entry.Length,
			}
		end
	end
	local fallback = AudioConfig.Fallbacks[name]
	if fallback then
		return { Id = fallback, Region = nil, Length = 3 }
	end
	if not entry and not warned[name] then
		warned[name] = true
		warn(("[SfxController] Sonido desconocido: %s"):format(name))
	end
	return nil
end

-- true si ese sonido suena de verdad (audio subido o sonido de reserva).
function SfxController.IsAvailable(name: string): boolean
	return resolve(name) ~= nil
end

local function createSound(name: string, options: Options?): (Sound?, number)
	local source = resolve(name)
	if not source then
		return nil, 0
	end
	local settings = (AudioConfig.Sfx :: any)[name] or {}
	local defaults = AudioConfig.DefaultSfx
	local opts: Options = options or {}
	local variation = settings.PitchVariation or defaults.PitchVariation
	local pitch = (opts.Pitch or 1) * (1 + random:NextNumber(-variation, variation))

	local sound = Instance.new("Sound")
	sound.Name = name
	sound.SoundId = source.Id
	sound.Volume = (settings.Volume or defaults.Volume) * (opts.Volume or 1)
	sound.PlaybackSpeed = pitch
	sound.RollOffMode = Enum.RollOffMode.InverseTapered
	sound.RollOffMinDistance = settings.RollOffMin or defaults.RollOffMin
	sound.RollOffMaxDistance = opts.RollOffMax or settings.RollOffMax or defaults.RollOffMax
	sound.SoundGroup = SfxController.GetGroup(opts.Group or "Sfx")
	if source.Region then
		sound.PlaybackRegionsEnabled = true
		sound.PlaybackRegion = source.Region
		if opts.Looped then
			sound.LoopRegion = source.Region
		end
	end
	sound.Looped = opts.Looped == true
	return sound, source.Length / math.max(pitch, 0.1)
end

-- Lo usa UiVfxController para que ningún botón quede mudo (si el script del botón ya
-- puso su propio sonido, no se añade otro)
function SfxController.LastPlayed(group: string): number
	return lastPlayed[group] or 0
end

function SfxController.Play(name: string, options: Options?): Sound?
	local sound, length = createSound(name, options)
	if not sound then
		return nil
	end
	lastPlayed[(options and options.Group) or "Sfx"] = os.clock()
	sound.Parent = SoundService
	sound:Play()
	if not sound.Looped then
		Debris:AddItem(sound, length + 1)
	end
	return sound
end

function SfxController.PlayAt(name: string, target: Vector3 | BasePart | Attachment, options: Options?): Sound?
	local sound, length = createSound(name, options)
	if not sound then
		return nil
	end
	local cleanup: Instance = sound
	if typeof(target) == "Vector3" then
		local attachment = Instance.new("Attachment")
		attachment.Name = "SfxSource"
		attachment.WorldPosition = target
		attachment.Parent = workspace.Terrain
		sound.Parent = attachment
		cleanup = attachment
	else
		sound.Parent = target
	end
	sound:Play()
	if not sound.Looped then
		Debris:AddItem(cleanup, length + 1)
	end
	return sound
end

-- Carga por adelantado el audio de efectos para que el primer sonido no llegue tarde.
task.spawn(function()
	local file = SoundLibrary.Files.Sfx
	if file and file.Id ~= "" then
		local preload = Instance.new("Sound")
		preload.SoundId = file.Id
		pcall(function()
			ContentProvider:PreloadAsync({ preload })
		end)
		preload:Destroy()
	end
end)

return SfxController
