--!strict
--[[
	AbilityService
	Tipo: ModuleScript (servidor)
	Ruta: ServerScriptService > Server > Modules > AbilityService

	Valida lo que piden los clientes por AbilityRemote y aplica lo que decide el servidor:

	  ("Use", abilityId, argumento)
	    · La habilidad debe estar entre las activas del jugador (LoadoutService: las que
	      llevó a la partida, o las que impone el modo, como las del juggernaut).
	    · Cooldown (con tolerancia de latencia). No se puede aturdido ni inmovilizado.
	    · Efecto: atributos del personaje, daño (DamageService), ruidos (NoiseService) y
	      efectos para los demás (EffectService).
	  ("Cancel", abilityId)   soltar la tecla de una habilidad que se mantiene (autodestrucción)
	  ("Dash", dirección)     el dash del movimiento (MovementConfig.Dash): ruido y aviso
	  ("Whistle")             silbido manual

	Silbido obligatorio: los supervivientes en partida tienen el atributo
	"WhistleDeadline" (hora del servidor). Si llega esa hora sin que hayan silbado, el
	servidor silba por ellos. Con Fantasma no silban (el ciego no puede detectarlos).

	La física de los impulsos (dash, supersalto, embestida, gancho, parpadeo) la hace el
	cliente, dueño de su personaje; aquí se valida y se marca la ventana de gracia de
	MovementSanity (DashStamp / TeleportedAt).
]]

local Players = game:GetService("Players")
local Debris = game:GetService("Debris")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

assert(RunService:IsServer(), "AbilityService solo funciona en el servidor")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local SharedModules = Shared:WaitForChild("Modules")
local GameplayConfig = require(SharedModules:WaitForChild("GameplayConfig"))
local AbilitiesConfig = require(SharedModules:WaitForChild("AbilitiesConfig"))
local MovementConfig = require(ReplicatedStorage:WaitForChild("MovementShared"):WaitForChild("MovementConfig"))
local NoiseService = require(script.Parent:WaitForChild("NoiseService"))
local EffectService = require(script.Parent:WaitForChild("EffectService"))
local DamageService = require(script.Parent:WaitForChild("DamageService"))
local LoadoutService = require(script.Parent:WaitForChild("LoadoutService"))
local AbilityRemote = Shared:WaitForChild("Remotes"):WaitForChild("AbilityRemote") :: RemoteEvent

local LATENCY_TOLERANCE = 0.75
local DASH_DIRECTIONS = { Forward = true, Back = true, Left = true, Right = true }
local FORCED_CHECK_INTERVAL = 0.2

type Handler = (player: Player, character: Model, root: BasePart, ability: any, argument: unknown) -> boolean

local AbilityService = {}

local lastUse: { [Player]: { [string]: number } } = {}
local channels: { [Player]: { Ability: string, Token: number } } = {}
local mines: { [Player]: { BasePart } } = {}
local started = false

--------------------------------------------------------------------------------
-- Utilidades
--------------------------------------------------------------------------------
local function now(): number
	return workspace:GetServerTimeNow()
end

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

local function markUsed(player: Player, key: string, offset: number?)
	local uses = lastUse[player]
	if not uses then
		uses = {}
		lastUse[player] = uses
	end
	uses[key] = os.clock() - (offset or 0)
end

local function isGhost(player: Player): boolean
	local character = player.Character
	return character ~= nil and character:GetAttribute("Ghost") == true
end

-- Ruido de un jugador (los fantasmas no hacen ruido)
local function noise(kind: string, position: Vector3, player: Player)
	if not isGhost(player) then
		NoiseService.Emit(kind, position, player)
	end
end

local function markDash(character: Model, argument: unknown)
	character:SetAttribute("DashDir", if type(argument) == "string" and DASH_DIRECTIONS[argument] then argument else "Forward")
	character:SetAttribute("DashStamp", now()) -- el último: los clientes reaccionan a este
end

-- Enemigos (según las reglas del modo) a menos de radius studs
local function enemiesInRadius(player: Player, position: Vector3, radius: number): { DamageService.Target }
	local list: { DamageService.Target } = {}
	for _, target in DamageService.CharactersInRadius(position, radius) do
		if target.Player == player then
			continue
		end
		if target.Player then
			local status = target.Player:GetAttribute("Status")
			if status ~= "game" then
				continue
			end
			local mode = workspace:GetAttribute("RoundMode")
			-- En Rey y Pilla-pilla nadie hace daño: las habilidades solo empujan (DamageService)
			if mode ~= "King" and mode ~= "Tag" and DamageService.DefaultRule(player, target.Player) == "none" then
				continue
			end
		end
		table.insert(list, target)
	end
	return list
