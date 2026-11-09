--!strict
--[[
	TutorialService
	Tipo: ModuleScript (servidor)
	Ruta: ServerScriptService > Server > Modules > TutorialService

	Tutorial para jugadores nuevos en una zona aislada de este mismo place
	(ServerStorage > Tutorial; se pone en Workspace mientras alguien lo hace). Los pasos
	están en TutorialConfig y se comprueban aquí (anillos, dash, silbido, golpe al muñeco,
	monedas), así que no se pueden saltar desde el cliente.

	Mientras lo haces: atributo "InTutorial" = true y estado "game" como superviviente (para
	poder usar el dash, las habilidades de TutorialConfig, el silbido y el arma). No cuentas
	para las rondas ni las votaciones. Si te caes, vuelves al último anillo.

	TutorialRemote (RemoteFunction) -> (ok, motivo?)
	  ("Start")    empieza (desde el lobby; también para repetirlo)
	  ("Decline")  "no, gracias" a la pregunta del primer día
	  ("Skip")     lo deja a medias (sin premio)
	El cliente recibe DataRemote ("Tutorial", { Step, Total, Completed?, Coins?, Done? }).
	Premio al terminar: RewardService.CompleteTutorial (RewardsConfig.Tutorial, una vez).
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local CollectionService = game:GetService("CollectionService")
local PathfindingService = game:GetService("PathfindingService")
local ServerStorage = game:GetService("ServerStorage")
local SettingsFolder = ReplicatedStorage:WaitForChild("Settings")

assert(RunService:IsServer(), "TutorialService solo funciona en el servidor")

local TutorialConfig = require(SettingsFolder:WaitForChild("TutorialConfig"))
local PlayerManager = require(script.Parent:WaitForChild("PlayerManager"))
local WeaponService = require(script.Parent:WaitForChild("WeaponService"))
local LoadoutService = require(script.Parent:WaitForChild("LoadoutService"))
local DamageService = require(script.Parent:WaitForChild("DamageService"))
local DataService = require(script.Parent:WaitForChild("DataService"))
local RewardService = require(script.Parent:WaitForChild("RewardService"))
local AntiCheatService = require(script.Parent:WaitForChild("AntiCheatService"))
local Remotes = ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Remotes")
local TutorialRemote = Remotes:WaitForChild("TutorialRemote") :: RemoteFunction
local AbilityRemote = Remotes:WaitForChild("AbilityRemote") :: RemoteEvent

type Session = {
	Step: number,
	Coins: { [string]: boolean },
	Checkpoint: CFrame,
	Previous: string, -- estado antes de empezar ("lobby" o "noplay")
	Connections: { RBXScriptConnection },
}

local STEPS = TutorialConfig.Steps
local FALL_CHECK = 0.3
local RELEASE_DELAY = 5 -- s sin nadie en el tutorial hasta quitar la zona

local TutorialService = {}
local started = false
local sessions: { [Player]: Session } = {}
local zone: Model? = nil
local zoneOrigin = Vector3.zero
local zoneConnections: { RBXScriptConnection } = {}
local releaseToken = 0

-- El Ciego de muestra patrulla entre BlindPatrolA y BlindPatrolB. En el paso "Blind", si
-- te acercas haciendo ruido (esprintando, con un dash o silbando) te oye: vuelves al
-- último punto de control y aprendes a ir sigiloso
local blindDummy: Model? = nil
local patrolA: Vector3? = nil
local patrolB: Vector3? = nil
local HEAR_RADIUS = 13 -- studs: esprintando o con un dash tan cerca, te oye
local WHISTLE_RADIUS = 22 -- studs: silbando tan cerca, te oye
local NOISY_SPEED = 20 -- studs/s: más que correr normal (16) = esprintando
local lastCaught: { [Player]: number } = {}
-- Estado de la IA de los muñecos (ver stepBlind / stepTraining)
local blindState = "Patrol"
local blindGoal = 2
local blindNoise: Vector3? = nil
local trainingDummy: Model? = nil
local dummyHome: CFrame? = nil


local function notify(player: Player, payload: { [string]: any })
	DataService.Notify(player, "Tutorial", payload)
end

local function rootOf(player: Player): BasePart?
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root else nil
end

local function currentStep(session: Session): TutorialConfig.Step?
	return STEPS[session.Step]
end

local function coinTotal(): number
	local total = 0
	if zone then
		for _, descendant in zone:GetDescendants() do
			if descendant:GetAttribute("TutorialCoin") == true then
				total += 1
			end
		end
	end
	return total
end

local function countCoins(session: Session): number
	local count = 0
	for _ in session.Coins do
		count += 1
	end
	return count
end

--------------------------------------------------------------------------------
-- Muñecos (el ciego de muestra y el de práctica)
--------------------------------------------------------------------------------
local DUMMY_GRAY = Color3.fromRGB(163, 162, 165)

-- Muñeco gris R6 animado como un jugador (etiqueta AnimatedNPC, ver AnimationController)
local function makeDummy(name: string, at: CFrame, color: Color3?, mobile: boolean?): Model?
	local ok, result = pcall(function()
		return Players:CreateHumanoidModelFromDescription(Instance.new("HumanoidDescription"), Enum.HumanoidRigType.R6)
	end)
	if not ok or not result then
		warn("[TutorialService] No se pudo crear el muñeco: " .. tostring(result))
		return nil
	end
	local dummy = result :: Model
	dummy.Name = name
	local humanoid = dummy:FindFirstChildOfClass("Humanoid")
	if humanoid then
		humanoid.DisplayName = name
		-- Nunca muere: se le puede pegar todo lo que quieras
		humanoid.MaxHealth = 1e6
		humanoid.Health = 1e6
		humanoid.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
		-- Sin el nombre de Roblox encima: NameTagClient le pone la etiqueta del juego
		humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	end
	for _, descendant in dummy:GetDescendants() do
		if descendant:IsA("BasePart") and descendant.Name ~= "HumanoidRootPart" then
			descendant.Color = color or DUMMY_GRAY
		elseif descendant:IsA("LuaSourceContainer") or descendant:IsA("Clothing") or descendant:IsA("Decal") and descendant.Name == "face" then
			descendant:Destroy()
		end
	end
	dummy:PivotTo(at)
	local root = dummy:FindFirstChild("HumanoidRootPart")
	if root and root:IsA("BasePart") then
		root.Anchored = not mobile
	end
	CollectionService:AddTag(dummy, "AnimatedNPC")
	return dummy
end

local function addBlindfold(dummy: Model)
	local head = dummy:FindFirstChild("Head")
	if not head or not head:IsA("BasePart") then
		return
	end
	local band = Instance.new("Part")
	band.Name = "Blindfold"
	band.Size = Vector3.new(2.15, 0.45, 1.25)
	band.Color = Color3.fromRGB(230, 40, 50)
	band.Material = Enum.Material.SmoothPlastic
	band.CanCollide = false
	band.Massless = true
	band.CFrame = head.CFrame * CFrame.new(0, 0.15, 0)
	local weld = Instance.new("WeldConstraint")
	weld.Part0 = head
	weld.Part1 = band
	weld.Parent = band
	band.Parent = dummy
end

--------------------------------------------------------------------------------
-- Zona
--------------------------------------------------------------------------------
local advance: (player: Player, session: Session, fromId: string) -> ()

local function playerFromHit(hit: BasePart): Player?
	local model = hit:FindFirstAncestorOfClass("Model")
	return if model then Players:GetPlayerFromCharacter(model) else nil
end

local function getZone(): Model?
	if zone and zone.Parent then
		return zone
	end
	local template = ServerStorage:FindFirstChild("Tutorial")
	if not template or not template:IsA("Model") then
		warn("[TutorialService] Falta ServerStorage > Tutorial (la zona del tutorial).")
		return nil
	end
	local copy = template:Clone()
	local origin = copy:GetAttribute("Origin")
	zoneOrigin = if typeof(origin) == "Vector3" then origin else copy:GetPivot().Position
	copy.Parent = workspace
	zone = copy
	for _, descendant in copy:GetDescendants() do
		if not descendant:IsA("BasePart") then
			continue
		end
		local part = descendant
		local stepId = part:GetAttribute("Step")
		if type(stepId) == "string" then
			table.insert(zoneConnections, part.Touched:Connect(function(hit)
				local player = playerFromHit(hit)
				local session = player and sessions[player]
				local step = session and currentStep(session)
				if player and session and step and step.Kind == "Ring" and step.Id == stepId then
					advance(player, session, stepId)
				end
			end))
		elseif part:GetAttribute("TutorialCoin") == true then
			table.insert(zoneConnections, part.Touched:Connect(function(hit)
				local player = playerFromHit(hit)
				local session = player and sessions[player]
				if not player or not session or session.Coins[part.Name] then
					return
				end
				session.Coins[part.Name] = true
				notify(player, { Step = session.Step, Total = #STEPS, Coins = countCoins(session), CoinTotal = coinTotal(), Coin = part.Name })
				local step = currentStep(session)
				if step and step.Kind == "Coins" and countCoins(session) >= coinTotal() then
					advance(player, session, step.Id)
				end
			end))
		end
		local spawnKind = part:GetAttribute("Spawn")
		if spawnKind == "BlindDummy" then
			local dummy = makeDummy("The Blind", part.CFrame * CFrame.Angles(0, math.rad(-90), 0), nil, true)
			if dummy then
				dummy.Parent = copy
				blindDummy = dummy
				dummy:SetAttribute("TagName", "The Blind")
				dummy:SetAttribute("TagLabel", "BLIND · CAN'T SEE, CAN HEAR")
				dummy:SetAttribute("TagColor", Color3.fromRGB(255, 90, 90))
				blindState, blindGoal, blindNoise = "Patrol", 2, nil
				local blindRoot = dummy:FindFirstChild("HumanoidRootPart")
				if blindRoot and blindRoot:IsA("BasePart") then
					blindRoot:SetNetworkOwner(nil)
				end
			end
		elseif spawnKind == "TrainingDummy" then
			local dummy = makeDummy("Training Dummy", part.CFrame * CFrame.Angles(0, math.rad(-90), 0))
			if dummy then
				dummy:SetAttribute("WeaponTarget", true)
				dummy.Parent = copy
				trainingDummy = dummy
				dummy:SetAttribute("TagName", "Training Dummy")
				dummy:SetAttribute("TagLabel", "HIT ME!")
				dummy:SetAttribute("TagColor", Color3.fromRGB(255, 200, 60))
				dummyHome = dummy:GetPivot()
			end
		end
	end
	local a = copy:FindFirstChild("BlindPatrolA")
	local b = copy:FindFirstChild("BlindPatrolB")
	patrolA = if a and a:IsA("BasePart") then a.Position else nil
	patrolB = if b and b:IsA("BasePart") then b.Position else nil
	return copy
end

local function releaseZoneLater()
	releaseToken += 1
	local token = releaseToken
	task.delay(RELEASE_DELAY, function()
		if token ~= releaseToken or next(sessions) ~= nil then
			return
		end
		for _, connection in zoneConnections do
			connection:Disconnect()
		end
		table.clear(zoneConnections)
		if zone then
			zone:Destroy()
			zone = nil
		end
		blindDummy = nil
		trainingDummy = nil
	end)
end

local function startCFrame(): CFrame
	local start = zone and zone:FindFirstChild("Start")
	local position = if start and start:IsA("BasePart") then start.Position else zoneOrigin
	-- Mirando hacia el primer anillo
	local first = zone and zone:FindFirstChild("Ring_" .. STEPS[1].Id)
	local target = if first and first:IsA("BasePart") then first.Position else position + Vector3.new(10, 0, 0)
	return CFrame.lookAt(position + Vector3.new(0, 3, 0), Vector3.new(target.X, position.Y + 3, target.Z))
end

-- IA del Ciego de muestra: patrulla andando entre A y B, se para a escuchar en cada
-- extremo y, si oye algo cerca (aunque no sea su paso), se gira y va a investigar
local BLIND_WALK = 7 -- studs/s patrullando
local BLIND_CHASE = 11 -- studs/s yendo a investigar un ruido
blindState = "Patrol" -- Patrol | Listen | Investigate
blindGoal = 2 -- 1 = A, 2 = B
local blindTimer = 0
blindNoise = nil
local path = PathfindingService:CreatePath({ AgentRadius = 2, AgentHeight = 5, AgentCanJump = true })
local waypoints: { PathWaypoint } = {}
local waypointIndex = 2
local repath = 0
local caughtHook: (Player, any) -> () = function() end -- se asigna tras definir caught

-- Muñeco de práctica: mira al jugador más cercano y se aparta a los lados (esquiva)
trainingDummy = nil
dummyHome = nil
local dodgeClock = 0
local function stepTraining(dt: number)
	local dummy = trainingDummy
	if not dummy or not dummy.Parent or not dummyHome then
		return
	end
	dodgeClock += dt
	local home = dummyHome :: CFrame
	local nearest, best = nil, 40
	for player in sessions do
		local other = rootOf(player)
		if other and (other.Position - home.Position).Magnitude < best then
			nearest, best = other, (other.Position - home.Position).Magnitude
		end
	end
	local offset = home.RightVector * math.sin(dodgeClock * 1.6) * 3.5
	local position = home.Position + offset
	local look = if nearest then Vector3.new(nearest.Position.X, position.Y, nearest.Position.Z) else position + home.LookVector
	dummy:PivotTo(CFrame.lookAt(position, look))
end

local function blindHeard(position: Vector3)
	blindNoise = position
	blindState = "Investigate"
	blindTimer = 3
end

local function stepBlind(dt: number)
	local dummy = blindDummy
	if not dummy or not dummy.Parent or not patrolA or not patrolB then
		return
	end
	local humanoid = dummy:FindFirstChildOfClass("Humanoid")
	local root = dummy:FindFirstChild("HumanoidRootPart")
	if not humanoid or not root or not root:IsA("BasePart") then
		return
	end
	blindTimer -= dt
	if blindState == "Investigate" and blindNoise then
		humanoid.WalkSpeed = BLIND_CHASE
		-- Camino real (rodea rocas y desniveles); se recalcula cada medio segundo
		repath -= dt
		if repath <= 0 then
			repath = 0.5
			local ok = pcall(function()
				path:ComputeAsync(root.Position, blindNoise :: Vector3)
			end)
			waypoints = if ok and path.Status == Enum.PathStatus.Success then path:GetWaypoints() else {}
			waypointIndex = 2
		end
		local nextPoint = waypoints[waypointIndex]
		if nextPoint then
			humanoid:MoveTo(nextPoint.Position)
			if nextPoint.Action == Enum.PathWaypointAction.Jump then
				humanoid.Jump = true
			end
			if (nextPoint.Position - root.Position).Magnitude < 3 then
				waypointIndex += 1
			end
		else
			humanoid:MoveTo(blindNoise)
		end
		-- Si alcanza a alguien que esté en su paso, lo atrapa
		for player, session in sessions do
			local other = rootOf(player)
			local current = currentStep(session)
			if other and current and current.Id == "Blind" and (other.Position - root.Position).Magnitude < 4 then
				caughtHook(player, session)
			end
		end
		local flat = Vector3.new(blindNoise.X - root.Position.X, 0, blindNoise.Z - root.Position.Z)
		if blindTimer <= 0 or flat.Magnitude < 3 then
			blindState = "Listen"
			blindTimer = 1.5
			blindNoise = nil
		end
	elseif blindState == "Listen" then
		humanoid:MoveTo(root.Position)
		-- Gira la cabeza (el cuerpo) a un lado y a otro mientras escucha
		root.CFrame *= CFrame.Angles(0, math.sin(blindTimer * 4) * dt * 1.5, 0)
		if blindTimer <= 0 then
			blindState = "Patrol"
		end
	else
		humanoid.WalkSpeed = BLIND_WALK
		local goal = if blindGoal == 1 then patrolA :: Vector3 else patrolB :: Vector3
		humanoid:MoveTo(goal)
		local flat = Vector3.new(goal.X - root.Position.X, 0, goal.Z - root.Position.Z)
		if flat.Magnitude < 2.5 then
			blindGoal = if blindGoal == 1 then 2 else 1
			blindState = "Listen"
			blindTimer = 2
		end
	end
end

-- El Ciego te oyó: de vuelta al último punto de control
local function caught(player: Player, session: Session, reason: string)
	local now = os.clock()
	if now - (lastCaught[player] or 0) < 2 then
		return
	end
	lastCaught[player] = now
	if blindDummy then
		blindDummy:SetAttribute("AlertAt", workspace:GetServerTimeNow())
	end
	local heardAt = rootOf(player)
	if heardAt then
		blindHeard(heardAt.Position)
	end
	task.delay(0.6, function()
		if sessions[player] == session then
			PlayerManager:MoveCharacter(player, session.Checkpoint + Vector3.new(0, 3, 0))
		end
	end)
	notify(player, { Step = session.Step, Total = #STEPS, Caught = reason })
end

caughtHook = function(player: Player, session: any)
	caught(player, session, "Touch")
end

local function nearBlind(player: Player, radius: number): boolean
	local root = rootOf(player)
	local dummyRoot = blindDummy and blindDummy:FindFirstChild("HumanoidRootPart")
	if not root or not dummyRoot or not dummyRoot:IsA("BasePart") then
		return false
	end
	return (root.Position - dummyRoot.Position).Magnitude <= radius
end

--------------------------------------------------------------------------------
-- Sesiones
--------------------------------------------------------------------------------
local function lobbyCFrame(): CFrame?
	local spawns = workspace:FindFirstChild("RoundSpawns")
	local lobbySpawn = spawns and spawns:FindFirstChild("LobbySpawn")
	return if lobbySpawn and lobbySpawn:IsA("BasePart") then lobbySpawn.CFrame * CFrame.new(0, 3, 0) else nil
end

local function finish(player: Player, completed: boolean, teleport: boolean)
	local session = sessions[player]
	if not session then
		return
	end
	sessions[player] = nil
	for _, connection in session.Connections do
		connection:Disconnect()
	end
	player:SetAttribute("InTutorial", nil)
	if player.Parent == Players then
		WeaponService.StripAll(player)
		PlayerManager:UpdateState(player, {
			status = if session.Previous == "noplay" then "noplay" else "lobby",
			role = "na",
			playing = false,
			alive = true,
		})
		local destination = lobbyCFrame()
		if teleport and destination then
			PlayerManager:MoveCharacter(player, destination)
		end
		if completed then
			RewardService.CompleteTutorial(player)
		end
		notify(player, { Done = true, Completed = completed })
	end
	releaseZoneLater()
end

advance = function(player: Player, session: Session, fromId: string)
	local step = currentStep(session)
	if not step or step.Id ~= fromId then
		return
	end
	local root = rootOf(player)
	if root then
		session.Checkpoint = root.CFrame
	end
	session.Step += 1
	local nextStep = currentStep(session)
	if not nextStep then
		finish(player, true, true)
		return
	end
	if nextStep.Kind == "Hit" then
		WeaponService.StripAll(player)
		WeaponService.Give(player, LoadoutService.GetWeapon(player), LoadoutService.GetSkin(player))
	elseif nextStep.Kind == "Coins" and countCoins(session) >= coinTotal() then
		-- Las recogió antes de llegar a este paso
		task.defer(advance, player, session, nextStep.Id)
	end
	notify(player, { Step = session.Step, Total = #STEPS, Completed = fromId, Coins = countCoins(session), CoinTotal = coinTotal() })
end

function TutorialService.IsActive(player: Player): boolean
	return sessions[player] ~= nil
end

function TutorialService.Begin(player: Player): (boolean, string?)
	if sessions[player] then
		return false, "You're already in the tutorial"
	end
	local status = player:GetAttribute("Status")
	if player:GetAttribute("InMenu") ~= false or (status ~= "lobby" and status ~= "noplay") then
		return false, "You can only start the tutorial from the lobby"
	end
	local root = rootOf(player)
	if not root then
		return false, "Wait until you spawn"
	end
	if not getZone() then
		return false, "The tutorial isn't available right now"
	end
	releaseToken += 1
	local session: Session = {
		Step = 1,
		Coins = {},
		Checkpoint = startCFrame(),
		Previous = status :: string,
		Connections = {},
	}
	sessions[player] = session
	player:SetAttribute("InTutorial", true)
	WeaponService.StripAll(player)
	PlayerManager:UpdateState(player, { status = "game", role = "survivor", alive = true, playing = false })
	PlayerManager:MoveCharacter(player, session.Checkpoint)
	-- Si el personaje desaparece (murió o se cayó al vacío), el tutorial se acaba
	local character = player.Character
	if character then
		table.insert(session.Connections, character.AncestryChanged:Connect(function()
			if not character:IsDescendantOf(workspace) then
				finish(player, false, false)
			end
		end))
		local humanoid = character:FindFirstChildOfClass("Humanoid")
		if humanoid then
			table.insert(session.Connections, humanoid.Died:Connect(function()
				finish(player, false, false)
			end))
		end
	end
	notify(player, { Step = 1, Total = #STEPS, Started = true, Coins = 0, CoinTotal = coinTotal() })
	return true, nil
end

function TutorialService.Start()
	if started then
		return
	end
	started = true

	TutorialRemote.OnServerInvoke = function(player: Player, action: unknown): (boolean, string?)
		if not AntiCheatService.Throttle(player, "TutorialRemote") then
			return false, "Slow down"
		end
		if not DataService.IsLoaded(player) then
			return false, "Your data is still loading"
		end
		if action == "Start" then
			return TutorialService.Begin(player)
		elseif action == "Decline" then
			RewardService.DeclineTutorial(player)
			return true, nil
		elseif action == "Skip" then
			if not sessions[player] then
				return false, "You're not in the tutorial"
			end
			RewardService.DeclineTutorial(player)
			finish(player, false, true)
			return true, nil
		end
		return false, "Unknown action"
	end

	-- Dash y slide: se mira lo que manda el cliente (AbilityService ya lo valida aparte)
	AbilityRemote.OnServerEvent:Connect(function(player: Player, action: unknown)
		local session = sessions[player]
		local step = session and currentStep(session)
		if not session or not step then
			return
		end
		if (action == "Dash" and step.Kind == "Dash") or (action == "Slide" and step.Kind == "Slide") then
			advance(player, session, step.Id)
		elseif step.Id == "Blind" then
			if action == "Whistle" and nearBlind(player, WHISTLE_RADIUS) then
				caught(player, session, "Whistle")
			elseif action == "Dash" and nearBlind(player, HEAR_RADIUS) then
				caught(player, session, "Dash")
			end
		end
	end)

	-- Golpe al muñeco de práctica (no es un jugador: targetPlayer = nil)
	DamageService.Hit.Event:Connect(function(attacker: Player?, targetPlayer: Player?, _info: any, result: string)
		local session = attacker and sessions[attacker]
		local step = session and currentStep(session)
		if attacker and session and step and step.Kind == "Hit" and targetPlayer == nil and result == "damage" then
			advance(attacker, session, step.Id)
		end
	end)

	-- Caídas: de vuelta al último anillo. Y la ronda del Ciego de muestra
	local elapsed = 0
	RunService.Heartbeat:Connect(function(dt: number)
		stepBlind(dt)
		stepTraining(dt)
		elapsed += dt
		if elapsed < FALL_CHECK then
			return
		end
		elapsed = 0
		for player, session in sessions do
			local root = rootOf(player)
			if root and root.Position.Y < zoneOrigin.Y - TutorialConfig.FallMargin then
				PlayerManager:MoveCharacter(player, session.Checkpoint + Vector3.new(0, 3, 0))
			end
			-- Esprintando cerca del Ciego en su paso: te oye
			local step = currentStep(session)
			if root and step and step.Id ~= "Blind" and nearBlind(player, HEAR_RADIUS * 1.5) and root.AssemblyLinearVelocity.Magnitude > NOISY_SPEED then
				blindHeard(root.Position)
			end
			if root and step and step.Id == "Blind" and nearBlind(player, HEAR_RADIUS) then
				local velocity = root.AssemblyLinearVelocity
				if Vector3.new(velocity.X, 0, velocity.Z).Magnitude > NOISY_SPEED then
					caught(player, session, "Sprint")
				end
			end
		end
	end)

	Players.PlayerRemoving:Connect(function(player: Player)
		local session = sessions[player]
		if session then
			for _, connection in session.Connections do
				connection:Disconnect()
			end
			sessions[player] = nil
			releaseZoneLater()
		end
		lastCaught[player] = nil
	end)
end

return TutorialService
