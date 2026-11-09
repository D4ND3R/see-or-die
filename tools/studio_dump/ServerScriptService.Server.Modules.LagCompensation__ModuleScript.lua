--!strict
--[[
	LagCompensation
	Tipo: ModuleScript (servidor)
	Ruta: ServerScriptService > Server > Modules > LagCompensation

	Hitboxes justas con lag.

	  · Hitbox rápida: cada cliente manda su posición en CADA frame (HitboxClient, por
	    Shared > Remotes > HitboxRemote, UnreliableRemoteEvent) con la hora en que era
	    cierta. Es más rápida y precisa que la replicación de Roblox (que va por lotes y
	    con suavizado). Si lo que manda se aleja demasiado de lo que ve el servidor
	    (MAX_DRIFT) o deja de llegar, se usa la posición del servidor.
	  · Historial: esas posiciones (o, para NPC y jugadores sin datos frescos, el CFrame
	    del servidor en cada Heartbeat) durante HISTORY segundos.
	  · Rebobinar, desde la perspectiva del ATACANTE: RewindTime(atacante, objetivo) es lo
	    que el atacante veía en su pantalla: ahora - (su ping + medio ping del objetivo +
	    INTERPOLATION_DELAY), con un máximo de MAX_REWIND (un lag enorme no da ventaja
	    infinita).
	  · RootAt / PartPositionAt: dónde estaba un personaje (o una de sus piezas) entonces.
	  · Raycast: rayo contra las cajas de los personajes como los veía el atacante.
	  · Slide: mientras alguien se desliza (atributo SlideStamp + MovementConfig.Slide.
	    Duration) su caja es baja y alargada, así que los ataques altos le pasan por encima.

	Todos los tiempos son workspace:GetServerTimeNow().
]]

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local MovementConfig = require(ReplicatedStorage:WaitForChild("Settings"):WaitForChild("MovementConfig")) :: any

local LagCompensation = {}

local HISTORY = 1 -- s de historial por personaje
local MAX_REWIND = 0.45 -- s como mucho hacia atrás
local INTERPOLATION_DELAY = 0.1 -- s que el cliente va por detrás al dibujar a los demás
local NPC_TAG = "AnimatedNPC"

-- Hitbox rápida (posiciones que manda cada cliente)
local REPORT_FRESH = 0.25 -- s: si no llega nada en este tiempo, se usa la del servidor
local MAX_REPORTS_PER_SECOND = 90
local MAX_DRIFT = 8 -- studs de diferencia permitidos con el servidor...
local DRIFT_PER_SPEED = 0.35 -- ...más esto por cada stud/s de velocidad
local MAX_DRIFT_TOTAL = 30

-- Cajas en el espacio del HumanoidRootPart (R6: piernas hasta -3, cabeza hasta +2)
local STAND_CENTER = Vector3.new(0, -0.5, 0)
local STAND_SIZE = Vector3.new(4.2, 5.2, 2.2)
-- Deslizándose: tumbado cerca del suelo y más largo hacia delante
local SLIDE_CENTER = Vector3.new(0, -2.1, -0.6)
local SLIDE_SIZE = Vector3.new(4, 1.8, 5.2)
-- Por encima de esto (espacio del root) el golpe es "alto" y el slide lo esquiva
local SLIDE_DODGE_HEIGHT = -1

type Record = { Times: { number }, Frames: { CFrame } }
type Report = { LastReceived: number, Count: number, Window: number }

local records: { [Model]: Record } = {}
local reports: { [Player]: Report } = {}

local function now(): number
	return workspace:GetServerTimeNow()
end

local function rootOf(model: Model): BasePart?
	local root = model:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root else nil
end

