--!strict
--[[
	ExplosionFx
	Tipo: ModuleScript (solo cliente)
	Ruta: ReplicatedStorage > Shared > Controllers > ExplosionFx

	Efectos del RPG y de las explosiones grandes dibujados en cada cliente (antes los hacía
	el servidor: cientos de partículas y piezas animadas que se replicaban y daban lag).
	Los pide el servidor por RemoteEvent ReplicatedStorage > RPG_GlobalFX:
	  ("Rocket", id, origen, velocidad, gravedadMul, vidaMax)  cohete que vuela (visual)
	  ("Explosion", posición, escala?, id?)                    explosión (y quita el cohete id)
	ExplosionFxClient escucha el evento y llama a estas funciones.

	  ExplosionFx.Explode(posición, escala)
	  ExplosionFx.Rocket(id, origen, velocidad, gravedadMul, vidaMax)
	  ExplosionFx.StopRocket(id)
	Optimizado: pocas piezas, ~75 partículas, humo corto y nada si la cámara está lejos.
]]

local Debris = game:GetService("Debris")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local ExplosionFx = {}

local FULL_DISTANCE = 260 -- más lejos: solo el destello y el fuego (sin humo ni chispas)
local CULL_DISTANCE = 500 -- más lejos todavía: nada (solo se oye)
local MAX_ROCKET_TIME = 8

local rockets: { [number]: { Model: Model, Connection: RBXScriptConnection } } = {}

local function fxFolder(): Folder
	local existing = workspace:FindFirstChild("ClientFx")
	if existing and existing:IsA("Folder") then
		return existing
	end
	local folder = Instance.new("Folder")
	folder.Name = "ClientFx"
	folder.Parent = workspace
	return folder
end

local function ball(name: string, position: Vector3, size: number, color: Color3, transparency: number): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Shape = Enum.PartType.Ball
	part.Size = Vector3.one * size
	part.Position = position
	part.Color = color
	part.Material = Enum.Material.Neon
	part.Transparency = transparency
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Parent = fxFolder()
	return part
end

local function grow(part: BasePart, seconds: number, size: number)
	TweenService:Create(part, TweenInfo.new(seconds, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Size = Vector3.one * size,
		Transparency = 1,
	}):Play()
	Debris:AddItem(part, seconds + 0.05)
end

local function numbers(a: number, b: number, c: number): NumberSequence
	return NumberSequence.new({ NumberSequenceKeypoint.new(0, a), NumberSequenceKeypoint.new(0.45, b), NumberSequenceKeypoint.new(1, c) })
end

local function emit(attachment: Attachment, texture: string, color: ColorSequence, life: NumberRange, speed: NumberRange, size: NumberSequence, count: number, acceleration: Vector3, light: number, drag: number)
	local emitter = Instance.new("ParticleEmitter")
	emitter.Texture = texture
	emitter.Color = color
	emitter.Lifetime = life
	emitter.Speed = speed
	emitter.Size = size
	emitter.Transparency = numbers(0.05, 0.3, 1)
	emitter.Rate = 0
	emitter.SpreadAngle = Vector2.new(180, 180)
	emitter.Rotation = NumberRange.new(0, 360)
	emitter.RotSpeed = NumberRange.new(-90, 90)
	emitter.Acceleration = acceleration
	emitter.Drag = drag
	emitter.LightEmission = light
	emitter.Parent = attachment
	emitter:Emit(count)
end

function ExplosionFx.Explode(position: Vector3, scale: number?)
	local s = scale or 1
	local camera = workspace.CurrentCamera
	local distance = if camera then (camera.CFrame.Position - position).Magnitude else 0
	if distance > CULL_DISTANCE * s then
		return
	end
	local flash = ball("Fx_Flash", position, 2, Color3.fromRGB(255, 245, 205), 0.05)
	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(255, 200, 90)
	light.Brightness = 8
	light.Range = 40 * s
	light.Parent = flash
	TweenService:Create(light, TweenInfo.new(0.25), { Brightness = 0 }):Play()
	grow(flash, 0.16, 22 * s)
	grow(ball("Fx_Fire", position, 3, Color3.fromRGB(255, 125, 25), 0.15), 0.38, 26 * s)
	if distance > FULL_DISTANCE * s then
		return
	end
	grow(ball("Fx_Wave", position, 3, Color3.fromRGB(255, 225, 175), 0.8), 0.45, 36 * s)
	-- Partículas: fuego, humo corto y chispas (en una sola pieza invisible)
	local holder = ball("Fx_Particles", position, 0.2, Color3.new(1, 1, 1), 1)
	local attachment = Instance.new("Attachment")
	attachment.Parent = holder
	emit(attachment, "rbxasset://textures/particles/fire_main.dds", ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 245, 170)),
		ColorSequenceKeypoint.new(0.4, Color3.fromRGB(255, 140, 30)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(190, 45, 10)),
	}), NumberRange.new(0.25, 0.6), NumberRange.new(14 * s, 30 * s), numbers(3 * s, 8 * s, 0), math.floor(32 * math.min(s, 2)), Vector3.zero, 1, 4)
	emit(attachment, "rbxasset://textures/particles/smoke_main.dds", ColorSequence.new(Color3.fromRGB(95, 88, 80), Color3.fromRGB(35, 35, 35)),
		NumberRange.new(1.2, 2.2), NumberRange.new(6 * s, 16 * s), numbers(4 * s, 10 * s, 14 * s), math.floor(16 * math.min(s, 2)), Vector3.new(0, 10, 0), 0, 3)
	emit(attachment, "rbxasset://textures/particles/sparkles_main.dds", ColorSequence.new(Color3.fromRGB(255, 205, 95)),
		NumberRange.new(0.2, 0.6), NumberRange.new(25 * s, 55 * s), numbers(0.3, 0.7, 0), math.floor(26 * math.min(s, 2)), Vector3.new(0, -30, 0), 1, 1)
	Debris:AddItem(holder, 2.6)
