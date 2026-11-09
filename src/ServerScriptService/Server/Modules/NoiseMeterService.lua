--!strict
--[[
	NoiseMeterService
	Tipo: ModuleScript (servidor)
	Ruta: ServerScriptService > Server > Modules > NoiseMeterService

	Sound-o-meter (GameplayConfig.NoiseMeter). Calcula en el servidor cuánto ruido hace
	cada superviviente (no ciego) y lo guarda en el atributo NoiseLevel del jugador (0-100),
	que muestra su medidor (NoiseMeterClient).

	  · Todo hace ruido. Movimiento: con la velocidad replicada del personaje el nivel
	    sube hasta un mínimo (andar < correr < esprintar); girar sobre ti mismo y hacer
	    un emote también. Saltar, aterrizar, sacar/guardar el arma, recoger monedas y
	    recibir golpes suman un impulso.
	  · Acciones: NoiseMeterService.Add(jugador, acción) desde MeleeService (golpes),
	    WeaponModule (armas), AbilityService (slide) y todos los ruidos de NoiseService
	    (dash, silbido, habilidades, disparos...).
	  · Marcas: cada cierto tiempo (más a menudo cuanto más ruido) los ciegos cercanos
	    reciben una marca de sonido (Noises.Rustle) con alcance e intensidad según el
	    nivel. Muy alto: además ven tu contorno un momento.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local GameplayConfig = require(ReplicatedStorage:WaitForChild("Settings"):WaitForChild("GameplayConfig")) :: any
local NoiseService = require(script.Parent:WaitForChild("NoiseService"))

local settings = GameplayConfig.NoiseMeter

type State = {
	Level: number,
	LastImpulse: number,
	NextPulse: number,
	WasGrounded: boolean,
	LastVerticalSpeed: number,
	LastYaw: number?,
	Tool: Instance?,
	Peak: number, -- ruido máximo desde el último ResetPeaks (logro Silent Ninja)
}

local NoiseMeterService = {}

local states: { [Player]: State } = {}
local started = false

local function isBlind(player: Player): boolean
	return player:GetAttribute("Blind") == true or player:GetAttribute("Role") == "blind"
end

-- Solo cuentan los supervivientes vivos en partida
local function tracks(player: Player): boolean
	return settings.Enabled
		and player:GetAttribute("Status") == "game"
		and player:GetAttribute("Alive") == true
		and not isBlind(player)
		and player:GetAttribute("InTutorial") ~= true
end

local function stateOf(player: Player): State
	local state = states[player]
	if not state then
		state = { Level = 0, LastImpulse = 0, NextPulse = 0, WasGrounded = true, LastVerticalSpeed = 0, LastYaw = nil, Tool = nil, Peak = 0 }
		states[player] = state
	end
	return state
end

local function rootOf(player: Player): BasePart?
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root else nil
end

-- Mínimo de ruido por velocidad (interpolado entre los puntos de Movement)
local function movementLevel(speed: number): number
	local points = settings.Movement
	if speed <= points[1].Speed then
		return points[1].Level
	end
	for index = 2, #points do
		local a, b = points[index - 1], points[index]
		if speed <= b.Speed then
			local alpha = (speed - a.Speed) / (b.Speed - a.Speed)
			return a.Level + (b.Level - a.Level) * alpha
		end
	end
	return points[#points].Level
end

local function lerp(a: number, b: number, t: number): number
	return a + (b - a) * t
end

-- Suma ruido de golpe por una acción (clave de settings.Impulses) o una cantidad
function NoiseMeterService.Add(player: Player?, action: string | number)
	if player and type(action) == "string" then
		-- Logros (Pacifist...): se avisa aunque el jugador no tenga medidor
		require(script.Parent:WaitForChild("BadgeAwardService")).OnNoiseAction(player, action)
	end
	if not player or not tracks(player) then
		return
	end
	local amount = if type(action) == "number" then action else settings.Impulses[action]
	if type(amount) ~= "number" or amount <= 0 then
		return
	end
	local state = stateOf(player)
	state.Level = math.min(settings.Max, state.Level + amount)
	state.LastImpulse = os.clock()
end

function NoiseMeterService.GetPeak(player: Player): number
	local state = states[player]
	return if state then state.Peak else 0
end

function NoiseMeterService.ResetPeaks()
	for _, state in states do
		state.Peak = 0
	end
end

function NoiseMeterService.Get(player: Player): number
	local state = states[player]
	return if state then state.Level else 0
end

-- Marca de sonido para los ciegos que estén a su alcance
local function pulse(player: Player, state: State, root: BasePart)
	local t = state.Level / settings.Max
	local range = lerp(settings.PulseRange.Quiet, settings.PulseRange.Loud, t)
	local listeners = {}
	for _, other in Players:GetPlayers() do
		if other ~= player and isBlind(other) and other:GetAttribute("Status") == "game" then
			local otherRoot = rootOf(other)
			if otherRoot and (otherRoot.Position - root.Position).Magnitude <= range then
				table.insert(listeners, other)
			end
		end
	end
	if #listeners == 0 then
		return
	end
	NoiseService.EmitTo(listeners, "Rustle", root.Position, player, {
		Range = range,
		Intensity = t,
		Reveal = if state.Level >= settings.RevealLevel then settings.RevealTime else 0,
	})
end

local function step(dt: number)
	local clock = os.clock()
	for _, player in Players:GetPlayers() do
		local state = stateOf(player)
		local root = rootOf(player)
		if not tracks(player) or not root then
			if state.Level ~= 0 then
				state.Level = 0
			end
			if player:GetAttribute(settings.Attribute) ~= nil then
				player:SetAttribute(settings.Attribute, nil)
			end
			continue
		end
		local velocity = root.AssemblyLinearVelocity
		local speed = Vector3.new(velocity.X, 0, velocity.Z).Magnitude
		-- Saltar / caer: por la velocidad vertical replicada
		local grounded = math.abs(velocity.Y) < 2
		if velocity.Y > 18 and state.LastVerticalSpeed <= 8 then
			NoiseMeterService.Add(player, "Jump")
		elseif grounded and not state.WasGrounded and state.LastVerticalSpeed < -45 then
			NoiseMeterService.Add(player, "Land")
		elseif grounded and not state.WasGrounded and state.LastVerticalSpeed < -12 then
			NoiseMeterService.Add(player, "Step")
		end
		state.WasGrounded = grounded
		state.LastVerticalSpeed = velocity.Y

		-- Sacar o guardar el arma
		local character = player.Character :: Model
		local tool = character:FindFirstChildOfClass("Tool")
		if tool ~= state.Tool then
			if state.Tool ~= nil or tool ~= nil then
				NoiseMeterService.Add(player, "Equip")
			end
			state.Tool = tool
		end

		local floor = movementLevel(speed)
		-- Girar sobre ti mismo
		local look = root.CFrame.LookVector
		local yaw = math.atan2(look.X, look.Z)
		if state.LastYaw and dt > 0 then
			local delta = math.abs((yaw - state.LastYaw + math.pi) % (2 * math.pi) - math.pi)
			if math.deg(delta) / dt > settings.TurnSpeed then
				floor = math.max(floor, settings.TurnLevel)
			end
		end
		state.LastYaw = yaw
		-- Emote en marcha
		local emote = character:GetAttribute("EmoteClip")
		if type(emote) == "string" and emote ~= "" then
			floor = math.max(floor, settings.EmoteLevel)
		end
		if state.Level < floor then
			state.Level = math.min(floor, state.Level + settings.RiseSpeed * dt)
		elseif clock - state.LastImpulse >= settings.DecayDelay then
			state.Level = math.max(floor, state.Level - settings.Decay * dt)
		end

		state.Peak = math.max(state.Peak, state.Level)
		local rounded = math.floor(state.Level + 0.5)
		if player:GetAttribute(settings.Attribute) ~= rounded then
			player:SetAttribute(settings.Attribute, rounded)
		end

		if state.Level >= settings.PulseMinLevel then
			if clock >= state.NextPulse then
				local t = state.Level / settings.Max
				state.NextPulse = clock + lerp(settings.PulseInterval.Quiet, settings.PulseInterval.Loud, t)
				pulse(player, state, root)
			end
		else
			state.NextPulse = 0
		end
	end
end

function NoiseMeterService.Start()
	if started then
		return
	end
	started = true
	-- Todos los ruidos con autor (dash, silbido, habilidades, disparos...) suben su medidor
	NoiseService.OnEmit(function(kind: string, source: Player?)
		if source and kind ~= "Rustle" then
			NoiseMeterService.Add(source, kind)
		end
	end)
	-- Recibir un golpe
	local DamageService = require(script.Parent:WaitForChild("DamageService")) :: any
	DamageService.Hit.Event:Connect(function(_attacker: Player?, target: Player?)
		if target then
			NoiseMeterService.Add(target, "Hurt")
		end
	end)
	-- Recoger monedas
	local CoinService = require(script.Parent:WaitForChild("CoinService")) :: any
	if CoinService.Collected then
		CoinService.Collected.Event:Connect(function(player: Player)
			NoiseMeterService.Add(player, "Coin")
		end)
	end
	RunService.Heartbeat:Connect(step)
	Players.PlayerRemoving:Connect(function(player)
		states[player] = nil
	end)
end

return NoiseMeterService
