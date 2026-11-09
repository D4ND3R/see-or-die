--!strict
--[[
	ModeVoteService
	Tipo: ModuleScript (servidor)
	Ruta: ServerScriptService > Server > Modules > ModeVoteService

	Votación del modo de juego en pantalla (ModeVoteGui). Salen ModesConfig.VoteOptions
	modos al azar entre los que admiten el número de jugadores. Cada jugador vota uno
	(puede cambiar el voto); el voto de un VIP vale doble. Empate o sin votos: al azar
	entre los más votados.

	RoundRemote:
	  servidor → clientes  ("ModeVote", { Options = { ids }, Votes = { [id] = n }, EndsAt })
	                       ("ModeVoteEnd", ganador)
	  cliente → servidor   ("Vote", modeId)
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SettingsFolder = game:GetService("ReplicatedStorage"):WaitForChild("Settings")

assert(RunService:IsServer(), "ModeVoteService solo funciona en el servidor")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local ModesConfig = require(SettingsFolder:WaitForChild("ModesConfig"))
local RoundRemote = Shared:WaitForChild("Remotes"):WaitForChild("RoundRemote") :: RemoteEvent

local ModeVoteService = {}

local options: { string } = {}
local playerVotes: { [Player]: string } = {}
local endsAt = 0
local active = false
local random = Random.new()
local started = false

local function weight(player: Player): number
	return if player:GetAttribute("VIP") == true then 2 else 1
end

local function tally(): { [string]: number }
	local votes: { [string]: number } = {}
	for _, id in options do
		votes[id] = 0
	end
	for player, id in playerVotes do
		if player.Parent == Players and votes[id] then
			votes[id] += weight(player)
		end
	end
	return votes
end

local function broadcast(target: Player?)
	if not active then
		return
	end
	local payload = { Options = options, Votes = tally(), EndsAt = endsAt }
	if target then
		RoundRemote:FireClient(target, "ModeVote", payload)
	else
		RoundRemote:FireAllClients("ModeVote", payload)
	end
end

-- Modos disponibles para playerCount jugadores (en Studio con un jugador: todos)
function ModeVoteService.Available(playerCount: number, allowAll: boolean): { string }
	local list: { string } = {}
	for id, info in ModesConfig.Modes do
		if allowAll or playerCount >= info.MinPlayers then
			table.insert(list, id)
		end
	end
	table.sort(list, function(a, b)
		return ModesConfig.Modes[a].Order < ModesConfig.Modes[b].Order
	end)
	return list
end

function ModeVoteService.Start(playerCount: number, duration: number, allowAll: boolean): { string }
	local available = ModeVoteService.Available(playerCount, allowAll)
	for index = #available, 2, -1 do
		local swap = random:NextInteger(1, index)
		available[index], available[swap] = available[swap], available[index]
	end
	options = {}
	for index = 1, math.min(ModesConfig.VoteOptions, #available) do
		table.insert(options, available[index])
	end
	table.clear(playerVotes)
	endsAt = workspace:GetServerTimeNow() + duration
	active = true
	broadcast(nil)
	return options
end

function ModeVoteService.Stop(): string?
	if not active then
		return nil
	end
	active = false
	local votes = tally()
	local best = -1
	local winners: { string } = {}
	for _, id in options do
		if votes[id] > best then
			best = votes[id]
			winners = { id }
		elseif votes[id] == best then
			table.insert(winners, id)
		end
	end
	local winner = if #winners > 0 then winners[random:NextInteger(1, #winners)] else nil
	RoundRemote:FireAllClients("ModeVoteEnd", winner)
	return winner
end

-- Quita el voto de un jugador (CorrectionService: dejó de jugar). true si tenía uno.
function ModeVoteService.ClearVote(player: Player): boolean
	if not playerVotes[player] then
		return false
	end
	playerVotes[player] = nil
	broadcast(nil)
	return true
end

function ModeVoteService.IsActive(): boolean
	return active
end

function ModeVoteService.Init()
	if started then
		return
	end
	started = true
	RoundRemote.OnServerEvent:Connect(function(player: Player, action: unknown, modeId: unknown)
		if action == "Vote" then
			if not active or type(modeId) ~= "string" or not table.find(options, modeId) then
				return
			end
			if player:GetAttribute("Status") == "noplay" then
				return
			end
			playerVotes[player] = modeId
			broadcast(nil)
		elseif action == "RequestVote" then
			broadcast(player)
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		if playerVotes[player] then
			playerVotes[player] = nil
			broadcast(nil)
		end
	end)
end

return ModeVoteService