end

local function groundBelow(position: Vector3, ignore: { Instance }): RaycastResult?
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = ignore
	params.RespectCanCollide = true
	return workspace:Raycast(position, Vector3.new(0, -12, 0), params)
end

local function clearPath(from: Vector3, to: Vector3, character: Model): boolean
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { character }
	params.RespectCanCollide = true
	local offset = to - from
	if offset.Magnitude < 0.1 then
		return true
	end
	local hit = workspace:Raycast(from, offset * 0.98, params)
	return hit == nil
end

local function effectsFolder(): Folder
	local existing = workspace:FindFirstChild("AbilityObjects")
	if existing and existing:IsA("Folder") then
		return existing
	end
	local folder = Instance.new("Folder")
	folder.Name = "AbilityObjects"
	folder.Parent = workspace
	return folder
end

--------------------------------------------------------------------------------
-- Minas
--------------------------------------------------------------------------------
local function mineTemplate(): BasePart
	local assets = ReplicatedStorage:FindFirstChild("Assets")
	local mine = assets and assets:FindFirstChild("Mine")
	if mine and mine:IsA("BasePart") then
		return mine
	end
	local part = Instance.new("Part")
	part.Name = "Mine"
	part.Shape = Enum.PartType.Cylinder
	part.Size = Vector3.new(0.35, 2, 2)
	part.Color = Color3.fromRGB(45, 45, 50)
	part.Material = Enum.Material.Metal
	return part
end

local function removeMine(player: Player, mine: BasePart)
	local list = mines[player]
	if list then
		local index = table.find(list, mine)
		if index then
			table.remove(list, index)
		end
	end
	mine:Destroy()
end

local function placeMine(player: Player, character: Model, root: BasePart, ability: any): boolean
	local hit = groundBelow(root.Position, { character, effectsFolder() })
	if not hit then
		return false
	end
	local list = mines[player] or {}
	mines[player] = list
	while #list >= ability.MaxActive do
		removeMine(player, list[1])
	end
	local mine = mineTemplate():Clone()
	mine.Anchored = true
	mine.CanCollide = false
	mine.CanQuery = false
	mine.CanTouch = false
	mine.CFrame = CFrame.new(hit.Position + Vector3.new(0, 0.18, 0)) * CFrame.Angles(0, 0, math.rad(90))
	mine:SetAttribute("Owner", player.UserId)
	mine:SetAttribute("ArmedAt", now() + ability.ArmTime)
	mine.Parent = effectsFolder()
	table.insert(list, mine)
	EffectService.Play("MinePlace", mine.Position)
	local born = os.clock()
	task.spawn(function()
		while mine.Parent and os.clock() - born < ability.Lifetime do
			task.wait(0.15)
			if now() < (mine:GetAttribute("ArmedAt") :: number) then
				continue
			end
			if player.Parent ~= Players then
				break
			end
			local victims = enemiesInRadius(player, mine.Position, ability.TriggerRadius)
			if #victims > 0 then
				local position = mine.Position
				removeMine(player, mine)
				EffectService.Play("Explosion", position)
				NoiseService.Emit("Explosion", position, nil)
				DamageService.Explode(player, position, ability.BlastRadius, ability.Damage, ability.Knockback, { Source = "Mine" })
				return
			end
		end
		if mine.Parent then
			removeMine(player, mine)
		end
	end)
	return true
end

