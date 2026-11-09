--[[
	RPG (Script de la Tool, ServerStorage > Weapons > Bazuca)
	El RPG tal cual venía (cohete, efectos, sonidos, enfriamiento). Cambios para el juego:
	  · El daño de la explosión pasa por DamageService (reglas del modo, equipos, escudo,
	    quién mató a quién para la pantalla de muerte y las estadísticas) en vez de
	    Humanoid:TakeDamage, y el empujón es el de DamageService.
	  · El disparo y la explosión hacen ruido (NoiseService): el ciego los oye.
	  · Optimizado: el servidor solo calcula la trayectoria (invisible) y el daño. El cohete,
	    la explosión, su sonido y la sacudida los dibuja cada cliente (RPG_GlobalFX →
	    ExplosionFxClient / ExplosionFx). Antes el servidor creaba cientos de partículas y
	    movía el cohete cada frame, y todo eso se replicaba: daba mucho lag.
	  · Equilibrado: menos daño y radio, más enfriamiento (ver CONFIG).
	Si este script se usa fuera del juego (sin esos módulos), funciona como el original.
]]

local tool = script.Parent
local event = tool:WaitForChild("RemoteEvent")
local handle = tool:WaitForChild("Handle")

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Debris = game:GetService("Debris")
local ServerScriptService = game:GetService("ServerScriptService")

-- Módulos del juego (opcionales: sin ellos el RPG se comporta como el original)
local function gameModule(name)
	local server = ServerScriptService:FindFirstChild("Server")
	local modules = server and server:FindFirstChild("Modules")
	local module = modules and modules:FindFirstChild(name)
	if module and module:IsA("ModuleScript") then
		local ok, result = pcall(require, module)
		if ok then
			return result
		end
	end
	return nil
end
local DamageService = gameModule("DamageService")
local NoiseService = gameModule("NoiseService")

local CONFIG = {
	Damage = 40, -- en el centro; en el borde del radio, el 20 %
	ExplosionRadius = 12,
	Knockback = 30,
	Cooldown = 5.5,

	RocketSpeed = 170,
	GravityMultiplier = 0.08,
	MaxDistance = 650,
	MaxLifetime = 7,

	ExplosionSize = 42,
	SmokeDuration = 6,

	TrailSmokeRate = 85,
	TrailFlameRate = 110,
}

-- Rotación exclusiva del modelo visual.
-- El movimiento y el trail siempre apuntan hacia delante.
local ROCKET_ROTATION = CFrame.Angles(0, math.rad(90), 0)

local lastShot = -math.huge
local shotSequence = 0

local rocketVisual = tool:FindFirstChild("RocketVisual", true)
local originalTransparency = {}

local fxEvent = ReplicatedStorage:FindFirstChild("RPG_GlobalFX")

if not fxEvent then
	fxEvent = Instance.new("RemoteEvent")
	fxEvent.Name = "RPG_GlobalFX"
	fxEvent.Parent = ReplicatedStorage
end

local function getParts(object)
	local parts = {}

	if not object then
		return parts
	end

	if object:IsA("BasePart") then
		table.insert(parts, object)
	end

	for _, descendant in object:GetDescendants() do
		if descendant:IsA("BasePart") then
			table.insert(parts, descendant)
		end
	end

	return parts
end

if rocketVisual then
	for _, part in getParts(rocketVisual) do
		originalTransparency[part] = part.Transparency
	end
else
	warn("RPG: No se encontró RocketVisual")
end

local function setRocketVisible(visible)
	for part, transparency in pairs(originalTransparency) do
		if part.Parent then
			part.Transparency = visible and transparency or 1
		end
	end
end

local function validVector(v)
	if typeof(v) ~= "Vector3" then
		return false
	end

	for _, number in {v.X, v.Y, v.Z} do
		if number ~= number or math.abs(number) > 1000000 then
			return false
		end
	end

	return true
end

