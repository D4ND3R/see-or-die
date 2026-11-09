--!strict

local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")

local PlayerManager = require(
	game:GetService("ServerScriptService").Server.Modules.PlayerManager
)

local MapChoose = Workspace:WaitForChild("MapChoose")

local ModelA = MapChoose:WaitForChild("A")
local ModelB = MapChoose:WaitForChild("B")
local ModelC = MapChoose:WaitForChild("C")

local VotePartA = ModelA:WaitForChild("Vote") :: BasePart
local VotePartB = ModelB:WaitForChild("Vote") :: BasePart
local VotePartC = ModelC:WaitForChild("Vote") :: BasePart

local MapNameA = ModelA:WaitForChild("MapName")
	:WaitForChild("SurfaceGui")
	:WaitForChild("TextLabel") :: TextLabel

local MapNameB = ModelB:WaitForChild("MapName")
	:WaitForChild("SurfaceGui")
	:WaitForChild("TextLabel") :: TextLabel

local MapNameC = ModelC:WaitForChild("MapName")
	:WaitForChild("SurfaceGui")
	:WaitForChild("TextLabel") :: TextLabel

export type MapInstance = {
	name: string,
	model: Model,
}

export type MapList = {
	A: MapInstance,
	B: MapInstance,
	C: MapInstance,
}

export type Vote = "A" | "B" | "C"

export type PlayerVote = {
	Player: Player,
	vote: Vote,
}

local VOTE_KEYS: { Vote } = { "A", "B", "C" }
local Maps: { [Vote]: MapInstance } = {}
local Votes: { [Vote]: number } = { A = 0, B = 0, C = 0 }
local PlayerVotes: { [Player]: Vote } = {}
-- Peso del voto de cada jugador: el de un VIP vale doble (atributo "VIP", DataService)
local PlayerWeights: { [Player]: number } = {}
local Connections: { RBXScriptConnection } = {}

local active = false
local votation = {}

local function disconnectConnections()
	for _, connection in Connections do
		connection:Disconnect()
	end

	table.clear(Connections)
end

local function render()
	if Maps.A then
		MapNameA.Text = Maps.A.name .. " Votes: " .. Votes.A
	end

	if Maps.B then
		MapNameB.Text = Maps.B.name .. " Votes: " .. Votes.B
	end

	if Maps.C then
		MapNameC.Text = Maps.C.name .. " Votes: " .. Votes.C
	end
end

local function makePlayerVote(playerVote: PlayerVote)
	if not active then
		return
	end

	local player = playerVote.Player
	local newVote = playerVote.vote

	if not player:IsDescendantOf(Players) then
		return
	end

	if PlayerManager:GetStatus(player) == "noplay" or player:GetAttribute("InMenu") == true or player:GetAttribute("InTutorial") == true then
		return
	end

	local previousVote = PlayerVotes[player]

	-- Tocar varias veces el mismo bloque no suma votos extra.
	if previousVote == newVote then
		return
	end

	if previousVote then
		Votes[previousVote] -= PlayerWeights[player] or 1
	end

	local weight = if player:GetAttribute("VIP") == true then 2 else 1
	PlayerVotes[player] = newVote
	PlayerWeights[player] = weight
	Votes[newVote] += weight
	render()
end

local function onTouch(part: BasePart, vote: Vote)
	local character = part:FindFirstAncestorWhichIsA("Model")
	if not character then
		return
	end

	local player = Players:GetPlayerFromCharacter(character)
	if not player then
		return
	end

	makePlayerVote({
		Player = player,
		vote = vote,
	})
end

function votation.Start(list: MapList)
	active = false
	disconnectConnections()

	table.clear(Maps)
	table.clear(PlayerVotes)
	table.clear(PlayerWeights)

	Maps.A = list.A
	Maps.B = list.B
	Maps.C = list.C

	Votes.A = 0
	Votes.B = 0
	Votes.C = 0

	active = true

	table.insert(Connections, VotePartA.Touched:Connect(function(part)
		onTouch(part, "A")
	end))

	table.insert(Connections, VotePartB.Touched:Connect(function(part)
		onTouch(part, "B")
	end))

	table.insert(Connections, VotePartC.Touched:Connect(function(part)
		onTouch(part, "C")
	end))

	table.insert(Connections, Players.PlayerRemoving:Connect(function(player)
		local previousVote = PlayerVotes[player]
		if previousVote then
			Votes[previousVote] -= PlayerWeights[player] or 1
			PlayerVotes[player] = nil
			PlayerWeights[player] = nil
			render()
		end
	end))

	render()
end

-- Quita el voto de un jugador (CorrectionService: dejó de jugar). true si tenía uno.
function votation.ClearVote(player: Player): boolean
	local previousVote = PlayerVotes[player]
	if not previousVote then
		return false
	end
	Votes[previousVote] -= PlayerWeights[player] or 1
	PlayerVotes[player] = nil
	PlayerWeights[player] = nil
	render()
	return true
end

function votation.Stop()
	active = false
	disconnectConnections()
end

function votation.GetVotes(): { [Vote]: number }
	return table.clone(Votes)
end

function votation.GetWinner(): MapInstance?
	local highestVotes = math.max(Votes.A, Votes.B, Votes.C)
	if highestVotes == 0 then
		return nil
	end

	local winners: { MapInstance } = {}
	for _, vote in VOTE_KEYS do
		if Votes[vote] == highestVotes then
			table.insert(winners, Maps[vote])
		end
	end

	if #winners == 0 then
		return nil
	end

	return winners[Random.new():NextInteger(1, #winners)]
end

return votation
