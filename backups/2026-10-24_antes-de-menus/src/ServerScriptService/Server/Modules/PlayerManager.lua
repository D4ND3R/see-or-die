--!strict

local RunService = game:GetService("RunService")
local Modules = game:GetService("ServerScriptService").Server.Modules
local GameState = require(Modules.GameState)

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Remotes = ReplicatedStorage.Shared.Remotes

local ChangeStateRemote = Remotes.ChangeStateRemote

assert(RunService:IsServer(), "PlayerManager solo funciona en el servidor")

export type PartialPlayerState = {
	playing: boolean?,
	role: GameState.Role?,
	weapon: string?,
	alive: boolean?,
	root: BasePart?,
	humanoid: Humanoid?,
	status: GameState.PlayerStatus?,
}

local STREAM_TIMEOUT = 3

local playerList: { Player } = {}
local playerState: { [Player]: GameState.PlayerState } = {}
local PlayerManager = {}

-- Tabla de inversión movida fuera para no recrearla innecesariamente
local INVERSE_STATUS: { [string]: GameState.PlayerStatus } = {
	lobby = "noplay",
	noplay = "lobby"
}

-- El estado se publica como atributos del jugador para los clientes:
--   Role ("blind" | "survivor" | "na"), Status ("game" | "lobby" | "spectator" | "noplay"),
--   Alive, Playing y Blind (true solo para el ciego vivo en partida → BlindVisionClient).
-- Lo usan la lista de jugadores, las huellas, la visión del ciego y el botón de estado.
local function syncAttributes(player: Player, state: GameState.PlayerState)
	local role = state.role or "na"
	local status = state.status or "lobby"
	player:SetAttribute("Role", role)
	player:SetAttribute("Status", status)
	player:SetAttribute("Alive", state.alive == true)
	player:SetAttribute("Playing", state.playing == true)
	player:SetAttribute("Blind", role == "blind" and state.playing == true and state.alive == true and status == "game")
end

function PlayerManager:AddPlayer(player: Player, initialState: GameState.PlayerState)
	if not table.find(playerList, player) then
		table.insert(playerList, player)
	end
	playerState[player] = initialState
	syncAttributes(player, initialState)
end

function PlayerManager:RemovePlayer(player: Player)
	local index = table.find(playerList, player)
	if index then
		table.remove(playerList, index)
	end
	playerState[player] = nil
end

function PlayerManager:IsPlaying(player: Player): boolean?
	local state = playerState[player]
	return if state then state.playing else nil
end

function PlayerManager:GetRole(player: Player): GameState.Role?
	local state = playerState[player]
	return if state then state.role else nil
end

function PlayerManager:IsAlive(player: Player): boolean?
	local state = playerState[player]
	return if state then state.alive else nil
end

function PlayerManager:GetStatus(player: Player): GameState.PlayerStatus?
	local state = playerState[player]
	return if state then state.status else nil
end

function PlayerManager:UpdateState(player: Player, patch: PartialPlayerState)
	local state = playerState[player]
	if not state then return end
	for key, value in patch :: any do
		(state :: any)[key] = value
	end
	syncAttributes(player, state)
end

-- Mueve el personaje de un jugador sin mirar su estado. Con StreamingEnabled se pide
-- antes al cliente que cargue el destino (así no cae a través de un suelo que aún no le
-- ha llegado); se hace en otro hilo para no esperar en serie a cada jugador.
-- El atributo TeleportedAt evita que MovementSanity lo cuente como exceso de velocidad.
function PlayerManager:MoveCharacter(player: Player, destination: CFrame)
	local character = player.Character
	if not character then return end
	local root = character:FindFirstChild("HumanoidRootPart")
	if not root or not root:IsA("BasePart") then return end

	task.spawn(function()
		pcall(function()
			player:RequestStreamAroundAsync(destination.Position, STREAM_TIMEOUT)
		end)
		if player.Character ~= character or not character.Parent then
			return
		end
		character:SetAttribute("TeleportedAt", workspace:GetServerTimeNow())
		character:PivotTo(destination)
	end)
end

-- Teletransporta solo a los jugadores vivos en partida.
function PlayerManager:Teleport(list: { Player }, destination: CFrame)
	for _, player in list do
		local state = playerState[player]
		if not state or not state.playing or not state.alive then continue end
		PlayerManager:MoveCharacter(player, destination)
	end
end

ChangeStateRemote.OnServerInvoke = function(player: Player): any
	local CurrentStatus = PlayerManager:GetStatus(player)

	if (CurrentStatus == "game") or (CurrentStatus == "spectator") or (CurrentStatus == nil) then
		return false
	end

	local nextStatus = INVERSE_STATUS[CurrentStatus]
	if nextStatus then
		local patch: PartialPlayerState = { status = nextStatus :: GameState.PlayerStatus }
		PlayerManager:UpdateState(player, patch)
	end
	return PlayerManager:GetStatus(player)
end

return PlayerManager