local function makePart(name, position, size, color, material)
	local part = Instance.new("Part")
	part.Name = name
	part.Position = position
	part.Size = size
	part.Color = color
	part.Material = material or Enum.Material.SmoothPlastic

	part.Anchored = true
	part.CanCollide = false
	part.CanTouch = false
	part.CanQuery = false
	part.CastShadow = false

	part.Parent = workspace

	return part
end

local function tween(object, duration, properties)
	local t = TweenService:Create(
		object,
		TweenInfo.new(
			duration,
			Enum.EasingStyle.Quad,
			Enum.EasingDirection.Out
		),
		properties
	)

	t:Play()
	return t
end

local function sizeSequence(a, b, c)
	return NumberSequence.new({
		NumberSequenceKeypoint.new(0, a),
		NumberSequenceKeypoint.new(0.45, b),
		NumberSequenceKeypoint.new(1, c)
	})
end

local function transparencySequence(a, b, c)
	return NumberSequence.new({
		NumberSequenceKeypoint.new(0, a),
		NumberSequenceKeypoint.new(0.5, b),
		NumberSequenceKeypoint.new(1, c)
	})
end

local function makeEmitter(parent, settings)
	local emitter = Instance.new("ParticleEmitter")

	emitter.Texture = settings.Texture
	emitter.Color = settings.Color
	emitter.Lifetime = settings.Lifetime
	emitter.Speed = settings.Speed
	emitter.Size = settings.Size
	emitter.Transparency = settings.Transparency

	emitter.Rate = settings.Rate or 0
	emitter.SpreadAngle = settings.SpreadAngle or Vector2.new(180, 180)

	emitter.Rotation = NumberRange.new(0, 360)
	emitter.RotSpeed = NumberRange.new(-100, 100)

	emitter.Acceleration = settings.Acceleration or Vector3.zero
	emitter.Drag = settings.Drag or 0
	emitter.LightEmission = settings.LightEmission or 0

	emitter.Parent = parent

	if settings.Count and settings.Count > 0 then
		emitter:Emit(settings.Count)
	end

	return emitter
end

local function getMuzzlePosition()
	local muzzle = handle:FindFirstChild("Muzzle", true)

	if muzzle and muzzle:IsA("Attachment") then
		return muzzle.WorldPosition
	end

	warn("RPG: Falta Muzzle; usando Handle.Position")
	return handle.Position
end

local function getRearPosition(direction)
	local rear = handle:FindFirstChild("RearMuzzle", true)

	if rear and rear:IsA("Attachment") then
		return rear.WorldPosition
	end

	return handle.Position - direction * 2.5
end

local function playWorldSound(name, position)
	local template = handle:FindFirstChild(name)

	if not template or not template:IsA("Sound") then
		return
	end

	local holder = makePart(
		"RPG_Sound",
		position,
		Vector3.one * 0.2,
		Color3.new(1, 1, 1),
		Enum.Material.SmoothPlastic
	)

	holder.Transparency = 1

	local sound = template:Clone()
	sound.RollOffMaxDistance = 350
	sound.Parent = holder
	sound:Play()

	Debris:AddItem(holder, 12)
end

-- ======================================
-- EFECTOS DE EXPLOSIÓN
-- ======================================