--------------------------------------------------------------------------------
-- Habilidades
--------------------------------------------------------------------------------
local HANDLERS: { [string]: Handler } = {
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
	Leap = function(player, character, root)
		character:SetAttribute("DashStamp", now())
		noise("Leap", root.Position, player)
		return true
	end,
	Stealth = function(player, character, root, ability)
		DamageService.SetTimed(character, "Stealth", true, ability.Duration, function()
			local currentRoot = character:FindFirstChild("HumanoidRootPart")
			if currentRoot and currentRoot:IsA("BasePart") then
				EffectService.Play("StealthEnd", currentRoot)
			end
		end)
		EffectService.Play("Stealth", root, player)
		return true
	end,
	Adrenaline = function(player, character, root, ability)
		DamageService.SetTimed(character, "MovementSpeedMultiplier", ability.SpeedMultiplier, ability.Duration)
		DamageService.SetTimed(character, "InfiniteStamina", true, ability.Duration)
		EffectService.Play("Adrenaline", root, player)
		return true
	end,
	Heal = function(player, character, root, ability)
		local humanoid = character:FindFirstChildOfClass("Humanoid")
		if not humanoid or humanoid.Health >= humanoid.MaxHealth then
			return false
		end
		local ticks = math.max(1, math.floor(ability.Duration / 0.25))
		task.spawn(function()
			for _ = 1, ticks do
				if humanoid.Health <= 0 or not character.Parent then
					return
				end
				humanoid.Health = math.min(humanoid.MaxHealth, humanoid.Health + ability.Amount / ticks)
				task.wait(0.25)
			end
		end)
		EffectService.Play("Heal", root, player)
		return true
	end,
	Grapple = function(player, character, root, ability, argument)
		if typeof(argument) ~= "Vector3" then
			return false
		end
		local target = argument :: Vector3
		if (target - root.Position).Magnitude > ability.Range + 8 or not clearPath(root.Position, target, character) then
			return false
		end
		-- Cuerda visible para todos durante el tirón
		local anchor = Instance.new("Part")
		anchor.Name = "GrappleAnchor"
		anchor.Size = Vector3.new(0.4, 0.4, 0.4)
		anchor.Anchored = true
		anchor.CanCollide = false
		anchor.CanQuery = false
		anchor.CanTouch = false
		anchor.Transparency = 1
		anchor.Position = target
		anchor.Parent = effectsFolder()
		local hand = character:FindFirstChild("Right Arm")
		local handAttachment = Instance.new("Attachment")
		handAttachment.Name = "GrappleHand"
		handAttachment.Position = Vector3.new(0, -1, 0)
		handAttachment.Parent = if hand and hand:IsA("BasePart") then hand else root
		local targetAttachment = Instance.new("Attachment")
		targetAttachment.Parent = anchor
		local beam = Instance.new("Beam")
		beam.Attachment0 = handAttachment
		beam.Attachment1 = targetAttachment
		beam.Width0 = 0.18
		beam.Width1 = 0.18
		beam.FaceCamera = true
		beam.Color = ColorSequence.new(Color3.fromRGB(220, 200, 160))
		beam.LightInfluence = 0
		beam.Parent = anchor
		Debris:AddItem(anchor, ability.MaxTime + 0.2)
		Debris:AddItem(handAttachment, ability.MaxTime + 0.2)
		character:SetAttribute("DashStamp", now())
		noise("Grapple", root.Position, player)
		return true
	end,
	Blink = function(player, character, root, ability, argument)
		if typeof(argument) ~= "Vector3" then
			return false
		end
		local target = argument :: Vector3
		if (target - root.Position).Magnitude > ability.Distance + 5 or not clearPath(root.Position, target, character) then
			return false
		end
		character:SetAttribute("TeleportedAt", now())
		EffectService.Play("Blink", root.Position, player)
		EffectService.Play("Blink", target, player)
		noise("Blink", root.Position, player)
		return true
	end,
	Shield = function(player, character, root, ability)
		DamageService.SetTimed(character, "ShieldUntil", now() + ability.Duration, ability.Duration)
		EffectService.Play("Shield", root, player)
		return true
	end,
	Parry = function(_player, character, _root, ability)
		local start = now()
		DamageService.SetTimed(character, "ParryUntil", start + ability.Window, ability.Window + 0.1)
		DamageService.SetTimed(character, "ParryFailUntil", start + ability.Window + ability.FailWindow, ability.Window + ability.FailWindow + 0.1)
		return true
	end,
	Ghost = function(player, character, root, ability)
		local function finish()
			local currentRoot = character:FindFirstChild("HumanoidRootPart")
			if currentRoot and currentRoot:IsA("BasePart") then
				EffectService.Play("GhostEnd", currentRoot)
			end
		end
		DamageService.SetTimed(character, "Ghost", true, ability.Duration, finish)
		DamageService.SetTimed(character, "Stealth", true, ability.Duration)
		DamageService.SetTimed(character, "MovementSpeedMultiplier", ability.SpeedMultiplier, ability.Duration)
		EffectService.Play("Ghost", root, player)
		-- No silba mientras dure: se aplaza el silbido obligatorio
		local deadline = player:GetAttribute(GameplayConfig.Whistle.DeadlineAttribute)
		if type(deadline) == "number" then
			player:SetAttribute(GameplayConfig.Whistle.DeadlineAttribute, math.max(deadline, now() + ability.Duration + 3))
		end
		return true
	end,
	Lunge = function(player, character, root, ability, argument)
		markDash(character, argument)
		noise("Lunge", root.Position, player)
		if (ability.ContactDamage or 0) > 0 then
			-- Daño por contacto mientras dura la embestida (una vez por víctima)
			local hit: { [Model]: boolean } = {}
			local endTime = os.clock() + ability.Duration + 0.15
			task.spawn(function()
				while os.clock() < endTime and root.Parent do
					for _, target in enemiesInRadius(player, root.Position, 4.5) do
						if not hit[target.Model] then
							hit[target.Model] = true
							DamageService.Apply(player, target.Model, ability.ContactDamage, {
								Source = "Lunge",
								Knockback = 60,
								From = root.Position,
								Effect = "HammerHit",
							})
						end
					end
					task.wait()
				end
			end)
		end
		return true
	end,
	Mine = function(player, character, root, ability)
		return placeMine(player, character, root, ability)
	end,
	Scream = function(player, _character, root, ability)
		for _, target in enemiesInRadius(player, root.Position, ability.Radius) do
			DamageService.SetTimed(target.Model, "SlowMultiplier", ability.SlowMultiplier, ability.Duration)
		end
		NoiseService.Emit("Scream", root.Position, player)
		return true
	end,
	Stomp = function(player, _character, root, ability)
		for _, target in enemiesInRadius(player, root.Position, ability.Radius) do
			DamageService.Apply(player, target.Model, ability.Damage, {
				Source = "Stomp",
				Knockback = ability.Knockback,
				From = root.Position,
			})
		end
		EffectService.Play("Stomp", root.Position - Vector3.new(0, 2.5, 0))
		NoiseService.Emit("Stomp", root.Position, player)
		return true
	end,
	Reveal = function(player, _character, root)
		NoiseService.Emit("Reveal", root.Position, player)
		return true
	end,
	Terminator = function(player, _character, root, ability)
		for _, other in Players:GetPlayers() do
			local character = other.Character
			if other == player or not character or other:GetAttribute("Status") ~= "game" or other:GetAttribute("Alive") ~= true then
				continue
			end
			if DamageService.DefaultRule(player, other) == "none" then
				continue
			end
			local existing = character:FindFirstChild("TerminatorMark")
			if existing then
				existing:Destroy()
			end
			local mark = Instance.new("Highlight")
			mark.Name = "TerminatorMark"
			mark.FillColor = Color3.fromRGB(255, 30, 30)
			mark.OutlineColor = Color3.fromRGB(255, 80, 80)
			mark.FillTransparency = 0.45
			mark.OutlineTransparency = 0
			mark.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
			mark.Parent = character
			Debris:AddItem(mark, ability.Duration)
			DamageService.SetTimed(character, "MarkedUntil", now() + ability.Duration, ability.Duration)
		end
		NoiseService.Emit("Terminator", root.Position, player)
		return true
	end,
}

