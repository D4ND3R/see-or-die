--!strict
--[[
	CorrectionController
	Tipo: ModuleScript (solo cliente)
	Ruta: ReplicatedStorage > Shared > Controllers > CorrectionController

	La otra mitad de CorrectionService: si dejas de cumplir lo que hacía falta para algo
	que tienes abierto o en marcha, se cancela (se cierra la votación al ponerte
	"Not playing", se corta un emote al quedarte congelado, etc.).

	  local stop = CorrectionController.Guard("Nombre", requisito, alCancelar)
	      requisito() -> boolean  se comprueba al cambiar tu Status/InMenu/Team, el estado
	                              de la ronda, al morir y cada medio segundo
	      alCancelar(motivo)      se llama una vez si deja de cumplirse
	      stop()                  quita la vigilancia (la operación terminó bien)
	  CorrectionController.OnCancel("Nombre", función)   cuando el servidor cancela una
	                              operación suya (RoundRemote "Cancel")
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local RoundRemote = ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Remotes"):WaitForChild("RoundRemote") :: RemoteEvent

type Guard = {
	Name: string,
	Requirement: () -> boolean,
	OnCancel: (reason: string) -> (),
}

local CorrectionController = {}

local player = Players.LocalPlayer
local guards: { [number]: Guard } = {}
local listeners: { [string]: { (payload: any) -> () } } = {}
local nextId = 0

local function check(reason: string)
	for id, guard in guards do
		local ok, valid = pcall(guard.Requirement)
		if not ok or not valid then
			guards[id] = nil
			task.spawn(guard.OnCancel, reason)
		end
	end
end

function CorrectionController.Guard(name: string, requirement: () -> boolean, onCancel: (reason: string) -> ()): () -> ()
	nextId += 1
	local id = nextId
	guards[id] = { Name = name, Requirement = requirement, OnCancel = onCancel }
	return function()
		guards[id] = nil
	end
end

function CorrectionController.OnCancel(name: string, callback: (payload: any) -> ())
	local list = listeners[name] or {}
	listeners[name] = list
	table.insert(list, callback)
end

for _, attribute in { "Status", "InMenu", "Team" } do
	player:GetAttributeChangedSignal(attribute):Connect(function()
		check(attribute)
	end)
end
workspace:GetAttributeChangedSignal("RoundStatus"):Connect(function()
	check("RoundStatus")
end)
local function onCharacter(character: Model)
	local humanoid = character:WaitForChild("Humanoid", 10)
	if humanoid and humanoid:IsA("Humanoid") then
		humanoid.Died:Connect(function()
			check("Died")
		end)
	end
	for _, attribute in { "Frozen", "StunnedUntil", "MovementLocked" } do
		character:GetAttributeChangedSignal(attribute):Connect(function()
			check(attribute)
		end)
	end
end
player.CharacterAdded:Connect(onCharacter)
if player.Character then
	task.spawn(onCharacter, player.Character)
end

local elapsed = 0
RunService.Heartbeat:Connect(function(dt)
	elapsed += dt
	if elapsed >= 0.5 and next(guards) ~= nil then
		elapsed = 0
		check("Tick")
	end
end)

RoundRemote.OnClientEvent:Connect(function(kind: string, payload: any)
	if kind ~= "Cancel" or type(payload) ~= "table" or type(payload.Operation) ~= "string" then
		return
	end
	local list = listeners[payload.Operation]
	if list then
		for _, callback in list do
			task.spawn(callback, payload)
		end
	end
end)

return CorrectionController