local function explosionVFX(position)
	-- Destello inicial

	local flash = makePart(
		"RPG_Flash",
		position,
		Vector3.one * 2,
		Color3.fromRGB(255, 245, 205),
		Enum.Material.Neon
	)

	flash.Shape = Enum.PartType.Ball
	flash.Transparency = 0.05

	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(255, 205, 95)
	light.Brightness = 14
	light.Range = 70
	light.Parent = flash

	tween(flash, 0.15, {
		Size = Vector3.one * 30,
		Transparency = 1
	})

	tween(light, 0.2, {
		Brightness = 0
	})

	Debris:AddItem(flash, 0.3)

	-- Bola de fuego

	local fireball = makePart(
		"RPG_Fireball",
		position,
		Vector3.one * 3,
		Color3.fromRGB(255, 125, 25),
		Enum.Material.Neon
	)

	fireball.Shape = Enum.PartType.Ball
	fireball.Transparency = 0.2

	tween(fireball, 0.35, {
		Size = Vector3.one * CONFIG.ExplosionSize,
		Transparency = 1
	})

	Debris:AddItem(fireball, 0.5)

	-- Segunda bola de fuego

	task.delay(0.06, function()
		local secondary = makePart(
			"RPG_SecondaryFireball",
			position,
			Vector3.one * 2,
			Color3.fromRGB(255, 85, 20),
			Enum.Material.Neon
		)

		secondary.Shape = Enum.PartType.Ball
		secondary.Transparency = 0.55

		tween(secondary, 0.42, {
			Size = Vector3.one * 50,
			Transparency = 1
		})

		Debris:AddItem(secondary, 0.6)
	end)

	-- Onda expansiva

	local wave = makePart(
		"RPG_Shockwave",
		position,
		Vector3.one * 3,
		Color3.fromRGB(255, 225, 175),
		Enum.Material.Neon
	)

	wave.Shape = Enum.PartType.Ball
	wave.Transparency = 0.82

	tween(wave, 0.5, {
		Size = Vector3.one * 64,
		Transparency = 1
	})

	Debris:AddItem(wave, 0.65)

	-- Contenedor de partículas

	local holder = makePart(
		"RPG_ExplosionParticles",
		position,
		Vector3.one * 0.2,
		Color3.new(1, 1, 1),
		Enum.Material.SmoothPlastic
	)

	holder.Transparency = 1

	local attachment = Instance.new("Attachment")
	attachment.Parent = holder

	-- Fuego

	makeEmitter(attachment, {
		Texture = "rbxasset://textures/particles/fire_main.dds",

		Color = ColorSequence.new({
			ColorSequenceKeypoint.new(
				0, Color3.fromRGB(255, 245, 170)
			),
			ColorSequenceKeypoint.new(
				0.35, Color3.fromRGB(255, 140, 30)
			),
			ColorSequenceKeypoint.new(
				1, Color3.fromRGB(190, 45, 10)
			)
		}),

		Lifetime = NumberRange.new(0.3, 0.85),
		Speed = NumberRange.new(18, 40),
		Size = sizeSequence(3, 10, 0),
		Transparency = transparencySequence(0.03, 0.15, 1),

		LightEmission = 1,
		Count = 110
	})

	-- Humo oscuro

	makeEmitter(attachment, {
		Texture = "rbxasset://textures/particles/smoke_main.dds",

		Color = ColorSequence.new({
			ColorSequenceKeypoint.new(
				0, Color3.fromRGB(90, 82, 74)
			),
			ColorSequenceKeypoint.new(
				1, Color3.fromRGB(22, 22, 22)
			)
		}),

		Lifetime = NumberRange.new(2.8, CONFIG.SmokeDuration),
		Speed = NumberRange.new(10, 26),
		Size = sizeSequence(5, 18, 26),
		Transparency = transparencySequence(0.15, 0.35, 1),

		Acceleration = Vector3.new(0, 16, 0),
		Drag = 3,
		Count = 95
	})

	-- Polvo

	makeEmitter(attachment, {
		Texture = "rbxasset://textures/particles/smoke_main.dds",

		Color = ColorSequence.new(
			Color3.fromRGB(155, 135, 110)
		),

		Lifetime = NumberRange.new(1.1, 2.5),
		Speed = NumberRange.new(18, 40),
		Size = sizeSequence(4, 12, 18),
		Transparency = transparencySequence(0.2, 0.38, 1),

		Acceleration = Vector3.new(0, 4, 0),
		Drag = 5,
		Count = 95
	})

	-- Chispas

	makeEmitter(attachment, {
		Texture = "rbxasset://textures/particles/sparkles_main.dds",

		Color = ColorSequence.new(
			Color3.fromRGB(255, 205, 95)
		),

		Lifetime = NumberRange.new(0.22, 0.95),
		Speed = NumberRange.new(25, 70),
		Size = sizeSequence(0.25, 0.8, 0),
		Transparency = transparencySequence(0, 0.15, 1),

		Acceleration = Vector3.new(0, -28, 0),
		LightEmission = 1,
		Count = 90
	})

	-- Columna de humo

	local column = makeEmitter(attachment, {
		Texture = "rbxasset://textures/particles/smoke_main.dds",

		Color = ColorSequence.new({
			ColorSequenceKeypoint.new(
				0, Color3.fromRGB(65, 60, 55)
			),
			ColorSequenceKeypoint.new(
				1, Color3.fromRGB(20, 20, 20)
			)
		}),

		Lifetime = NumberRange.new(3.6, 6.2),
		Speed = NumberRange.new(8, 18),
		Size = sizeSequence(6, 15, 22),
		Transparency = transparencySequence(0.25, 0.4, 1),

		Acceleration = Vector3.new(0, 24, 0),
		Count = 60
	})

	column.SpreadAngle = Vector2.new(25, 25)

	Debris:AddItem(holder, CONFIG.SmokeDuration + 2)