--------------------------------------------------------------------------------
-- Autodestrucción (se mantiene la tecla)
--------------------------------------------------------------------------------
local function startChannel(player: Player, character: Model, root: BasePart, abilityId: string, ability: any): boolean
	if channels[player] then
		return false
	end
	local token = math.random(1, 1e9)
	channels[player] = { Ability = abilityId, Token = token }
	character:SetAttribute("MovementLocked", true)
	character:SetAttribute("ChannelEnds", now() + ability.HoldTime)
	NoiseService.Emit("SelfDestruct", root.Position, player)
	task.delay(ability.HoldTime, function()
		local channel = channels[player]
		if not channel or channel.Token ~= token then
			return
		end
		channels[player] = nil
		character:SetAttribute("MovementLocked", nil)
		character:SetAttribute("ChannelEnds", nil)
		local _, currentRoot = getLivingRoot(player)
		if not currentRoot or player.Character ~= character then
			return
		end
		local position = currentRoot.Position
		EffectService.Play("BigExplosion", position)
		NoiseService.Emit("Explosion", position, player)
		DamageService.Explode(player, position, ability.Radius, ability.Damage, ability.Knockback, { Source = abilityId })
	end)
	return true
end

local function cancelChannel(player: Player, abilityId: unknown)
	local channel = channels[player]
	if not channel or channel.Ability ~= abilityId then
		return
	end
	channels[player] = nil
	local character = player.Character
	if character then
		character:SetAttribute("MovementLocked", nil)
		character:SetAttribute("ChannelEnds", nil)
	end
	-- Cancelar cuesta un tercio del cooldown
	local ability = AbilitiesConfig.Abilities[channel.Ability]
	if ability then
		markUsed(player, channel.Ability, ability.Cooldown * 2 / 3)
	end
