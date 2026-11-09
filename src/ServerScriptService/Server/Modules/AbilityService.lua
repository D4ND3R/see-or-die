--!strict
--[[
	AbilityService
	Tipo: ModuleScript (servidor)
	Ruta: ServerScriptService > Server > Modules > AbilityService

	Valida lo que piden los clientes por AbilityRemote y aplica lo que decide el servidor:

	  ("Use", abilityId, argumento)
	    · La habilidad debe estar entre las activas del jugador (LoadoutService: las que
	      llevó a la partida, o las que impone el modo, como las del juggernaut).
	    · Cooldown (con tolerancia de latencia). No se puede aturdido, inmovilizado ni
	      congelado (mientras todos cargan el mapa).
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
	AntiCheatService (DashStamp / TeleportedAt / MovementGraceUntil).
]]

local Players = game:GetService("Players")
local Debris = game:GetService("Debris")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SettingsFolder = game:GetService("ReplicatedStorage"):WaitForChild("Settings")

assert(RunService:IsServer(), "AbilityService solo funciona en el servidor")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local GameplayConfig = require(SettingsFolder:WaitForChild("GameplayConfig"))
local AbilitiesConfig = require(SettingsFolder:WaitForChild("AbilitiesConfig"))
local MovementConfig = require(SettingsFolder:WaitForChild("MovementConfig"))
local NoiseService = require(script.Parent:WaitForChild("NoiseService"))
local NoiseMeterService = require(script.Parent:WaitForChild("NoiseMeterService"))
local EffectService = require(script.Parent:WaitForChild("EffectService"))
local DamageService = require(script.Parent:WaitForChild("DamageService"))
local LoadoutService = require(script.Parent:WaitForChild("LoadoutService"))
local DataService = require(script.Parent:WaitForChild("DataService"))
local AbilityRemote = Shared:WaitForChild("Remotes"):WaitForChild("AbilityRemote") :: RemoteEvent

local LATENCY_TOLERANCE = 0.75
local DASH_DIRECTIONS = { Forward = true, Back = true, Left = true, Right = true }
local FORCED_CHECK_INTERVAL = 0.2

type Handler = (player: Player, character: Model, root: BasePart, ability: any, argument: unknown) -> boolean

local AbilityService = {}

local lastUse: { [Player]: { [string]: number } } = {}
local channels: { [Player]: { Ability: string, Token: number } } = {}
local mines: { [Player]: { BasePart } } = {}
-- Todas las minas se comprueban en un solo bucle (antes, un hilo por mina)
type MineData = { Player: Player, Ability: any, Born: number }
local mineData: { [BasePart]: MineData } = {}
local MINE_CHECK_INTERVAL = 0.15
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
	mineData[mine] = nil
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
	mineData[mine] = { Player = player, Ability = ability, Born = os.clock() }
	EffectService.Play("MinePlace", mine.Position)
	return true
end