end

-- ======================================
-- EFECTOS DE DISPARO
-- ======================================

local function muzzleVFX(position, direction)
	local flash = makePart(
		"RPG_MuzzleFlash",
		position,
		Vector3.one,
		Color3.fromRGB(255, 190, 70),
		Enum.Material.Neon
	)

	flash.Shape = Enum.PartType.Ball
	flash.Transparency = 0.15

	tween(flash, 0.13, {
		Size = Vector3.one * 8,
		Transparency = 1
	})

	Debris:AddItem(flash, 0.2)

	local holder = makePart(
		"RPG_MuzzleSmoke",
		position,
		Vector3.one * 0.2,
		Color3.new(1, 1, 1),
		Enum.Material.SmoothPlastic
	)

	holder.Transparency = 1

	local attachment = Instance.new("Attachment")
	attachment.Parent = holder

	makeEmitter(attachment, {
		Texture = "rbxasset://textures/particles/smoke_main.dds",

		Color = ColorSequence.new(
			Color3.fromRGB(170, 160, 145)
		),

		Lifetime = NumberRange.new(0.7, 1.6),
		Speed = NumberRange.new(5, 15),
		Size = sizeSequence(2, 5, 8),
		Transparency = transparencySequence(0.18, 0.4, 1),

		Acceleration = -direction * 8 + Vector3.new(0, 6, 0),
		Drag = 2,
		Count = 40
	})

	Debris:AddItem(holder, 2)
end

local function rearSmokeVFX(position, direction)
	local holder = makePart(
		"RPG_Backblast",
		position,
		Vector3.one * 0.2,
		Color3.new(1, 1, 1),
		Enum.Material.SmoothPlastic
	)

	holder.Transparency = 1

	local attachment = Instance.new("Attachment")
	attachment.Parent = holder

	local smoke = makeEmitter(attachment, {
		Texture = "rbxasset://textures/particles/smoke_main.dds",

		Color = ColorSequence.new(
			Color3.fromRGB(150, 140, 128)
		),

		Lifetime = NumberRange.new(0.9, 2.1),
		Speed = NumberRange.new(10, 24),
		Size = sizeSequence(3, 7, 13),
		Transparency = transparencySequence(0.15, 0.35, 1),

		Acceleration = direction * 26 + Vector3.new(0, 5, 0),
		Drag = 2,
		Count = 55
	})

	smoke.Drag = 3

	makeEmitter(attachment, {
		Texture = "rbxasset://textures/particles/fire_main.dds",

		Color = ColorSequence.new(
			Color3.fromRGB(255, 155, 35)
		),

		Lifetime = NumberRange.new(0.08, 0.18),
		Speed = NumberRange.new(8, 18),
		Size = sizeSequence(2, 4, 0),
		Transparency = transparencySequence(0.05, 0.15, 1),

		Acceleration = direction * 18,
		LightEmission = 1,
		Count = 25
	})

	Debris:AddItem(holder, 2.5)
end

-- ======================================
-- DAÑO
-- ======================================

