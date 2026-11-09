--!strict

local RunService = game:GetService("RunService")
local Modules = game:GetService("ServerScriptService").Server.Modules
local GameState = require(Modules.GameState)
local AntiCheatService = require(Modules.AntiCheatService)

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
local blindVision = true -- false al acabar la ronda: el ciego ve la cinemática de su victoria
local PlayerManager = {}

-- Tabla de inversión movida fuera para no recrearla innecesariamente
local INVERSE_STATUS: { [string]: GameState.PlayerStatus } = {
	lobby = "noplay",
	noplay = "lobby"
}

-- El estado se publica como atributos del jugador para los clientes:
--   Role ("blind" | "survivor" | "na"), Status ("game" | "lobby" | "spectator" | "noplay"),
--   Alive, Playing y Blind (true solo para el ciego vivo en partida mientras dura la ronda
--   → BlindVisionClient; al terminar se quita para que vea la cinemática y la tabla).
-- Lo usan la lista de jugadores, las huellas, la visión del ciego y el botón de estado.
local function syncAttributes(player: Player, state: GameState.PlayerState)
	local role = state.role or "na"
	local status = state.status or "lobby"
	player:SetAttribute("Role", role)
	player:SetAttribute("Status", status)
	player:SetAttribute("Alive", state.alive == true)
	player:SetAttribute("Playing", state.playing == true)
	player:SetAttribute("Blind", blindVision and role == "blind" and state.playing == true and state.alive == true and status == "game")
end

-- Activa o quita la oscuridad del ciego a todos (se quita durante el fin de ronda)
function PlayerManager:SetBlindVision(enabled: boolean)
	blindVision = enabled
	for player, state in playerState do
		syncAttributes(player, state)
	end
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

function PlayerManager:GetWeapon(player: Player): string?
	local state = playerState[player]
	return if state then state.weapon else nil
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

-- Mueve el personaje de un jugador sin mirar su estado, al instante (los modos lo usan
-- justo después de repartir roles). Si el place usa StreamingEnabled, además se pide al
-- cliente que cargue el destino. El atributo TeleportedAt evita que AntiCheatService lo
-- cuente como exceso de velocidad.
function PlayerManager:MoveCharacter(player: Player, destination: CFrame)
	local character = player.Character
	if not character then return end
	local root = character:FindFirstChild("HumanoidRootPart")
	if not root or not root:IsA("BasePart") then return end

	character:SetAttribute("TeleportedAt", workspace:GetServerTimeNow())
	root.AssemblyLinearVelocity = Vector3.zero
	character:PivotTo(destination)
	if workspace.StreamingEnabled then
		task.spawn(function()
			pcall(function()
				player:RequestStreamAroundAsync(destination.Position, STREAM_TIMEOUT)
			end)
		end)
	end
end

-- Congela (o suelta) el personaje: raíz anclada y atributo "Frozen" (lo leen el
-- movimiento, las habilidades y las armas). Se usa mientras todos cargan el mapa.
function PlayerManager:SetFrozen(player: Player, frozen: boolean)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not character or not root or not root:IsA("BasePart") then return end
	root.Anchored = frozen
	character:SetAttribute("Frozen", if frozen then true else nil)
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
	if not AntiCheatService.Throttle(player, "ChangeStateRemote") then
		return false
	end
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