-- Comprueba todas las minas: caducan, se desactivan si su dueño se va y explotan cuando
-- un enemigo se acerca (ya armadas)
local function updateMines()
	local current = now()
	for mine, data in mineData do
		if not mine.Parent then
			mineData[mine] = nil
		elseif os.clock() - data.Born >= data.Ability.Lifetime or data.Player.Parent ~= Players then
			removeMine(data.Player, mine)
		elseif current >= (mine:GetAttribute("ArmedAt") :: number) then
			local ability = data.Ability
			if #enemiesInRadius(data.Player, mine.Position, ability.TriggerRadius) > 0 then
				local position = mine.Position
				removeMine(data.Player, mine)
				EffectService.Play("Explosion", position)
				NoiseService.Emit("Explosion", position, nil)
				DamageService.Explode(data.Player, position, ability.BlastRadius, ability.Damage, ability.Knockback, { Source = "Mine" })
			end
		end
	end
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
	Leap = function(player, character, root, ability)
		character:SetAttribute("DashStamp", now())
		EffectService.Play("Leap", root, player)
		if ability.GroundFx then
			EffectService.Play(ability.GroundFx, root.Position - Vector3.new(0, 2.5, 0), player)
		end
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
		-- El gancho puede tirar de ti varios segundos: el anti-trampas no lo cuenta
		character:SetAttribute("MovementGraceUntil", now() + ability.MaxTime + 0.5)
		EffectService.Play("Grapple", target, player)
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
	Parry = function(player, character, root, ability, argument)
		EffectService.Play("ParryReady", root, player)
		-- La ventana empieza cuando pulsaste (hora del servidor que manda el cliente), no
		-- cuando llega el aviso: con ping alto el parry sigue saliendo a tiempo
		local current = now()
		local start = current
		if type(argument) == "number" and argument == argument then
			start = math.clamp(argument, current - (ability.MaxRewind or 0.35), current)
		end
		local parryEnds = start + ability.Window + (ability.LatencyGrace or 0)
		local failEnds = parryEnds + ability.FailWindow
		DamageService.SetTimed(character, "ParryUntil", parryEnds, parryEnds - current + 0.1)
		DamageService.SetTimed(character, "ParryFailUntil", failEnds, failEnds - current + 0.1)
		-- Postura de parry visible para todos mientras dura la ventana
		local old = character:FindFirstChild("ParryStance")
		if old then
			old:Destroy()
		end
		local stance = Instance.new("Highlight")
		stance.Name = "ParryStance"
		stance.FillColor = Color3.fromRGB(150, 220, 255)
		stance.OutlineColor = Color3.fromRGB(255, 255, 255)
		stance.FillTransparency = 0.55
		stance.OutlineTransparency = 0
		stance.DepthMode = Enum.HighlightDepthMode.Occluded
		stance.Parent = character
		Debris:AddItem(stance, math.max(parryEnds - current, 0.1))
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
		EffectService.Play("Lunge", root, player)
		if ability.GroundFx then
			EffectService.Play(ability.GroundFx, root, player)
		end
		noise("Lunge", root.Position, player)
		if (ability.ContactDamage or 0) > 0 then
			-- Daño por contacto mientras dura la embestida (una vez por víctima)
			local hit: { [Model]: boolean } = {}
			local endTime = os.clock() + ability.Duration + 0.15
			task.spawn(function()
				while os.clock() < endTime and root.Parent do
					-- Si le hacen parry, la embestida se corta (queda aturdido)
					if DamageService.IsStunned(character) then
						break
					end
					for _, target in enemiesInRadius(player, root.Position, 4.5) do
						if not hit[target.Model] then
							hit[target.Model] = true
							DamageService.Apply(player, target.Model, ability.ContactDamage, {
								Source = "Lunge",
								Melee = true, -- se puede hacer parry a una embestida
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
			local targetRoot = target.Model:FindFirstChild("HumanoidRootPart")
			if targetRoot and targetRoot:IsA("BasePart") then
				EffectService.Play("Slowed", targetRoot)
			end
		end
		EffectService.Play("Scream", root.Position, player)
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
		EffectService.Play(ability.Effect or "Stomp", root.Position - Vector3.new(0, 2.5, 0))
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
		EffectService.Play("Terminator", root, player)
		NoiseService.Emit("Terminator", root.Position, player)
		return true
	end,
}

--------------------------------------------------------------------------------
-- Autodestrucción (Channel: se pulsa una vez y no se puede cancelar)
--   · Mientras carga: quieto (MovementLocked) e invulnerable (DamageService mira
--     ChannelEnds), brillo rojo, una esfera que crece hasta el radio de la explosión,
--     cuenta atrás encima de la cabeza y pitidos cada vez más rápidos: todos lo ven.
--   · Al acabar: la explosión del RPG, más grande (ability.ExplosionScale).
--------------------------------------------------------------------------------
local TweenService = game:GetService("TweenService")

local function quickPart(name: string, position: Vector3, size: Vector3, color: Color3): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Shape = Enum.PartType.Ball
	part.Size = size
	part.Position = position
	part.Color = color
	part.Material = Enum.Material.Neon
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Parent = effectsFolder()
	return part
end

local function tweenTo(instance: Instance, seconds: number, goal: { [string]: any })
	TweenService:Create(instance, TweenInfo.new(seconds, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), goal):Play()
end

-- Lo que ven todos mientras carga. Devuelve una función que lo quita.
local function chargeVisuals(character: Model, root: BasePart, ability: any): () -> ()
	local items: { Instance } = {}
	local highlight = Instance.new("Highlight")
	highlight.Name = "SelfDestructGlow"
	highlight.FillColor = Color3.fromRGB(255, 40, 40)
	highlight.OutlineColor = Color3.fromRGB(255, 220, 80)
	highlight.FillTransparency = 0.6
	highlight.OutlineTransparency = 0
	highlight.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
	highlight.Parent = character
	table.insert(items, highlight)
	TweenService:Create(highlight, TweenInfo.new(0.35, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true), { FillTransparency = 0.15 }):Play()
	-- Esfera que crece hasta el radio de la explosión
	local sphere = quickPart("SelfDestructRadius", root.Position, Vector3.one * 2, Color3.fromRGB(255, 60, 40))
	sphere.Transparency = 0.82
	sphere.Material = Enum.Material.ForceField
	table.insert(items, sphere)
	TweenService:Create(sphere, TweenInfo.new(ability.HoldTime, Enum.EasingStyle.Linear), { Size = Vector3.one * ability.Radius * 2 }):Play()
	-- Cuenta atrás encima de la cabeza
	local head = character:FindFirstChild("Head")
	local billboard = Instance.new("BillboardGui")
	billboard.Name = "SelfDestructCountdown"
	billboard.Size = UDim2.fromScale(4, 2)
	billboard.StudsOffset = Vector3.new(0, 3.2, 0)
	billboard.AlwaysOnTop = true
	billboard.LightInfluence = 0
	billboard.Adornee = if head and head:IsA("BasePart") then head else root
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.FontFace = Font.new("rbxasset://fonts/families/LuckiestGuy.json")
	label.TextScaled = true
	label.TextColor3 = Color3.fromRGB(255, 70, 50)
	label.TextStrokeColor3 = Color3.fromRGB(22, 26, 58)
	label.TextStrokeTransparency = 0
	label.Text = tostring(ability.HoldTime)
	label.Parent = billboard
	billboard.Parent = character
	table.insert(items, billboard)
	local finished = false
	task.spawn(function()
		local start = os.clock()
		while not finished do
			local left = ability.HoldTime - (os.clock() - start)
			if left <= 0 then
				break
			end
			label.Text = tostring(math.ceil(left))
			if sphere.Parent then
				sphere.Position = root.Position
			end
			EffectService.Play("SelfDestructBeep", root)
			-- Pitidos cada vez más rápidos
			task.wait(math.clamp(left / ability.HoldTime, 0.15, 1) * 0.6)
		end
	end)
	return function()
		finished = true
		for _, item in items do
			item:Destroy()
		end
	end
end

local function startChannel(player: Player, character: Model, root: BasePart, abilityId: string, ability: any): boolean
	if channels[player] then
		return false
	end
	local token = math.random(1, 1e9)
	channels[player] = { Ability = abilityId, Token = token }
	character:SetAttribute("MovementLocked", true)
	character:SetAttribute("ChannelEnds", now() + ability.HoldTime)
	NoiseService.Emit("SelfDestruct", root.Position, player)
	local clearVisuals = chargeVisuals(character, root, ability)
	task.delay(ability.HoldTime, function()
		clearVisuals()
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
		-- La explosión del RPG más grande, dibujada en cada cliente (ExplosionFxClient)
		local fxEvent = ReplicatedStorage:FindFirstChild("RPG_GlobalFX")
		if fxEvent and fxEvent:IsA("RemoteEvent") then
			fxEvent:FireAllClients("Explosion", position, ability.ExplosionScale or 2)
		end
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
	if not ability or (not handler and not ability.Hold and not ability.Channel) then
		return
	end
	if not table.find(LoadoutService.GetActiveAbilities(player), abilityId) then
		return
	end
	local character, root = getLivingRoot(player)
	if not character or not root or not isReady(player, abilityId, ability.Cooldown) then
		return
	end
	if DamageService.IsStunned(character) or character:GetAttribute("MovementLocked") == true or character:GetAttribute("Frozen") == true then
		return
	end
	local ok: boolean
	if ability.Hold or ability.Channel then
		ok = startChannel(player, character, root, abilityId, ability)
	else
		ok = (handler :: Handler)(player, character, root, ability, argument)
	end
	if ok then
		markUsed(player, abilityId)
		NoiseMeterService.Add(player, "Ability") -- sound-o-meter: toda habilidad hace algo de ruido
	end
end

local function onDash(player: Player, direction: unknown)
	local dash = MovementConfig.Dash
	local character, root = getLivingRoot(player)
	if not dash.Enabled or not character or not root or not isReady(player, "Dash", dash.Cooldown) then
		return
	end
	if DamageService.IsStunned(character) or character:GetAttribute("MovementLocked") == true or character:GetAttribute("Frozen") == true then
		return
	end
	markUsed(player, "Dash")
	markDash(character, direction)
	noise("Dash", root.Position, player)
end

-- Slide: sin ruido; los demás clientes reproducen la animación con SlideStamp
local function onSlide(player: Player)
	local slide = MovementConfig.Slide
	local character, root = getLivingRoot(player)
	if not slide or not slide.Enabled or not character or not root or not isReady(player, "Slide", slide.Cooldown) then
		return
	end
	if DamageService.IsStunned(character) or character:GetAttribute("MovementLocked") == true or character:GetAttribute("Frozen") == true then
		return
	end
	markUsed(player, "Slide")
	NoiseMeterService.Add(player, "Slide") -- sound-o-meter
	local stamp = now()
	character:SetAttribute("SlideStamp", stamp)
	character:SetAttribute("DashStamp", stamp) -- AntiCheatService: ventana de velocidad extra
end

--------------------------------------------------------------------------------
-- Silbido (obligatorio; el manual solo con GameplayConfig.Whistle.Manual)
--------------------------------------------------------------------------------
local whistle = GameplayConfig.Whistle

local function isForcedToWhistle(player: Player): boolean
	local role = player:GetAttribute("Role")
	-- Solo durante la ronda (no mientras cargan el mapa ni en la cinemática final)
	return workspace:GetAttribute("RoundStatus") == "ingame"
		and player:GetAttribute("Status") == "game"
		and player:GetAttribute("InTutorial") ~= true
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
	if not whistle.Enabled or not whistle.Manual then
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

-- Al terminar la ronda: fuera minas, cuerdas y cargas pendientes, y los cooldowns a cero
-- (el cliente también los reinicia al empezar la siguiente partida)
function AbilityService.ResetRound()
	table.clear(lastUse)
	for player, list in mines do
		for _, mine in table.clone(list) do
			removeMine(player, mine)
		end
	end
	table.clear(mines)
	table.clear(mineData)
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

	-- Parry acertado: la habilidad se recarga casi entera y los dos se enteran
	local parry = AbilitiesConfig.Abilities.Parry
	DamageService.Parried.Event:Connect(function(defender: Player?, attacker: Player?)
		if defender then
			markUsed(defender, "Parry", parry.Cooldown - (parry.SuccessCooldown or parry.Cooldown))
			DataService.Notify(defender, "Toast", { Text = "PARRY! The attacker is stunned", Icon = "IconShield" })
		end
		if attacker then
			DataService.Notify(attacker, "Toast", { Text = "You got parried!", Icon = "IconWarning" })
		end
	end)

	AbilityRemote.OnServerEvent:Connect(function(player: Player, action: unknown, abilityId: unknown, argument: unknown)
		if action == "Use" then
			onUse(player, abilityId, argument)
		elseif action == "Cancel" then
			cancelChannel(player, abilityId)
		elseif action == "Dash" then
			onDash(player, abilityId)
		elseif action == "Slide" then
			onSlide(player)
		elseif action == "Whistle" then
			onWhistle(player)
		end
	end)

	local accumulator = 0
	local mineAccumulator = 0
	RunService.Heartbeat:Connect(function(dt: number)
		accumulator += dt
		if accumulator >= FORCED_CHECK_INTERVAL then
			accumulator = 0
			updateForcedWhistles()
		end
		mineAccumulator += dt
		if mineAccumulator >= MINE_CHECK_INTERVAL then
			mineAccumulator = 0
			updateMines()
		end
	end)

	Players.PlayerRemoving:Connect(function(player)
		lastUse[player] = nil
		channels[player] = nil
		local list = mines[player]
		if list then
			for _, mine in list do
				mineData[mine] = nil
				mine:Destroy()
			end
			mines[player] = nil
		end
	end)
end

return AbilityService
