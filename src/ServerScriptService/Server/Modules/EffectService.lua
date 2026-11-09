--!strict
--[[
	EffectService
	Tipo: ModuleScript (servidor)
	Ruta: ServerScriptService > Server > Modules > EffectService

	Pide a los clientes que reproduzcan un efecto de EffectsConfig (VFX + sonido) en una
	posición o sobre una parte (EffectRemote → EffectsClient). except: jugador que ya lo
	reprodujo en local (p. ej. quien activó la habilidad).
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SettingsFolder = game:GetService("ReplicatedStorage"):WaitForChild("Settings")

assert(RunService:IsServer(), "EffectService solo funciona en el servidor")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local EffectsConfig = require(SettingsFolder:WaitForChild("EffectsConfig"))
local EffectRemote = Shared:WaitForChild("Remotes"):WaitForChild("EffectRemote") :: RemoteEvent

local EffectService = {}

function EffectService.Play(name: string, target: Vector3 | BasePart, except: Player?)
	if not (EffectsConfig :: any)[name] then
		warn(("[EffectService] Efecto desconocido: %s"):format(name))
		return
	end
	if not except then
		EffectRemote:FireAllClients(name, target)
		return
	end
	for _, player in Players:GetPlayers() do
		if player ~= except then
			EffectRemote:FireClient(player, name, target)
		end
	end
end

return EffectService
