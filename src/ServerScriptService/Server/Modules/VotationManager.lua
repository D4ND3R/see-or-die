--!strict

local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")
local TweenService = game:GetService("TweenService")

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

-- Cartel de cada stand (MapName > SurfaceGui, lo monta tools/ui/build_vote_stands.luau):
--   Card > Picture > (Thumbnail, Placeholder, NameBar > MapName) · Votes > Count
--   · Bar > Fill, Percent · Header > Leading
-- Se busca con FindFirstChild: si falta algo, se usa el TextLabel plano de antes.
local Screens = {
	A = ModelA:WaitForChild("MapName"):WaitForChild("SurfaceGui"),
	B = ModelB:WaitForChild("MapName"):WaitForChild("SurfaceGui"),
	C = ModelC:WaitForChild("MapName"):WaitForChild("SurfaceGui"),
}
local BAR_TWEEN = TweenInfo.new(0.35, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)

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

local function find(root: Instance, path: { string }): Instance?
	local current: Instance? = root
	for _, name in path do
		current = current and current:FindFirstChild(name)
	end
	return current
end

local function setText(root: Instance, path: { string }, text: string)
	local item = find(root, path)
	if item and item:IsA("TextLabel") then
		item.Text = text
	end
end

-- Los carteles solo se ven durante la votación de mapa (en la intermission no hay nada)
local function setScreens(visible: boolean)
	for _, vote in VOTE_KEYS do
		local gui = Screens[vote]
		if gui and gui:IsA("SurfaceGui") then
			gui.Enabled = visible
		end
	end
end

local function render()
	local total = Votes.A + Votes.B + Votes.C
	local highest = math.max(Votes.A, Votes.B, Votes.C)
	for _, vote in VOTE_KEYS do
		local map = Maps[vote]
		local gui = Screens[vote]
		if not map then
			continue
		end
		local count = Votes[vote]
		local share = if total > 0 then count / total else 0
		setText(gui, { "Card", "Picture", "NameBar", "MapName" }, map.name)
		setText(gui, { "Card", "Votes", "Count" }, tostring(count))
		setText(gui, { "Card", "Votes", "Label" }, if count == 1 then "VOTE" else "VOTES")
		setText(gui, { "Card", "Bar", "Percent" }, ("%d%%"):format(math.floor(share * 100 + 0.5)))
		setText(gui, { "TextLabel" }, map.name .. " Votes: " .. count)
		local fill = find(gui, { "Card", "Bar", "Fill" })
		if fill and fill:IsA("GuiObject") then
			TweenService:Create(fill, BAR_TWEEN, { Size = UDim2.fromScale(share, 1) }):Play()
		end
		local leading = find(gui, { "Card", "Header", "Leading" })
		if leading and leading:IsA("GuiObject") then
			leading.Visible = count > 0 and count == highest
		end
		-- Imagen del mapa: atributo Thumbnail (rbxassetid) en el modelo del mapa
		local image = map.model:GetAttribute("Thumbnail")
		local hasImage = type(image) == "string" and image ~= ""
		local thumbnail = find(gui, { "Card", "Picture", "Thumbnail" })
		if thumbnail and thumbnail:IsA("ImageLabel") then
			thumbnail.Image = if hasImage then image :: string else ""
			thumbnail.Visible = hasImage
		end
		local placeholder = find(gui, { "Card", "Picture", "Placeholder" })
		if placeholder and placeholder:IsA("GuiObject") then
			placeholder.Visible = not hasImage
		end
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

	if PlayerManager:GetStatus(player) == "noplay" or player:GetAttribute("InMenu") == true then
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
	setScreens(true)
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
	setScreens(false)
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

-- Al arrancar el servidor todavía no hay votación
setScreens(false)

return votation
