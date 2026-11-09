--!strict
--[[
	AbilityService
	Tipo: ModuleScript (servidor)
	Ruta: ServerScriptService > Server > Modules > AbilityService

	Valida las habilidades que piden los clientes por AbilityRemote y aplica lo que
	tiene que decidir el servidor:

	  ("Use", abilityId, argumento)
	    · La habilidad debe estar equipada (LoadoutService) y ser de un inventario que el
	      jugador pueda usar ahora: General siempre que esté vivo; Survivor/Blind solo
	      con ese rol durante la partida.
	    · Cooldown de AbilitiesConfig (con tolerancia de latencia).
	    · Efecto en el servidor: atributos del personaje (DashStamp para que los demás
	      animen el dash y MovementSanity no lo cuente; MovementSpeedMultiplier; Stealth;
	      ShieldUntil), ruidos (NoiseService) y efectos para los demás (EffectService).
	  ("Whistle")
	    · Cooldown de GameplayConfig.Whistle y ruido "Whistle".

	Silbido obligatorio: los supervivientes en partida tienen el atributo
	"WhistleDeadline" (hora del servidor). Si llega esa hora sin que hayan silbado, el
	servidor silba por ellos; silbar a mano reinicia la cuenta.

	La física de los impulsos (dash, supersalto, embestida) la hace el cliente, dueño de
	su personaje; aquí se limita cuántas veces puede replicarse y hacer ruido.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

assert(RunService:IsServer(), "AbilityService solo funciona en el servidor")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local SharedModules = Shared:WaitForChild("Modules")
local GameplayConfig = require(SharedModules:WaitForChild("GameplayConfig"))
local AbilitiesConfig = require(SharedModules:WaitForChild("AbilitiesConfig"))
local NoiseService = require(script.Parent:WaitForChild("NoiseService"))
local EffectService = require(script.Parent:WaitForChild("EffectService"))
local AbilityRemote = Shared:WaitForChild("Remotes"):WaitForChild("AbilityRemote") :: RemoteEvent

-- Margen para la latencia: el cliente cuenta el cooldown desde que pulsa, el servidor
-- desde que le llega el mensaje.
local LATENCY_TOLERANCE = 0.75
local DASH_DIRECTIONS = { Forward = true, Back = true, Left = true, Right = true }
local FORCED_CHECK_INTERVAL = 0.2

type Handler = (player: Player, character: Model, root: BasePart, ability: any, argument: unknown) -> boolean

local AbilityService = {}

local lastUse: { [Player]: { [string]: number } } = {}
local tokens: { [Model]: { [string]: number } } = {}
local started = false

local function getLivingRoot(player: Player): (Model?, BasePart?)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not character or not humanoid or humanoid.Health <= 0 or not root or not root:IsA("BasePart") then
		return nil, nil
	end
	return character, root
end

local function isReady(player: Player, key: string, cooldown: number): boolean
	local uses = lastUse[player]
	local last = uses and uses[key]
	return not last or os.clock() - last >= cooldown - LATENCY_TOLERANCE
end

local function markUsed(player: Player, key: string)
	local uses = lastUse[player]
	if not uses then
		uses = {}
		lastUse[player] = uses
	end
	uses[key] = os.clock()
end

-- Atributo temporal en el personaje: se quita al acabar salvo que otra activación lo renueve.
local function setTimedAttribute(character: Model, attribute: string, value: any, duration: number, onEnd: (() -> ())?)
	local characterTokens = tokens[character]
	if not characterTokens then
		characterTokens = {}
		tokens[character] = characterTokens
		character.Destroying:Connect(function()
			tokens[character] = nil
		end)
	end
	local token = (characterTokens[attribute] or 0) + 1
	characterTokens[attribute] = token
	character:SetAttribute(attribute, value)
	task.delay(duration, function()
		local current = tokens[character]
		if current and current[attribute] == token and character.Parent then
			character:SetAttribute(attribute, nil)
			if onEnd then
				onEnd()
			end
		end
	end)
end

local function directionArgument(argument: unknown): string
	return if type(argument) == "string" and DASH_DIRECTIONS[argument] then argument else "Forward"
end

local function markDash(character: Model, argument: unknown)
	character:SetAttribute("DashDir", directionArgument(argument))
	character:SetAttribute("DashStamp", workspace:GetServerTimeNow()) -- el último: los clientes reaccionan a este
end

--------------------------------------------------------------------------------
-- Habilidades
--------------------------------------------------------------------------------
local HANDLERS: { [string]: Handler } = {
	Dash = function(player, character, root, _ability, argument)
		markDash(character, argument)
		NoiseService.Emit("Dash", root.Position, player)
		return true
	end,
	Leap = function(player, _character, root)
		NoiseService.Emit("Leap", root.Position, player)
		return true
	end,
	Adrenaline = function(player, character, root, ability)
		setTimedAttribute(character, "MovementSpeedMultiplier", ability.SpeedMultiplier, ability.Duration)
		EffectService.Play("Adrenaline", root, player)
		return true
	end,
	Decoy = function(_player, _character, root, ability, argument)
		if typeof(argument) ~= "Vector3" then
			return false
		end
		local target = argument :: Vector3
		local offset = target - root.Position
		if offset.Magnitude > ability.Range + 6 then
			target = root.Position + offset.Unit * ability.Range
		end
		-- Sin autor: suena como un silbido normal pero el ciego no ve a nadie allí
		NoiseService.Emit("Whistle", target, nil)
		return true
	end,
	Stealth = function(player, character, root, ability)
		setTimedAttribute(character, "Stealth", true, ability.Duration, function()
			local currentRoot = character:FindFirstChild("HumanoidRootPart")
			if currentRoot and currentRoot:IsA("BasePart") then
				EffectService.Play("StealthEnd", currentRoot)
			end
		end)
		EffectService.Play("Stealth", root, player)
		return true
	end,
	Shield = function(player, character, root, ability)
		setTimedAttribute(character, "ShieldUntil", workspace:GetServerTimeNow() + ability.Duration, ability.Duration)
		EffectService.Play("Shield", root, player)
		return true
	end,
	Echo = function(player, _character, root)
		NoiseService.Emit("Echo", root.Position, player)
		return true
	end,
	Reveal = function(player, _character, root)
		NoiseService.Emit("Reveal", root.Position, player)
		return true
	end,
	Lunge = function(player, character, root, _ability, argument)
		markDash(character, argument)
		NoiseService.Emit("Lunge", root.Position, player)
		return true
	end,
}

-- ¿Puede usar ahora mismo una habilidad de ese inventario?
local function canUseSlot(player: Player, slot: string): boolean
	if slot == "General" then
		return true
	end
	return AbilitiesConfig.GetRoleSlot(player) == slot
end

local function onUse(player: Player, abilityId: unknown, argument: unknown)
	if type(abilityId) ~= "string" then
		return
	end
	local ability = AbilitiesConfig.Abilities[abilityId]
	local handler = HANDLERS[abilityId]
	if not ability or not handler then
		return
	end
	if AbilitiesConfig.GetEquipped(player, ability.Category) ~= abilityId or not canUseSlot(player, ability.Category) then
		return
	end
	local character, root = getLivingRoot(player)
	if not character or not root or not isReady(player, abilityId, ability.Cooldown) then
		return
	end
	if handler(player, character, root, ability, argument) then
		markUsed(player, abilityId)
	end
end

--------------------------------------------------------------------------------
-- Silbido (manual y obligatorio)
--------------------------------------------------------------------------------
local whistle = GameplayConfig.Whistle

local function isForcedToWhistle(player: Player): boolean
	local role = player:GetAttribute("Role")
	return player:GetAttribute("Status") == "game"
		and player:GetAttribute("Alive") == true
		and type(role) == "string"
		and whistle.ForcedRoles[role] == true
end

local function resetDeadline(player: Player)
	if isForcedToWhistle(player) then
		player:SetAttribute(whistle.DeadlineAttribute, workspace:GetServerTimeNow() + whistle.ForcedInterval)
	end
end

local function onWhistle(player: Player)
	if not whistle.Enabled then
		return
	end
	local _, root = getLivingRoot(player)
	if not root or not isReady(player, "Whistle", whistle.Cooldown) then
		return
	end
	markUsed(player, "Whistle")
	NoiseService.Emit("Whistle", root.Position, player)
	resetDeadline(player)
end

local function updateForcedWhistles()
	local now = workspace:GetServerTimeNow()
	for _, player in Players:GetPlayers() do
		if not whistle.Enabled or not isForcedToWhistle(player) then
			if player:GetAttribute(whistle.DeadlineAttribute) ~= nil then
				player:SetAttribute(whistle.DeadlineAttribute, nil)
			end
			continue
		end
		local deadline = player:GetAttribute(whistle.DeadlineAttribute)
		if type(deadline) ~= "number" then
			player:SetAttribute(whistle.DeadlineAttribute, now + whistle.ForcedInterval)
		elseif now >= deadline then
			local _, root = getLivingRoot(player)
			if root then
				markUsed(player, "Whistle")
				-- También le llega a él: no lo pidió su cliente
				NoiseService.Emit("Whistle", root.Position, player, { IncludeSource = true })
			end
			player:SetAttribute(whistle.DeadlineAttribute, now + whistle.ForcedInterval)
		end
	end
end

function AbilityService.Start()
	if started then
		return
	end
	started = true

	AbilityRemote.OnServerEvent:Connect(function(player: Player, action: unknown, abilityId: unknown, argument: unknown)
		if action == "Use" then
			onUse(player, abilityId, argument)
		elseif action == "Whistle" then
			onWhistle(player)
		end
	end)

	local accumulator = 0
	RunService.Heartbeat:Connect(function(dt: number)
		accumulator += dt
		if accumulator >= FORCED_CHECK_INTERVAL then
			accumulator = 0
			updateForcedWhistles()
		end
	end)

	Players.PlayerRemoving:Connect(function(player)
		lastUse[player] = nil
	end)
end

return AbilityService