local function damageExplosion(position, shooter)
	local overlap = OverlapParams.new()
	overlap.FilterType = Enum.RaycastFilterType.Exclude
	overlap.FilterDescendantsInstances = {shooter}

	local parts = workspace:GetPartBoundsInRadius(
		position,
		CONFIG.ExplosionRadius,
		overlap
	)

	local hit = {}

	for _, part in parts do
		local model = part:FindFirstAncestorOfClass("Model")

		if not model or hit[model] then
			continue
		end

		local humanoid = model:FindFirstChildOfClass("Humanoid")
		local root = model:FindFirstChild("HumanoidRootPart")

		if not humanoid or not root or humanoid.Health <= 0 then
			continue
		end

		hit[model] = true

		local offset = root.Position - position
		local distance = offset.Magnitude

		if distance > CONFIG.ExplosionRadius then
			continue
		end

		local rayParams = RaycastParams.new()
		rayParams.FilterType = Enum.RaycastFilterType.Exclude
		rayParams.FilterDescendantsInstances = {shooter}

		local obstruction = workspace:Raycast(
			position,
			offset,
			rayParams
		)

		if obstruction
			and not obstruction.Instance:IsDescendantOf(model) then
			continue
		end

		local factor = 1 - distance / CONFIG.ExplosionRadius
		local damage = CONFIG.Damage * (0.2 + 0.8 * factor)

		-- En el juego, el daño lo decide DamageService (reglas del modo, equipos...)
		if DamageService then
			DamageService.Apply(Players:GetPlayerFromCharacter(shooter), model, damage, {
				Source = tool:GetAttribute("WeaponName") or "Bazuca",
				Knockback = CONFIG.Knockback * factor,
				From = position,
			})
			continue
		end

		humanoid:TakeDamage(damage)

		local direction = distance > 0.01
			and offset.Unit
			or Vector3.yAxis

		local impulse = (
			direction * CONFIG.Knockback * factor
				+ Vector3.new(0, 15 * factor, 0)
		) * root.AssemblyMass

		root:ApplyImpulse(impulse)
	end
end

local function explode(position, shooter, rocketId)
	if NoiseService then
		NoiseService.Emit("Explosion", position, Players:GetPlayerFromCharacter(shooter))
	end
	damageExplosion(position, shooter)
	-- Efecto, sonido y sacudida en cada cliente (y quita su cohete)
	fxEvent:FireAllClients("Explosion", position, 1, rocketId)
end

-- ======================================
-- MODELO DEL PROYECTIL
-- ======================================

local function makeProjectile(origin, direction)
	-- El Core controla el pivote.
	-- Siempre se crea en el lugar correcto.

	local projectile = Instance.new("Model")
	projectile.Name = "RPG_Projectile"

	local core = Instance.new("Part")
	core.Name = "Core"
	core.Size = Vector3.new(0.2, 0.2, 0.2)
	core.Transparency = 1
	core.Anchored = true
	core.CanCollide = false
	core.CanTouch = false
	core.CanQuery = false

	core.CFrame = CFrame.lookAt(
		origin,
		origin + direction
	)

	core.Parent = projectile
	projectile.PrimaryPart = core

	-- Clonar geometría del cohete real.

	if rocketVisual then
		local reference = rocketVisual:IsA("Model")
			and rocketVisual:GetPivot()
			or rocketVisual.CFrame

		for _, source in getParts(rocketVisual) do
			local oldArchivable = source.Archivable
			source.Archivable = true

			local clone = source:Clone()

			source.Archivable = oldArchivable

			if clone then
				-- Eliminar conexiones y scripts copiados.

				for _, descendant in clone:GetDescendants() do
					if descendant:IsA("JointInstance")
						or descendant:IsA("WeldConstraint")
						or descendant:IsA("Constraint")
						or descendant:IsA("Script")
						or descendant:IsA("LocalScript") then

						descendant:Destroy()
					end
				end

				clone.Anchored = true
				clone.CanCollide = false
				clone.CanTouch = false
				clone.CanQuery = false

				clone.Transparency =
					originalTransparency[source] or 0

				-- Transformación relativa al cohete original.
				-- La rotación visual se aplica solamente aquí.

				local relative = reference:ToObjectSpace(
					source.CFrame
				)

				clone.CFrame =
					core.CFrame
					* ROCKET_ROTATION
					* relative

				clone.Parent = projectile
			end
		end
	else
		-- Fallback cuando no existe RocketVisual.

		local fallback = Instance.new("Part")
		fallback.Name = "Rocket"
		fallback.Size = Vector3.new(0.5, 0.5, 2)
		fallback.Color = Color3.fromRGB(85, 90, 75)
		fallback.Material = Enum.Material.Metal
		fallback.Anchored = true
		fallback.CanCollide = false
		fallback.CanTouch = false
		fallback.CanQuery = false
		fallback.CFrame = core.CFrame
		fallback.Parent = projectile
	end

	projectile.Parent = workspace

	return projectile, core