end

--------------------------------------------------------------------------------
-- Uso
--------------------------------------------------------------------------------
local function onUse(player: Player, abilityId: unknown, argument: unknown)
	if type(abilityId) ~= "string" then
		return
	end
	local ability = AbilitiesConfig.Abilities[abilityId]
	local handlerName = AbilitiesConfig.HandlerOf(abilityId)
	local handler = HANDLERS[handlerName]
	if not ability or (not handler and not ability.Hold) then
		return
	end
	if not table.find(LoadoutService.GetActiveAbilities(player), abilityId) then
		return
	end
	local character, root = getLivingRoot(player)
	if not character or not root or not isReady(player, abilityId, ability.Cooldown) then
		return
	end
	if DamageService.IsStunned(character) or character:GetAttribute("MovementLocked") == true then
		return
	end
	local ok: boolean
	if ability.Hold then
		ok = startChannel(player, character, root, abilityId, ability)
	else
		ok = (handler :: Handler)(player, character, root, ability, argument)
	end
	if ok then
		markUsed(player, abilityId)
	end
end

local function onDash(player: Player, direction: unknown)
	local dash = MovementConfig.Dash
	local character, root = getLivingRoot(player)
	if not dash.Enabled or not character or not root or not isReady(player, "Dash", dash.Cooldown) then
		return
	end
	if DamageService.IsStunned(character) or character:GetAttribute("MovementLocked") == true then
		return
	end
	markUsed(player, "Dash")
	markDash(character, direction)
	noise("Dash", root.Position, player)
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
		player:SetAttribute(whistle.DeadlineAttribute, now() + whistle.ForcedInterval)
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
	noise("Whistle", root.Position, player)
	resetDeadline(player)
end

local function updateForcedWhistles()
	local current = now()
	for _, player in Players:GetPlayers() do
		if not whistle.Enabled or not isForcedToWhistle(player) then
			if player:GetAttribute(whistle.DeadlineAttribute) ~= nil then
				player:SetAttribute(whistle.DeadlineAttribute, nil)
			end
			continue
		end
		local deadline = player:GetAttribute(whistle.DeadlineAttribute)
		if type(deadline) ~= "number" then
			player:SetAttribute(whistle.DeadlineAttribute, current + whistle.ForcedInterval)
		elseif current >= deadline then
			local _, root = getLivingRoot(player)
			if root and not isGhost(player) then
				markUsed(player, "Whistle")
				-- También le llega a él: no lo pidió su cliente
				NoiseService.Emit("Whistle", root.Position, player, { IncludeSource = true })
			end
			player:SetAttribute(whistle.DeadlineAttribute, current + whistle.ForcedInterval)
		end
	end
end

-- Al terminar la ronda: fuera minas, cuerdas y cargas pendientes
function AbilityService.ResetRound()
	for player, list in mines do
		for _, mine in table.clone(list) do
			removeMine(player, mine)
		end
	end
	table.clear(mines)
	for player in channels do
		local character = player.Character
		if character then
			character:SetAttribute("MovementLocked", nil)
			character:SetAttribute("ChannelEnds", nil)
		end
	end
	table.clear(channels)
	local folder = workspace:FindFirstChild("AbilityObjects")
	if folder then
		folder:ClearAllChildren()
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
		elseif action == "Cancel" then
			cancelChannel(player, abilityId)
		elseif action == "Dash" then
			onDash(player, abilityId)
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
		channels[player] = nil
		local list = mines[player]
		if list then
			for _, mine in list do
				mine:Destroy()
			end
			mines[player] = nil
		end
	end)
end

return AbilityService