end

-- Cohete visual: sigue la misma trayectoria que calcula el servidor (no colisiona: la
-- explosión del servidor lo quita)
function ExplosionFx.Rocket(id: number, origin: Vector3, velocity: Vector3, gravityMultiplier: number, maxLife: number?)
	ExplosionFx.StopRocket(id)
	local model = Instance.new("Model")
	model.Name = "Fx_Rocket"
	local body = Instance.new("Part")
	body.Name = "Body"
	body.Size = Vector3.new(0.45, 0.45, 2)
	body.Color = Color3.fromRGB(80, 95, 70)
	body.Material = Enum.Material.Metal
	body.Anchored = true
	body.CanCollide = false
	body.CanQuery = false
	body.CanTouch = false
	body.CastShadow = false
	body.Parent = model
	local tip = ball("Tip", Vector3.zero, 0.5, Color3.fromRGB(200, 60, 40), 0)
	tip.Material = Enum.Material.SmoothPlastic
	tip.Parent = model
	local rear = Instance.new("Attachment")
	rear.Position = Vector3.new(0, 0, 1.1)
	rear.Parent = body
	local front = Instance.new("Attachment")
	front.Position = Vector3.new(0, 0, -1.1)
	front.Parent = body
	local trail = Instance.new("Trail")
	trail.Attachment0 = rear
	trail.Attachment1 = front
	trail.Lifetime = 0.18
	trail.FaceCamera = true
	trail.LightEmission = 1
	trail.Color = ColorSequence.new(Color3.fromRGB(255, 190, 70), Color3.fromRGB(120, 120, 120))
	trail.Transparency = NumberSequence.new(0.1, 1)
	trail.WidthScale = NumberSequence.new(1.4, 0)
	trail.Parent = body
	local flame = Instance.new("ParticleEmitter")
	flame.Texture = "rbxasset://textures/particles/fire_main.dds"
	flame.Color = ColorSequence.new(Color3.fromRGB(255, 220, 120), Color3.fromRGB(255, 90, 20))
	flame.Rate = 45
	flame.Lifetime = NumberRange.new(0.08, 0.18)
	flame.Speed = NumberRange.new(3, 8)
	flame.Size = NumberSequence.new(1.2, 0)
	flame.LightEmission = 1
	flame.Parent = rear
	local smoke = Instance.new("ParticleEmitter")
	smoke.Texture = "rbxasset://textures/particles/smoke_main.dds"
	smoke.Color = ColorSequence.new(Color3.fromRGB(150, 145, 140), Color3.fromRGB(80, 80, 80))
	smoke.Rate = 25
	smoke.Lifetime = NumberRange.new(0.4, 0.8)
	smoke.Speed = NumberRange.new(1, 3)
	smoke.Size = NumberSequence.new(0.8, 3)
	smoke.Transparency = NumberSequence.new(0.3, 1)
	smoke.Parent = rear
	model.PrimaryPart = body
	model.Parent = fxFolder()
	local position = origin
	local currentVelocity = velocity
	local elapsed = 0
	local gravity = Vector3.new(0, -workspace.Gravity * gravityMultiplier, 0)
	local lifetime = math.min(maxLife or MAX_ROCKET_TIME, MAX_ROCKET_TIME)
	local connection: RBXScriptConnection
	connection = RunService.RenderStepped:Connect(function(dt)
		elapsed += dt
		if elapsed > lifetime or not model.Parent then
			ExplosionFx.StopRocket(id)
			return
		end
		position += currentVelocity * dt + gravity * (0.5 * dt * dt)
		currentVelocity += gravity * dt
		local cframe = CFrame.lookAt(position, position + currentVelocity)
		body.CFrame = cframe
		tip.CFrame = cframe * CFrame.new(0, 0, -1.1)
	end)
	rockets[id] = { Model = model, Connection = connection }
end

function ExplosionFx.StopRocket(id: number?)
	if not id then
		return
	end
	local rocket = rockets[id]
	if rocket then
		rockets[id] = nil
		rocket.Connection:Disconnect()
		rocket.Model:Destroy()
	end
end

return ExplosionFx