end

-- ======================================
-- TRAIL DEL COHETE
-- ======================================

local function addRocketTrail(core)
	-- Todos los efectos van dentro del Core.
	-- No se crean piezas en (0, 0, 0).

	local rearAttachment = Instance.new("Attachment")
	rearAttachment.Name = "RocketRear"
	rearAttachment.Position = Vector3.new(0, 0, 1.2)
	rearAttachment.Parent = core

	local frontAttachment = Instance.new("Attachment")
	frontAttachment.Name = "RocketFront"
	frontAttachment.Position = Vector3.new(0, 0, -1.2)
	frontAttachment.Parent = core

	-- Estela luminosa

	local trail = Instance.new("Trail")
	trail.Attachment0 = rearAttachment
	trail.Attachment1 = frontAttachment

	trail.Lifetime = 0.18
	trail.MinLength = 0.05
	trail.FaceCamera = true
	trail.LightEmission = 1

	trail.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(
			0, Color3.fromRGB(255, 190, 70)
		),
		ColorSequenceKeypoint.new(
			0.6, Color3.fromRGB(255, 110, 30)
		),
		ColorSequenceKeypoint.new(
			1, Color3.fromRGB(110, 110, 110)
		)
	})

	trail.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.1),
		NumberSequenceKeypoint.new(1, 1)
	})

	trail.WidthScale = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1.5),
		NumberSequenceKeypoint.new(1, 0)
	})

	trail.Parent = core

	-- Llama del motor

	local flame = Instance.new("ParticleEmitter")
	flame.Texture = "rbxasset://textures/particles/fire_main.dds"

	flame.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(
			0, Color3.fromRGB(255, 220, 120)
		),
		ColorSequenceKeypoint.new(
			0.5, Color3.fromRGB(255, 145, 30)
		),
		ColorSequenceKeypoint.new(
			1, Color3.fromRGB(255, 80, 20)
		)
	})

	flame.Rate = CONFIG.TrailFlameRate
	flame.Lifetime = NumberRange.new(0.08, 0.2)
	flame.Speed = NumberRange.new(3, 10)

	flame.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1.5),
		NumberSequenceKeypoint.new(1, 0)
	})

	flame.LightEmission = 1
	flame.Parent = rearAttachment

	-- Humo continuo

	local smoke = Instance.new("ParticleEmitter")
	smoke.Texture = "rbxasset://textures/particles/smoke_main.dds"

	smoke.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(
			0, Color3.fromRGB(150, 145, 140)
		),
		ColorSequenceKeypoint.new(
			1, Color3.fromRGB(80, 80, 80)
		)
	})

	smoke.Rate = CONFIG.TrailSmokeRate
	smoke.Lifetime = NumberRange.new(0.5, 1.2)
	smoke.Speed = NumberRange.new(1, 5)

	smoke.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.5, 2.8),
		NumberSequenceKeypoint.new(1, 4.5)
	})

	smoke.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.2),
		NumberSequenceKeypoint.new(1, 1)
	})

	smoke.Parent = rearAttachment

	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(255, 140, 40)
	light.Brightness = 2.5
	light.Range = 12
	light.Parent = core
end

-- ======================================
-- VUELO DEL PROYECTIL
-- ======================================