local function record(model: Model, frame: CFrame, t: number)
	local entry = records[model]
	if not entry then
		entry = { Times = {}, Frames = {} }
		records[model] = entry
	end
	local last = entry.Times[#entry.Times]
	if last and t <= last then
		return -- llegó tarde o desordenado (canal no fiable)
	end
	table.insert(entry.Times, t)
	table.insert(entry.Frames, frame)
	-- Borra lo viejo (siempre queda al menos una muestra anterior al límite)
	local cutoff = t - HISTORY
	local remove = 0
	while entry.Times[remove + 2] and entry.Times[remove + 2] < cutoff do
		remove += 1
	end
	if remove > 0 then
		table.move(entry.Times, remove + 1, #entry.Times, 1)
		table.move(entry.Frames, remove + 1, #entry.Frames, 1)
		for _ = 1, remove do
			table.remove(entry.Times)
			table.remove(entry.Frames)
		end
	end
end

local function step()
	local t = now()
	local seen: { [Model]: boolean } = {}
	local function visit(model: Model?, player: Player?)
		if model and model.Parent then
			local root = rootOf(model)
			if root then
				seen[model] = true
				-- Con datos frescos del cliente ya los guarda onReport
				local report = player and reports[player]
				if not report or t - report.LastReceived > REPORT_FRESH then
					record(model, root.CFrame, t)
				end
			end
		end
	end
	for _, player in Players:GetPlayers() do
		visit(player.Character, player)
	end
	for _, model in CollectionService:GetTagged(NPC_TAG) do
		if model:IsA("Model") then
			visit(model, nil)
		end
	end
	for model in records do
		if not seen[model] then
			records[model] = nil
		end
	end
end

-- Posición que manda un cliente: (posición, giro Y en radianes, hora del servidor en
-- la que era cierta). Se valida y se guarda en el historial con esa hora.
local function onReport(player: Player, position: unknown, yaw: unknown, clientTime: unknown)
	if typeof(position) ~= "Vector3" or type(yaw) ~= "number" or type(clientTime) ~= "number" then
		return
	end
	local p = position :: Vector3
	local angle = yaw :: number
	if p.X ~= p.X or p.Y ~= p.Y or p.Z ~= p.Z or angle ~= angle or p.Magnitude > 1e5 then
		return
	end
	local t = now()
	local report = reports[player]
	if not report then
		report = { LastReceived = 0, Count = 0, Window = t }
		reports[player] = report
	end
	if t - report.Window >= 1 then
		report.Window = t
		report.Count = 0
	end
	report.Count += 1
	if report.Count > MAX_REPORTS_PER_SECOND then
		return
	end
	local character = player.Character
	local root = character and rootOf(character)
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not character or not root or not humanoid or humanoid.Health <= 0 then
		return
	end
	-- No puede estar lejos de donde lo ve el servidor (que va algo atrasado)
	local allowed = math.min(MAX_DRIFT + root.AssemblyLinearVelocity.Magnitude * DRIFT_PER_SPEED, MAX_DRIFT_TOTAL)
	if (p - root.Position).Magnitude > allowed then
		return
	end
	-- La hora que dice el cliente, dentro de lo razonable (ni futura ni muy vieja)
	local stamp = math.clamp(clientTime :: number, t - MAX_REWIND, t)
	report.LastReceived = t
	record(character, CFrame.new(p) * CFrame.Angles(0, angle, 0), stamp)
end

local function pingOf(player: Player?): number
	if not player then
		return 0
	end
	local ok, ping = pcall(function()
		return player:GetNetworkPing()
	end)
	return if ok and type(ping) == "number" then ping else 0
end

--------------------------------------------------------------------------------
-- API
--------------------------------------------------------------------------------
-- Momento que el atacante veía en su pantalla al atacar. Con target se suma la parte
-- del retraso que viene del objetivo (sus posiciones tardan en llegar al atacante).
function LagCompensation.RewindTime(attacker: Player?, target: Model?): number
	local delay = INTERPOLATION_DELAY + pingOf(attacker)
	local targetPlayer = target and Players:GetPlayerFromCharacter(target)
	if targetPlayer then
		delay += pingOf(targetPlayer) * 0.5
	end
	return now() - math.clamp(delay, 0, MAX_REWIND)
end

-- CFrame del HumanoidRootPart en el instante t (interpolado; sin historial, el actual)
function LagCompensation.RootAt(model: Model, t: number): CFrame?
	local root = rootOf(model)
	local entry = records[model]
	if not entry or #entry.Times == 0 then
		return if root then root.CFrame else nil
	end
	local times, frames = entry.Times, entry.Frames
	if t >= times[#times] then
		return frames[#frames]
	end
	if t <= times[1] then
		return frames[1]
	end
	for index = #times - 1, 1, -1 do
		local t0 = times[index]
		if t0 <= t then
			local t1 = times[index + 1]
			local alpha = if t1 > t0 then (t - t0) / (t1 - t0) else 0
			return frames[index]:Lerp(frames[index + 1], alpha)
		end
	end
	return frames[1]
end

-- Posición de una pieza del personaje en el instante t
function LagCompensation.PartPositionAt(part: BasePart, t: number): Vector3
	local model = part:FindFirstAncestorOfClass("Model")
	local root = model and rootOf(model)
	local past = model and LagCompensation.RootAt(model, t)
	if not root or not past then
		return part.Position
	end
	return past:PointToWorldSpace(root.CFrame:PointToObjectSpace(part.Position))
end

-- ¿Se estaba deslizando en el instante t?
function LagCompensation.IsSliding(model: Model, t: number): boolean
	local stamp = model:GetAttribute("SlideStamp")
	local slide = MovementConfig.Slide
	if type(stamp) ~= "number" or not slide then
		return false
	end
	-- SlideStamp es la hora a la que lo supo el servidor: el slide empezó algo antes
	return t >= stamp - 0.3 and t <= stamp + (slide.Duration or 0.6)
end

-- true si un impacto en worldPosition le pasa por encima a alguien que se desliza
function LagCompensation.DodgedBySlide(model: Model, worldPosition: Vector3, t: number): boolean
	if not LagCompensation.IsSliding(model, t) then
		return false
	end
	local past = LagCompensation.RootAt(model, t)
	if not past then
		return false
	end
	return past:PointToObjectSpace(worldPosition).Y > SLIDE_DODGE_HEIGHT
end

-- Rayo contra una caja orientada (método de los planos). Devuelve la distancia o nil.
local function rayBox(origin: Vector3, direction: Vector3, boxCFrame: CFrame, size: Vector3, maxDistance: number): number?
	local localOrigin = boxCFrame:PointToObjectSpace(origin)
	local localDirection = boxCFrame:VectorToObjectSpace(direction)
	local half = size / 2
	local tMin, tMax = 0, maxDistance
	for _, axis in { "X", "Y", "Z" } do
		local o = (localOrigin :: any)[axis]
		local d = (localDirection :: any)[axis]
		local h = (half :: any)[axis]
		if math.abs(d) < 1e-6 then
			if o < -h or o > h then
				return nil
			end
		else
			local t1 = (-h - o) / d
			local t2 = (h - o) / d
			if t1 > t2 then
				t1, t2 = t2, t1
			end
			tMin = math.max(tMin, t1)
			tMax = math.min(tMax, t2)
			if tMin > tMax then
				return nil
			end
		end
	end
	return tMin
end

export type RayHit = { Model: Model, Position: Vector3, Distance: number, Head: boolean }

-- Rayo (dirección unitaria) contra los personajes tal y como los veía el atacante.
-- ignore: personajes que no cuentan (el que dispara). Devuelve el más cercano.
function LagCompensation.Raycast(origin: Vector3, direction: Vector3, maxDistance: number, attacker: Player?, ignore: { [Model]: boolean }?): RayHit?
	local best: RayHit? = nil
	for model in records do
		if (ignore and ignore[model]) or not model.Parent then
			continue
		end
		local humanoid = model:FindFirstChildOfClass("Humanoid")
		if not humanoid or humanoid.Health <= 0 then
			continue
		end
		local t = LagCompensation.RewindTime(attacker, model)
		local past = LagCompensation.RootAt(model, t)
		if not past then
			continue
		end
		local sliding = LagCompensation.IsSliding(model, t)
		local center = if sliding then SLIDE_CENTER else STAND_CENTER
		local size = if sliding then SLIDE_SIZE else STAND_SIZE
		local distance = rayBox(origin, direction, past * CFrame.new(center), size, if best then best.Distance else maxDistance)
		if distance then
			local position = origin + direction * distance
			best = {
				Model = model,
				Position = position,
				Distance = distance,
				Head = not sliding and past:PointToObjectSpace(position).Y > 1,
			}
		end
	end
	return best
end

-- Personajes con historial (para quitarlos del raycast del mundo)
function LagCompensation.TrackedModels(): { Model }
	local list = {}
	for model in records do
		table.insert(list, model)
	end
	return list
end

function LagCompensation.IsTracked(model: Model): boolean
	return records[model] ~= nil
end

RunService.Heartbeat:Connect(step)

local remotes = ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Remotes")
local hitboxRemote = remotes:FindFirstChild("HitboxRemote")
if not hitboxRemote then
	hitboxRemote = Instance.new("UnreliableRemoteEvent")
	hitboxRemote.Name = "HitboxRemote"
	hitboxRemote.Parent = remotes
end
(hitboxRemote :: UnreliableRemoteEvent).OnServerEvent:Connect(onReport)
Players.PlayerRemoving:Connect(function(player)
	reports[player] = nil
end)

return LagCompensation
