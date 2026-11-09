--!strict
--[[
	CorrectionService
	Tipo: ModuleScript (servidor)
	Ruta: ServerScriptService > Server > Modules > CorrectionService

	Cancela lo que un jugador estaba haciendo cuando deja de cumplir lo que hacía falta
	para hacerlo (p. ej. estaba votando el mapa y se pone "Not playing": su voto se
	borra y se le cierra la votación).

	Operaciones con requisito:
	  local token = CorrectionService.Begin(player, "Nombre", requisito, alCancelar)
	      requisito(player) -> boolean   se vuelve a comprobar cada vez que cambia el
	                                     estado del jugador (Status, InMenu, Team), muere
	                                     o cambia el estado de la ronda
	      alCancelar(motivo)             se llama una sola vez si deja de cumplirse
	  CorrectionService.End(token)       la operación terminó bien
	El cliente recibe RoundRemote "Cancel" { Operation = "Nombre" } (CorrectionController).

	Reglas que ya trae:
	  · Votos del mapa (plataformas) y del modo: si el jugador se pone "Not playing",
	    vuelve al menú principal o entra en una partida, su voto se quita.
	  · Quien abandona la partida ("Back to lobby") no ve la cinemática ni la tabla de los
	    ganadores: CorrectionService.Exclude(player, "Cutscene") / IsExcluded.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

assert(RunService:IsServer(), "CorrectionService solo funciona en el servidor")

local RoundRemote = ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Remotes"):WaitForChild("RoundRemote") :: RemoteEvent

type Operation = {
	Player: Player,
	Name: string,
	Requirement: (player: Player) -> boolean,
	OnCancel: (reason: string) -> (),
}

local CorrectionService = {}

local operations: { [number]: Operation } = {}
local nextToken = 0
local exclusions: { [Player]: { [string]: boolean } } = {}
local rules: { (player: Player, reason: string) -> () } = {}
local started = false

local function cancel(token: number, reason: string)
	local operation = operations[token]
	if not operation then
		return
	end
	operations[token] = nil
	local ok, err = pcall(function()
		operation.OnCancel(reason)
	end)
	if not ok then
		warn(("[CorrectionService] Error al cancelar %s: %s"):format(operation.Name, tostring(err)))
	end
	if operation.Player.Parent == Players then
		RoundRemote:FireClient(operation.Player, "Cancel", { Operation = operation.Name, Reason = reason })
	end
end

-- Vuelve a comprobar todo lo de un jugador (o de todos)
local function recheck(target: Player?, reason: string)
	for token, operation in operations do
		if target == nil or operation.Player == target then
			local ok, valid = pcall(operation.Requirement, operation.Player)
			if not ok or not valid then
				cancel(token, reason)
			end
		end
	end
	for _, rule in rules do
		if target then
			pcall(rule, target, reason)
		else
			for _, player in Players:GetPlayers() do
				pcall(rule, player, reason)
			end
		end
	end
end

function CorrectionService.Begin(player: Player, name: string, requirement: (player: Player) -> boolean, onCancel: (reason: string) -> ()): number
	nextToken += 1
	operations[nextToken] = { Player = player, Name = name, Requirement = requirement, OnCancel = onCancel }
	return nextToken
end

function CorrectionService.End(token: number?)
	if token then
		operations[token] = nil
	end
end

-- Regla que se aplica a cada jugador cada vez que cambia su estado (rule(player, motivo))
function CorrectionService.AddRule(rule: (player: Player, reason: string) -> ())
	table.insert(rules, rule)
end

-- Excluye a un jugador de algo que iba a recibir (p. ej. la cinemática final)
function CorrectionService.Exclude(player: Player, what: string)
	local set = exclusions[player] or {}
	set[what] = true
	exclusions[player] = set
end

function CorrectionService.IsExcluded(player: Player, what: string): boolean
	local set = exclusions[player]
	return set ~= nil and set[what] == true
end

function CorrectionService.ClearExclusions(what: string?)
	for player, set in exclusions do
		if what then
			set[what] = nil
		else
			exclusions[player] = nil
		end
	end
end

local function watchPlayer(player: Player)
	for _, attribute in { "Status", "InMenu", "Team" } do
		player:GetAttributeChangedSignal(attribute):Connect(function()
			recheck(player, attribute)
		end)
	end
	local function onCharacter(character: Model)
		local humanoid = character:WaitForChild("Humanoid", 10)
		if humanoid and humanoid:IsA("Humanoid") then
			humanoid.Died:Connect(function()
				recheck(player, "Died")
			end)
		end
	end
	player.CharacterAdded:Connect(onCharacter)
	if player.Character then
		task.spawn(onCharacter, player.Character)
	end
end

-- dependencies: { VotationManager, ModeVoteService } (para quitar votos)
function CorrectionService.Start(dependencies: { [string]: any })
	if started then
		return
	end
	started = true
	local votation = dependencies.VotationManager
	local modeVote = dependencies.ModeVoteService
	-- Solo votan quienes juegan: si dejas de jugar, tu voto se quita
	CorrectionService.AddRule(function(player: Player)
		local status = player:GetAttribute("Status")
		local leftVote = status == "noplay" or player:GetAttribute("InMenu") == true or status == "game"
		if not leftVote then
			return
		end
		local removed = false
		if votation and votation.ClearVote then
			removed = votation.ClearVote(player) or removed
		end
		if modeVote and modeVote.ClearVote then
			removed = modeVote.ClearVote(player) or removed
		end
		if removed or status == "noplay" then
			RoundRemote:FireClient(player, "Cancel", { Operation = "Vote", Reason = "NotPlaying" })
		end
	end)
	workspace:GetAttributeChangedSignal("RoundStatus"):Connect(function()
		recheck(nil, "RoundStatus")
	end)
	Players.PlayerAdded:Connect(watchPlayer)
	for _, player in Players:GetPlayers() do
		watchPlayer(player)
	end
	Players.PlayerRemoving:Connect(function(player)
		exclusions[player] = nil
		for token, operation in operations do
			if operation.Player == player then
				operations[token] = nil
			end
		end
	end)
end

return CorrectionService