local function fireProjectile(origin, direction, shooter)
	-- El cohete solo existe en los clientes: aquí se simula la trayectoria sin piezas
	local rocketId = shotSequence * 1000 + (shooter and Players:GetPlayerFromCharacter(shooter) and Players:GetPlayerFromCharacter(shooter).UserId % 1000 or 0)
	fxEvent:FireAllClients("Rocket", rocketId, origin, direction * CONFIG.RocketSpeed, CONFIG.GravityMultiplier, CONFIG.MaxLifetime)

	local position = origin
	local velocity = direction * CONFIG.RocketSpeed

	local traveled = 0
	local elapsed = 0
	local finished = false
	local connection

	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = {shooter}
	params.IgnoreWater = true

	local function finish(hitPosition, detonate)
		if finished then return end
		finished = true

		if connection then
			connection:Disconnect()
		end

		if detonate then
			explode(hitPosition, shooter, rocketId)
		else
			fxEvent:FireAllClients("RocketEnd", rocketId)
		end
	end

	connection = RunService.Heartbeat:Connect(function(dt)
		if finished then return end

		elapsed += dt

		if elapsed >= CONFIG.MaxLifetime then
			finish(position, false)
			return
		end

		local gravity = Vector3.new(
			0,
			-workspace.Gravity * CONFIG.GravityMultiplier,
			0
		)

		local displacement =
			velocity * dt
			+ gravity * (0.5 * dt * dt)

		local result = workspace:Raycast(
			position,
			displacement,
			params
		)

		if result then
			finish(result.Position, true)
			return
		end

		position += displacement
		traveled += displacement.Magnitude
		velocity += gravity * dt


		if traveled >= CONFIG.MaxDistance then
			finish(position, false)
		end
	end)
end

-- ======================================
-- CONTROL DEL ARMA
-- ======================================

tool:SetAttribute("Cooldown", CONFIG.Cooldown)
tool:SetAttribute("Ready", true)
tool:SetAttribute("CooldownRemaining", 0)

event.OnServerEvent:Connect(function(player, action, target)
	if action ~= "Fire" then return end
	if not validVector(target) then return end

	local character = player.Character

	if not character or tool.Parent ~= character then
		return
	end

	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local root = character:FindFirstChild("HumanoidRootPart")

	if not humanoid or humanoid.Health <= 0 or not root then
		return
	end

	local now = os.clock()

	if now - lastShot < CONFIG.Cooldown then
		return
	end

	local origin = getMuzzlePosition()

	if (origin - root.Position).Magnitude > 12 then
		return
	end

	local difference = target - origin

	if difference.Magnitude < 2 then
		return
	end

	local direction = difference.Unit

	if root.CFrame.LookVector:Dot(direction) < -0.5 then
		return
	end

	-- Evitar disparos a través de paredes cercanas.

	local muzzleParams = RaycastParams.new()
	muzzleParams.FilterType = Enum.RaycastFilterType.Exclude
	muzzleParams.FilterDescendantsInstances = {character}

	local obstruction = workspace:Raycast(
		root.Position,
		origin - root.Position,
		muzzleParams
	)

	if obstruction then
		return
	end

	lastShot = now
	shotSequence += 1

	local currentShot = shotSequence

	tool:SetAttribute("Ready", false)
	tool:SetAttribute("CooldownRemaining", CONFIG.Cooldown)

	-- La bala desaparece del lanzador.

	setRocketVisible(false)

	event:FireClient(player, "Fired")

	playWorldSound("FireSound", origin)
	if NoiseService then
		NoiseService.Emit("Gunshot", origin, player)
	end

	-- Efectos delante y detrás del RPG.

	-- (el fogonazo y el humo de salida van con el cohete en los clientes)

	-- Proyectil desde Muzzle.

	fireProjectile(origin, direction, character)

	-- Recuperación visual del cohete.

	task.delay(CONFIG.Cooldown, function()
		if currentShot ~= shotSequence then
			return
		end

		if not tool.Parent then
			return
		end

		setRocketVisible(true)

		tool:SetAttribute("Ready", true)
		tool:SetAttribute("CooldownRemaining", 0)
	end)
end)
