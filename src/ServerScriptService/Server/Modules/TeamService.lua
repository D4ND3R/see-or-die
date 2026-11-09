--!strict
--[[
	TeamService
	Tipo: ModuleScript (servidor)
	Ruta: ServerScriptService > Server > Modules > TeamService

	Equipo de cada jugador (atributo "Team", ModesConfig.Teams) y grupos de colisión:
	los personajes de un mismo equipo no chocan entre sí, salvo en los equipos con
	Collide = true (los del mismo bando que sí pueden atacarse, como en el modo Rey o en
	"todos contra todos"). Entre equipos distintos siempre hay colisión.

	Cada equipo tiene su grupo "Team_<id>". Se aplica a todas las partes del personaje
	(también a las que aparecen después: herramientas, accesorios).
]]

local Players = game:GetService("Players")
local PhysicsService = game:GetService("PhysicsService")
local RunService = game:GetService("RunService")
local SettingsFolder = game:GetService("ReplicatedStorage"):WaitForChild("Settings")

assert(RunService:IsServer(), "TeamService solo funciona en el servidor")

local ModesConfig = require(SettingsFolder:WaitForChild("ModesConfig"))

local TeamService = {}

local connections: { [Player]: { RBXScriptConnection } } = {}
local characterConnections: { [Player]: RBXScriptConnection? } = {}
local started = false

local function groupName(team: string): string
	return "Team_" .. team
end

local function registerGroups()
	local names: { string } = {}
	for team in ModesConfig.Teams do
		local name = groupName(team)
		if not PhysicsService:IsCollisionGroupRegistered(name) then
			PhysicsService:RegisterCollisionGroup(name)
		end
		table.insert(names, name)
	end
	for _, name in names do
		for _, other in names do
			PhysicsService:CollisionGroupSetCollidable(name, other, true)
		end
	end
	for team, info in ModesConfig.Teams do
		if not info.Collide then
			local name = groupName(team)
			PhysicsService:CollisionGroupSetCollidable(name, name, false)
		end
	end
end

local function applyToPart(part: Instance, group: string)
	if part:IsA("BasePart") then
		part.CollisionGroup = group
	end
end

local function applyToCharacter(player: Player, character: Model)
	if character:GetAttribute("Ragdoll") == true then
		return
	end
	local team = player:GetAttribute("Team")
	local group = groupName(if type(team) == "string" and ModesConfig.Teams[team] then team else "Lobby")
	for _, descendant in character:GetDescendants() do
		applyToPart(descendant, group)
	end
	local existing = characterConnections[player]
	if existing then
		existing:Disconnect()
	end
	characterConnections[player] = character.DescendantAdded:Connect(function(descendant)
		-- Hecho un trapo (RagdollService): sus piezas van al grupo "Ragdoll"
		if character:GetAttribute("Ragdoll") == true then
			return
		end
		local currentTeam = player:GetAttribute("Team")
		applyToPart(descendant, groupName(if type(currentTeam) == "string" and ModesConfig.Teams[currentTeam] then currentTeam else "Lobby"))
	end)
end

function TeamService.SetTeam(player: Player, team: string)
	if not ModesConfig.Teams[team] then
		warn(("[TeamService] Equipo desconocido: %s"):format(team))
		return
	end
	player:SetAttribute("Team", team)
	if player.Character then
		applyToCharacter(player, player.Character)
	end
end

function TeamService.GetTeam(player: Player): string
	local team = player:GetAttribute("Team")
	return if type(team) == "string" then team else "Lobby"
end

-- true si van en el mismo bando (para el daño: "Solo" nunca comparte bando)
function TeamService.SameSide(a: Player, b: Player): boolean
	return ModesConfig.SameSide(a, b)
end

local function watch(player: Player)
	if player:GetAttribute("Team") == nil then
		player:SetAttribute("Team", "Lobby")
	end
	local list = {}
	table.insert(list, player.CharacterAdded:Connect(function(character)
		applyToCharacter(player, character)
	end))
	connections[player] = list
	if player.Character then
		applyToCharacter(player, player.Character)
	end
end

function TeamService.Start()
	if started then
		return
	end
	started = true
	registerGroups()
	Players.PlayerAdded:Connect(watch)
	for _, player in Players:GetPlayers() do
		watch(player)
	end
	Players.PlayerRemoving:Connect(function(player)
		local list = connections[player]
		if list then
			for _, connection in list do
				connection:Disconnect()
			end
		end
		connections[player] = nil
		local characterConnection = characterConnections[player]
		if characterConnection then
			characterConnection:Disconnect()
		end
		characterConnections[player] = nil
	end)
end

return TeamService
