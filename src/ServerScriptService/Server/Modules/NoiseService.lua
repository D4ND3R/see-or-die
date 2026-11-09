--!strict
--[[
	NoiseService
	Tipo: ModuleScript (servidor)
	Ruta: ServerScriptService > Server > Modules > NoiseService

	Emite un ruido a todos los clientes: cada uno lo reproduce en 3D, muestra el
	indicador de dirección y su efecto (NoiseClient). Los tipos válidos son las claves de
	GameplayConfig.Noises.

	Por defecto el cliente de quien hizo el ruido lo ignora porque ya lo oyó al instante.
	options.IncludeSource = true: también le llega (silbido obligatorio, que lo decide el
	servidor). source = nil: ruido sin autor visible (el señuelo): el ciego no ve a nadie.

	NoiseService.EmitTo(jugadores, tipo, posición, autor, extra): solo a esos jugadores.
	extra = { Range, Intensity (0-1), Reveal (s) } (las marcas del sound-o-meter).
	NoiseService.OnEmit(fn(tipo, autor)): avisa de cada ruido (NoiseMeterService).
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SettingsFolder = game:GetService("ReplicatedStorage"):WaitForChild("Settings")

assert(RunService:IsServer(), "NoiseService solo funciona en el servidor")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local GameplayConfig = require(SettingsFolder:WaitForChild("GameplayConfig"))
local NoiseRemote = Shared:WaitForChild("Remotes"):WaitForChild("NoiseRemote") :: RemoteEvent

export type Options = {
	IncludeSource: boolean?,
}

export type Extra = {
	Range: number?,
	Intensity: number?,
	Reveal: number?,
}

local NoiseService = {}

local listeners: { (string, Player?) -> () } = {}

function NoiseService.OnEmit(callback: (string, Player?) -> ())
	table.insert(listeners, callback)
end

local function notify(kind: string, source: Player?)
	for _, callback in listeners do
		task.spawn(callback, kind, source)
	end
end

function NoiseService.Emit(kind: string, position: Vector3, source: Player?, options: Options?)
	if not GameplayConfig.Noises[kind] then
		warn(("[NoiseService] Tipo de ruido desconocido: %s"):format(kind))
		return
	end
	local includeSource = options ~= nil and options.IncludeSource == true
	NoiseRemote:FireAllClients(
		kind,
		position,
		if source then source.UserId else 0,
		if source then source.Character else nil,
		includeSource
	)
	notify(kind, source)
end

function NoiseService.EmitTo(players: { Player }, kind: string, position: Vector3, source: Player?, extra: Extra?)
	if not GameplayConfig.Noises[kind] then
		warn(("[NoiseService] Tipo de ruido desconocido: %s"):format(kind))
		return
	end
	for _, target in players do
		NoiseRemote:FireClient(target, kind, position, if source then source.UserId else 0, if source then source.Character else nil, false, extra)
	end
end

return NoiseService
