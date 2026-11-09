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
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

assert(RunService:IsServer(), "NoiseService solo funciona en el servidor")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local GameplayConfig = require(Shared:WaitForChild("Modules"):WaitForChild("GameplayConfig"))
local NoiseRemote = Shared:WaitForChild("Remotes"):WaitForChild("NoiseRemote") :: RemoteEvent

export type Options = {
	IncludeSource: boolean?,
}

local NoiseService = {}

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
end

return NoiseService
