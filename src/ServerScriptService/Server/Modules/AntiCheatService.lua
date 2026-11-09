--!strict
--[[
	AntiCheatService
	Tipo: ModuleScript (servidor)
	Ruta: ServerScriptService > Server > Modules > AntiCheatService

	Detecta las trampas más comunes sin fiarse del cliente (ajustes y explicación en
	Settings > AntiCheatConfig). Sustituye al antiguo script MovementSanity.

	Qué se comprueba y por qué funciona aunque el cliente esté manipulado:
	  · El cliente es dueño de la física de su personaje, así que un exploit puede moverlo
	    como quiera; pero esa posición llega al servidor. Se mide:
	      - velocidad horizontal (speed hack) frente a la máxima permitida (MovementConfig
	        + multiplicadores del servidor como el del ciego o Adrenalina);
	      - saltos de posición en un instante (teletransporte);
	      - tiempo en el aire sin caer (vuelo) y velocidad de subida (súper salto);
	      - si entre dos posiciones hay una pared anclada (atravesar paredes).
	    Al detectarlo te devuelve a tu última posición válida y suma puntos.
	  · RemoteEvents: cuántas veces por segundo los dispara cada jugador (spam / flood).
	  · RemoteFunctions: AntiCheatService.Throttle(player, nombre) en sus manejadores.
	  · El daño, los cooldowns, las monedas y las compras ya los decide el servidor
	    (WeaponModule, AbilityService, CoinService, ShopService), así que no se pueden
	    falsear desde el cliente.
	No se detectan (es imposible desde el servidor): cambios solo visuales del cliente,
	como quitarse la oscuridad del ciego.

	Puntos: cada infracción suma; se perdonan con el tiempo. Con Score.Kick se expulsa.
	Las ventanas en las que el servidor mueve al jugador (atributos DashStamp,
	TeleportedAt y MovementGraceUntil del personaje, ragdoll, congelado) no cuentan.

	  AntiCheatService.Start()
	  AntiCheatService.Throttle(player, key) -> boolean   false = demasiadas llamadas
	  AntiCheatService.Flag(player, puntos, motivo, detalle?)
	  AntiCheatService.GetScore(player)

	Para los admins (AdminService / comandos de Cmdr):
	  AntiCheatService.Flagged                     (player, puntos, motivo, detalle, total)
	  AntiCheatService.ResetScore(player)
	  AntiCheatService.SetExempt(player, sí/no)    exención solo durante esta sesión
	  AntiCheatService.IsExempt(player)
	  AntiCheatService.GetLog(cuántos?)            últimos avisos { Time, Name, UserId, ... }
	  AntiCheatService.Ban(userId, horas?, motivo, autor?)   horas nil/0 = permanente
	  AntiCheatService.Unban(userId)
	    Usan la API de baneos de Roblox (Players:BanAsync): se guardan solos, sirven en
	    todos los servidores y no funcionan en Studio sin publicar.
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local DataStoreService = game:GetService("DataStoreService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SettingsFolder = ReplicatedStorage:WaitForChild("Settings")

assert(RunService:IsServer(), "AntiCheatService solo funciona en el servidor")

local Config = require(SettingsFolder:WaitForChild("AntiCheatConfig")) :: any
local MovementConfig = require(SettingsFolder:WaitForChild("MovementConfig")) :: any

type MoveRecord = {
	Character: Model,
	Position: Vector3,
	SafeCFrame: CFrame,
	GroundCFrame: CFrame,
	SpeedStrikes: number,
	AirTime: number,
	NoclipStrikes: number,
}

local AntiCheatService = {}

local scores: { [Player]: number } = {}
local records: { [Player]: MoveRecord } = {}
local remoteCounts: { [Player]: { [string]: number } } = {}
local throttleCounts: { [Player]: { [string]: number } } = {}
local kicked: { [Player]: boolean } = {}
local started = false
local banStore: DataStore? = nil
local runtimeExempt: { [Player]: boolean } = {}
local flagLog: { { [string]: any } } = {}
local LOG_SIZE = 200
local flaggedEvent = Instance.new("BindableEvent")
AntiCheatService.Flagged = flaggedEvent.Event

local function log(message: string)
	if Config.Log then
		warn("[AntiCheat] " .. message)
	end
end

local function isExempt(player: Player): boolean
	return runtimeExempt[player] == true or table.find(Config.Exempt, player.UserId) ~= nil
end

local function now(): number
	return workspace:GetServerTimeNow()
end

--------------------------------------------------------------------------------
-- Puntos, expulsión y ban temporal
--------------------------------------------------------------------------------
local function recordKick(player: Player)
	local ban = Config.Ban
	if not ban.Enabled or not banStore then
		return
	end
	local store = banStore :: DataStore
	pcall(function()
		store:UpdateAsync(tostring(player.UserId), function(data: any)
			local entry = if type(data) == "table" then data else { Kicks = {} }
			local kicks = {}
			local limit = os.time() - ban.WindowHours * 3600
			for _, stamp in entry.Kicks or {} do
				if stamp > limit then
					table.insert(kicks, stamp)
				end
			end
			table.insert(kicks, os.time())
			entry.Kicks = kicks
			if #kicks >= ban.KicksToBan then
				entry.BannedUntil = os.time() + ban.BanHours * 3600
				entry.Kicks = {}
			end
			return entry
		end)
	end)
end

local function kick(player: Player, reason: string)
	if kicked[player] then
		return
	end
	if RunService:IsStudio() and not Config.KickInStudio then
		log(("(Studio: no se expulsa) %s llegó a %d puntos por %s"):format(player.Name, math.floor(scores[player] or 0), reason))
		scores[player] = 0
		return
	end
	kicked[player] = true
	log(("%s expulsado (%s, %d puntos)"):format(player.Name, reason, math.floor(scores[player] or 0)))
	task.spawn(recordKick, player)
	player:Kick(Config.KickMessage)
end

function AntiCheatService.Flag(player: Player, points: number, reason: string, detail: string?)
	if not Config.Enabled or isExempt(player) then
		return
	end
	local score = (scores[player] or 0) + points
	scores[player] = score
	log(("%s +%d (%s)%s → %d"):format(player.Name, points, reason, if detail then " " .. detail else "", math.floor(score)))
	table.insert(flagLog, {
		Time = os.time(),
		Name = player.Name,
		UserId = player.UserId,
		Points = points,
		Reason = reason,
		Detail = detail,
		Score = math.floor(score),
	})
	if #flagLog > LOG_SIZE then
		table.remove(flagLog, 1)
	end
	flaggedEvent:Fire(player, points, reason, detail, score)
	if score >= Config.Score.Kick then
		kick(player, reason)
	end
end

function AntiCheatService.GetScore(player: Player): number
	return scores[player] or 0
end

function AntiCheatService.ResetScore(player: Player)
	scores[player] = 0
	local record = records[player]
	if record then
		record.SpeedStrikes = 0
		record.NoclipStrikes = 0
		record.AirTime = 0
	end
end

function AntiCheatService.SetExempt(player: Player, exempt: boolean)
	runtimeExempt[player] = if exempt then true else nil
	if exempt then
		AntiCheatService.ResetScore(player)
	end
end

function AntiCheatService.IsExempt(player: Player): boolean
	return isExempt(player)
end

-- Últimos avisos, del más nuevo al más viejo
function AntiCheatService.GetLog(count: number?): { { [string]: any } }
	local result = {}
	for index = #flagLog, math.max(1, #flagLog - (count or 20) + 1), -1 do
		table.insert(result, flagLog[index])
	end
	return result
end

function AntiCheatService.Ban(userId: number, hours: number?, reason: string, by: string?): (boolean, string?)
	local ok, err = pcall(function()
		Players:BanAsync({
			UserIds = { userId },
			ApplyToUniverse = true,
			Duration = if hours and hours > 0 then math.floor(hours * 3600) else -1,
			DisplayReason = reason,
			PrivateReason = ("%s (por %s)"):format(reason, by or "AntiCheat"),
			ExcludeAltAccounts = false,
		})
	end)
	if ok then
		log(("UserId %d baneado %s: %s"):format(userId, if hours and hours > 0 then ("%gh"):format(hours) else "para siempre", reason))
	end
	return ok, if ok then nil else tostring(err)
end

function AntiCheatService.Unban(userId: number): (boolean, string?)
	local ok, err = pcall(function()
		Players:UnbanAsync({ UserIds = { userId }, ApplyToUniverse = true })
	end)
	return ok, if ok then nil else tostring(err)
end

-- Límite de llamadas por segundo a un RemoteFunction. false = no atender esta llamada.
function AntiCheatService.Throttle(player: Player, key: string): boolean
	local limit = Config.Throttle[key]
	if not limit or not Config.Enabled or not started or isExempt(player) then
		return true
	end
	local counts = throttleCounts[player] or {}
	throttleCounts[player] = counts
	counts[key] = (counts[key] or 0) + 1
	if counts[key] > limit then
		if counts[key] == limit + 1 then
			AntiCheatService.Flag(player, Config.Throttle.Points, "Throttle", key)
		end
		return false
	end
	return true
end

--------------------------------------------------------------------------------
-- Movimiento
--------------------------------------------------------------------------------
local function maxAllowedSpeed(character: Model): number
	local movement = MovementConfig.Movement
	local base = math.max(movement.WalkSpeed, movement.RunSpeed, if movement.SprintEnabled ~= false then movement.SprintSpeed else 0, movement.SwimSpeed or 0)
	local multiplier = 1
	for _, attribute in MovementConfig.SpeedAttributes or { "MovementSpeedMultiplier" } do
		local value = character:GetAttribute(attribute)
		if type(value) == "number" and value > 1 then
			multiplier *= value
		end
	end
	return base * multiplier * Config.Movement.SpeedTolerance + Config.Movement.SpeedSlack
end

-- El servidor movió al jugador hace poco (dash, empujón, teletransporte)
local function inGrace(character: Model): boolean
	local t = now()
	local dash = character:GetAttribute("DashStamp")
	if type(dash) == "number" and t - dash < Config.Movement.DashGrace then
		return true
	end
	local graceUntil = character:GetAttribute("MovementGraceUntil")
	if type(graceUntil) == "number" and t < graceUntil then
		return true
	end
	local teleported = character:GetAttribute("TeleportedAt")
	return type(teleported) == "number" and t - teleported < Config.Movement.TeleportGrace
end

local function inWater(root: BasePart): boolean
	local ok, materials = pcall(function()
		local region = Region3.new(root.Position - Vector3.new(2, 3, 2), root.Position + Vector3.new(2, 1, 2)):ExpandToGrid(4)
		return workspace.Terrain:ReadVoxels(region, 4)
	end)
	if not ok or not materials then
		return false
	end
	for _, plane in materials do
		for _, row in plane do
			for _, material in row do
				if material == Enum.Material.Water then
					return true
				end
			end
		end
	end
	return false
end

local wallParams = RaycastParams.new()
wallParams.FilterType = Enum.RaycastFilterType.Exclude
wallParams.RespectCanCollide = true
wallParams.IgnoreWater = true

local function wallBetween(from: Vector3, to: Vector3): BasePart?
	local exclude: { Instance } = {}
	for _, other in Players:GetPlayers() do
		if other.Character then
			table.insert(exclude, other.Character)
		end
	end
	wallParams.FilterDescendantsInstances = exclude
	local direction = to - from
	if direction.Magnitude < 1 then
		return nil
	end
	local hit = workspace:Raycast(from, direction, wallParams)
	if not hit or not hit.Instance:IsA("BasePart") then
		return nil
	end
	local part = hit.Instance :: BasePart
	-- Solo paredes ancladas de verdad, y no rozando los extremos (esquinas, lag)
	if not part.Anchored or (hit.Position - from).Magnitude < 1.5 or (hit.Position - to).Magnitude < 1.5 then
		return nil
	end
	return part
end

local function correct(root: BasePart, cframe: CFrame)
	root.AssemblyLinearVelocity = Vector3.zero
	root.CFrame = cframe
end

local function checkMovement(player: Player, elapsed: number)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not character or not humanoid or not root or not root:IsA("BasePart") then
		records[player] = nil
		return
	end
	-- Fuera de control del jugador: muerto, sentado, anclado (congelado), ragdoll o física del servidor
	local owner: Player? = nil
	pcall(function()
		owner = root:GetNetworkOwner()
	end)
	if humanoid.Health <= 0 or humanoid.Sit or root.Anchored or character:GetAttribute("Ragdoll") == true or owner ~= player then
		records[player] = nil
		return
	end
	local record = records[player]
	local position = root.Position
	if not record or record.Character ~= character then
		records[player] = {
			Character = character,
			Position = position,
			SafeCFrame = root.CFrame,
			GroundCFrame = root.CFrame,
			SpeedStrikes = 0,
			AirTime = 0,
			NoclipStrikes = 0,
		}
		return
	end
	local settings = Config.Movement
	if inGrace(character) then
		record.SpeedStrikes = 0
		record.AirTime = 0
		record.SafeCFrame = root.CFrame
		record.Position = position
		return
	end

	local delta = position - record.Position
	local horizontal = Vector3.new(delta.X, 0, delta.Z).Magnitude
	local speed = horizontal / elapsed
	local limit = maxAllowedSpeed(character)
	local corrected = false

	-- Teletransporte: un salto enorme en un instante
	if horizontal > settings.TeleportDistance and speed > limit * 3 then
		AntiCheatService.Flag(player, settings.TeleportPoints, "Teleport", ("%.0f studs"):format(horizontal))
		correct(root, record.SafeCFrame)
		corrected = true
	elseif speed > limit then
		-- Speed hack: varias comprobaciones seguidas por encima del máximo
		record.SpeedStrikes += 1
		AntiCheatService.Flag(player, settings.SpeedPoints, "Speed", ("%.1f/%.1f studs/s"):format(speed, limit))
		if record.SpeedStrikes >= settings.StrikesToCorrect then
			record.SpeedStrikes = 0
			correct(root, record.SafeCFrame)
			corrected = true
		end
	else
		record.SpeedStrikes = math.max(0, record.SpeedStrikes - 0.5)
	end

	-- Atravesar paredes
	if not corrected and settings.NoclipCheck then
		local wall = wallBetween(record.Position, position)
		if wall then
			record.NoclipStrikes += 1
			AntiCheatService.Flag(player, settings.NoclipPoints, "Noclip", wall:GetFullName())
			if record.NoclipStrikes >= 2 then
				record.NoclipStrikes = 0
				correct(root, record.SafeCFrame)
				corrected = true
			end
		else
			record.NoclipStrikes = math.max(0, record.NoclipStrikes - 0.25)
		end
	end

	-- Vuelo y súper salto
	if not corrected then
		local velocityY = root.AssemblyLinearVelocity.Y
		local riseSpeed = delta.Y / elapsed
		local onGround = humanoid.FloorMaterial ~= Enum.Material.Air
		local swimming = humanoid:GetState() == Enum.HumanoidStateType.Swimming and inWater(root)
		if onGround or swimming then
			record.AirTime = 0
			record.GroundCFrame = root.CFrame
		elseif velocityY > -2 and riseSpeed > -2 then
			record.AirTime += elapsed
			if record.AirTime > settings.MaxAirTime then
				record.AirTime = 0
				AntiCheatService.Flag(player, settings.FlyPoints, "Fly", ("%.1f s en el aire"):format(settings.MaxAirTime))
				correct(root, record.GroundCFrame)
				corrected = true
			end
		end
		if not corrected and riseSpeed > settings.MaxRiseSpeed then
			AntiCheatService.Flag(player, settings.RisePoints, "SuperJump", ("%.0f studs/s"):format(riseSpeed))
		end
	end

	if corrected then
		record.Position = root.Position
		return
	end
	if record.SpeedStrikes == 0 and record.NoclipStrikes < 1 then
		record.SafeCFrame = root.CFrame
	end
	record.Position = position
end

--------------------------------------------------------------------------------
-- RemoteEvents
--------------------------------------------------------------------------------
local function watchRemote(remote: RemoteEvent)
	remote.OnServerEvent:Connect(function(player: Player)
		local counts = remoteCounts[player] or {}
		remoteCounts[player] = counts
		counts[remote.Name] = (counts[remote.Name] or 0) + 1
	end)
end

local function checkRemotes()
	local settings = Config.Remotes
	for player, counts in remoteCounts do
		for name, count in counts do
			local limit = settings.PerSecond[name] or settings.DefaultPerSecond
			if count > limit * settings.FloodMultiplier then
				AntiCheatService.Flag(player, Config.Score.Kick, "Flood", ("%s %d/s"):format(name, count))
			elseif count > limit then
				AntiCheatService.Flag(player, settings.Points, "RemoteSpam", ("%s %d/s"):format(name, count))
			end
		end
		table.clear(counts)
	end
	for _, counts in throttleCounts do
		table.clear(counts)
	end
end

--------------------------------------------------------------------------------
-- Arranque
--------------------------------------------------------------------------------
local function checkBan(player: Player)
	if not Config.Ban.Enabled or not banStore then
		return
	end
	local store = banStore :: DataStore
	local ok, data = pcall(function()
		return store:GetAsync(tostring(player.UserId))
	end)
	if ok and type(data) == "table" and type(data.BannedUntil) == "number" and data.BannedUntil > os.time() then
		player:Kick(Config.Ban.Message)
	end
end

function AntiCheatService.Start()
	if started or not Config.Enabled then
		return
	end
	started = true
	if Config.Ban.Enabled then
		pcall(function()
			banStore = DataStoreService:GetDataStore("AntiCheat_v1")
		end)
	end
	local remotes = ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Remotes")
	for _, item in remotes:GetDescendants() do
		if item:IsA("RemoteEvent") then
			watchRemote(item)
		end
	end
	remotes.DescendantAdded:Connect(function(item)
		if item:IsA("RemoteEvent") then
			watchRemote(item)
		end
	end)
	Players.PlayerAdded:Connect(checkBan)
	for _, player in Players:GetPlayers() do
		task.spawn(checkBan, player)
	end
	Players.PlayerRemoving:Connect(function(player)
		scores[player] = nil
		records[player] = nil
		remoteCounts[player] = nil
		throttleCounts[player] = nil
		kicked[player] = nil
		runtimeExempt[player] = nil
	end)

	local moveTimer, remoteTimer = 0, 0
	RunService.Heartbeat:Connect(function(dt: number)
		-- Los puntos se perdonan poco a poco
		for player, score in scores do
			scores[player] = math.max(0, score - Config.Score.DecayPerSecond * dt)
		end
		moveTimer += dt
		if moveTimer >= Config.Movement.Interval then
			local elapsed = moveTimer
			moveTimer = 0
			for _, player in Players:GetPlayers() do
				if not isExempt(player) then
					local ok, err = pcall(function()
						checkMovement(player, elapsed)
					end)
					if not ok then
						warn("[AntiCheat] " .. tostring(err))
					end
				end
			end
		end
		remoteTimer += dt
		if remoteTimer >= 1 then
			remoteTimer = 0
			checkRemotes()
		end
	end)
	-- Cambios en el cliente (latido + informes de IntegrityClient)
	if Config.Integrity then
		require(script.Parent:WaitForChild("ClientIntegrityService")).Start(AntiCheatService.Flag, Config.Integrity)
	end
end

return AntiCheatService
