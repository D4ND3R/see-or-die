--!strict
--[[
	GroundFx
	Tipo: ModuleScript (cliente)
	Ruta: ReplicatedStorage > Shared > Controllers > GroundFx

	Rocas que salen del suelo (pisotones, terremoto, explosiones, embestidas). Todo es
	local de cada cliente: el servidor no crea ni replica piezas (EffectsConfig > Ground lo
	pide por EffectService, y ExplosionFxClient para el RPG y la autodestrucción).

	Mejoras respecto al módulo original:
	  · Las rocas copian el material y el color del suelo que hay debajo (también Terrain),
	    con un poco de variación, y se orientan según la pendiente.
	  · Salen del suelo con una animación (onda desde el centro), se quedan y se hunden
	    encogiéndose. Antes aparecían de golpe y nunca se limpiaba la conexión Heartbeat.
	  · Escombros que saltan por los aires con una parábola propia (un solo bucle para
	    todos, sin física: no empujan a nadie ni cuestan red).
	  · Límite de piezas vivas, no se dibuja lejos de la cámara y respeta Ajustes >
	    Efectos visuales (VfxController).

	API
	  GroundFx.Crater(position, options?)    anillo(s) de rocas alrededor de un punto
	      Radius (8) · Rings (1) · Rocks (según el radio) · Size (1.5) · Duration (2.2)
	      Debris (0: escombros que saltan) · DebrisPower (1) · Dust (true)
	  GroundFx.Trail(part, options?)         rocas a los lados de una pieza que se mueve
	      Time (0.4: cuánto la sigue) · Spacing (2.6) · Width (2.4) · Size (1.1) · Life (1.5)
	  GroundFx.Debris(position, count, power?, size?)
	  GroundFx.Play(spec, target)            spec de EffectsConfig: { Type = "Crater" | "Trail" | "Debris", ... }
	  GroundFx.FromEffect(name, target)      el Ground de EffectsConfig[name]
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local EffectsConfig = require(ReplicatedStorage:WaitForChild("Settings"):WaitForChild("EffectsConfig")) :: any
local VfxController = require(script.Parent:WaitForChild("VfxController")) :: any

local GroundFx = {}

local MAX_PARTS = 260 -- piezas vivas a la vez (rocas + escombros)
local MAX_DISTANCE = 380 -- no se dibuja más lejos de la cámara
local GRAVITY = 110
local FALLBACK_MATERIAL = Enum.Material.Slate
local FALLBACK_COLOR = Color3.fromRGB(108, 104, 98)
-- Materiales del suelo que no quedan bien en una roca
local BAD_MATERIALS = {
	[Enum.Material.Glass] = true,
	[Enum.Material.Neon] = true,
	[Enum.Material.ForceField] = true,
	[Enum.Material.Water] = true,
	[Enum.Material.Air] = true,
}

local random = Random.new()
local alive = 0
local folder: Folder? = nil

local function getFolder(): Folder
	local current = folder
	if current and current.Parent then
		return current
	end
	local created = Instance.new("Folder")
	created.Name = "GroundFx_Local"
	created.Parent = workspace
	folder = created
	return created
end

local function enabled(): boolean
	return VfxController.IsEnabled == nil or VfxController.IsEnabled()
end

local function nearCamera(position: Vector3): boolean
	local camera = workspace.CurrentCamera
	return camera ~= nil and (camera.CFrame.Position - position).Magnitude <= MAX_DISTANCE
end

-- Lo que no es suelo: personajes, otros efectos, objetos de habilidades
local function ignoreList(): { Instance }
	local list: { Instance } = { getFolder() }
	for _, player in Players:GetPlayers() do
		if player.Character then
			table.insert(list, player.Character)
		end
	end
	for _, name in { "AbilityObjects", "Tracers_Local", "WorldFx_Local", "LocalFootprints" } do
		local item = workspace:FindFirstChild(name)
		if item then
			table.insert(list, item)
		end
	end
	return list
end

type Ground = { Position: Vector3, Normal: Vector3, Material: Enum.Material, Color: Color3 }

local function findGround(position: Vector3, ignore: { Instance }, depth: number?): Ground?
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = ignore
	params.RespectCanCollide = true
	params.IgnoreWater = true
	local hit = workspace:Raycast(position + Vector3.new(0, 3, 0), Vector3.new(0, -(depth or 14) - 3, 0), params)
	if not hit then
		return nil
	end
	local material = hit.Material
	local color: Color3
	if hit.Instance:IsA("Terrain") then
		local ok, terrainColor = pcall(function()
			return (hit.Instance :: Terrain):GetMaterialColor(material)
		end)
		color = if ok then terrainColor else FALLBACK_COLOR
	elseif hit.Instance:IsA("BasePart") then
		color = (hit.Instance :: BasePart).Color
	else
		color = FALLBACK_COLOR
	end
	if BAD_MATERIALS[material] then
		material = FALLBACK_MATERIAL
		color = FALLBACK_COLOR
	end
	return { Position = hit.Position, Normal = hit.Normal, Material = material, Color = color }
end

local function vary(color: Color3, amount: number): Color3
	local h, s, v = color:ToHSV()
	return Color3.fromHSV(h, s, math.clamp(v * (1 + random:NextNumber(-amount, amount)), 0, 1))
end

local function newRock(ground: Ground, size: Vector3): Part?
	if alive >= MAX_PARTS then
		return nil
	end
	alive += 1
	local rock = Instance.new("Part")
	rock.Name = "Rock"
	rock.Size = size
	rock.Material = ground.Material
	rock.Color = vary(ground.Color, 0.18)
	rock.Anchored = true
	rock.CanCollide = false
	rock.CanQuery = false
	rock.CanTouch = false
	rock.CastShadow = true
	rock.TopSurface = Enum.SurfaceType.Smooth
	rock.BottomSurface = Enum.SurfaceType.Smooth
	rock.Destroying:Connect(function()
		alive -= 1
	end)
	return rock
end

local function tween(instance: Instance, seconds: number, goal: { [string]: any }, style: Enum.EasingStyle?, direction: Enum.EasingDirection?)
	TweenService:Create(instance, TweenInfo.new(seconds, style or Enum.EasingStyle.Quad, direction or Enum.EasingDirection.Out), goal):Play()
end

-- Sale del suelo (delay s después), se queda life s y se hunde encogiéndose
local function animateRock(rock: Part, final: CFrame, normal: Vector3, delay: number, life: number)
	local sink = rock.Size.Y * 0.9 + 0.4
	local hidden = final - normal * sink
	rock.CFrame = hidden
	rock.Parent = getFolder()
	task.delay(delay, function()
		if not rock.Parent then
			return
		end
		tween(rock, 0.22, { CFrame = final }, Enum.EasingStyle.Back)
		task.delay(0.22 + life, function()
			if not rock.Parent then
				return
			end
			local out = 0.6 + random:NextNumber(0, 0.35)
			tween(rock, out, { CFrame = hidden, Size = rock.Size * 0.55 }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
			task.delay(out + 0.05, function()
				rock:Destroy()
			end)
		end)
	end)
end

-- Base orientada a la pendiente del suelo
local function surfaceFrame(position: Vector3, normal: Vector3, yaw: number): CFrame
	local up = if normal.Magnitude > 0.1 then normal.Unit else Vector3.yAxis
	local forward = (CFrame.Angles(0, yaw, 0).LookVector)
	local right = forward:Cross(up)
	if right.Magnitude < 0.05 then
		right = Vector3.xAxis
	end
	right = right.Unit
	forward = up:Cross(right).Unit
	return CFrame.fromMatrix(position, right, up, -forward)
end

--------------------------------------------------------------------------------
-- Escombros (parábola propia, un solo bucle)
--------------------------------------------------------------------------------
type Flying = { Part: Part, Origin: Vector3, Velocity: Vector3, Spin: Vector3, Rotation: CFrame, Born: number, FloorY: number, Landed: boolean }
local flying: { Flying } = {}
local flyingConnection: RBXScriptConnection? = nil

local function stepDebris()
	local now = os.clock()
	for index = #flying, 1, -1 do
		local item = flying[index]
		local part = item.Part
		if not part.Parent then
			table.remove(flying, index)
			continue
		end
		if item.Landed then
			continue
		end
		local t = now - item.Born
		local position = item.Origin + item.Velocity * t + Vector3.new(0, -0.5 * GRAVITY * t * t, 0)
		local halfHeight = part.Size.Y * 0.5
		if position.Y <= item.FloorY + halfHeight and t > 0.05 then
			-- Al caer se queda un momento en el suelo y se hunde
			item.Landed = true
			position = Vector3.new(position.X, item.FloorY + halfHeight * 0.6, position.Z)
			part.CFrame = CFrame.new(position) * item.Rotation
			task.delay(0.7 + random:NextNumber(0, 0.6), function()
				if part.Parent then
					tween(part, 0.5, { Size = part.Size * 0.2, CFrame = part.CFrame - Vector3.new(0, halfHeight, 0) }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
					task.delay(0.55, function()
						part:Destroy()
					end)
				end
			end)
			continue
		end
		local spin = item.Spin * t
		part.CFrame = CFrame.new(position) * item.Rotation * CFrame.Angles(spin.X, spin.Y, spin.Z)
		if t > 4 then
			part:Destroy()
		end
	end
	if #flying == 0 and flyingConnection then
		flyingConnection:Disconnect()
		flyingConnection = nil
	end
end

function GroundFx.Debris(position: Vector3, count: number, power: number?, size: number?, groundInfo: Ground?)
	if not enabled() or not nearCamera(position) or count <= 0 then
		return
	end
	local ground = groundInfo or findGround(position, ignoreList())
	if not ground then
		return
	end
	local strength = power or 1
	local base = size or 0.8
	for _ = 1, count do
		local edge = base * random:NextNumber(0.5, 1.2)
		local rock = newRock(ground, Vector3.new(edge, edge * random:NextNumber(0.6, 1), edge * random:NextNumber(0.7, 1.1)))
		if not rock then
			break
		end
		local angle = random:NextNumber(0, math.pi * 2)
		local outward = random:NextNumber(10, 26) * strength
		local up = random:NextNumber(26, 46) * math.sqrt(strength)
		local origin = ground.Position + Vector3.new(math.cos(angle), 0, math.sin(angle)) * random:NextNumber(0.5, 2.5) * strength + Vector3.new(0, edge, 0)
		local rotation = CFrame.Angles(random:NextNumber(0, 6.28), random:NextNumber(0, 6.28), random:NextNumber(0, 6.28))
		rock.CFrame = CFrame.new(origin) * rotation
		rock.Parent = getFolder()
		table.insert(flying, {
			Part = rock,
			Origin = origin,
			Velocity = Vector3.new(math.cos(angle) * outward, up, math.sin(angle) * outward),
			Spin = Vector3.new(random:NextNumber(-9, 9), random:NextNumber(-9, 9), random:NextNumber(-9, 9)),
			Rotation = rotation,
			Born = os.clock(),
			FloorY = ground.Position.Y,
			Landed = false,
		})
	end
	if not flyingConnection and #flying > 0 then
		flyingConnection = RunService.Heartbeat:Connect(stepDebris)
	end
end

--------------------------------------------------------------------------------
-- Cráter
--------------------------------------------------------------------------------
export type CraterOptions = {
	Radius: number?,
	Rings: number?,
	Rocks: number?,
	Size: number?,
	Duration: number?,
	Debris: number?,
	DebrisPower: number?,
	Dust: boolean?,
}

function GroundFx.Crater(position: Vector3, options: CraterOptions?)
	if not enabled() or not nearCamera(position) then
		return
	end
	local opts: CraterOptions = options or {}
	local ignore = ignoreList()
	local center = findGround(position, ignore)
	if not center then
		return
	end
	local radius = opts.Radius or 8
	local rings = math.clamp(opts.Rings or 1, 1, 3)
	local size = opts.Size or 1.5
	local life = opts.Duration or 2.2
	for ring = 1, rings do
		local ringRadius = radius * (if rings == 1 then 1 else 0.55 + 0.45 * (ring - 1) / (rings - 1))
		-- Una roca cada ~2 studs de circunferencia (o las que digan las opciones)
		local count = opts.Rocks or math.clamp(math.floor(2 * math.pi * ringRadius / (size * 1.7)), 6, 30)
		if rings > 1 and opts.Rocks then
			count = math.max(6, math.floor(count * ringRadius / radius))
		end
		local offset = random:NextNumber(0, math.pi * 2)
		local ringSize = size * (1.15 - 0.3 * (ring - 1) / math.max(rings - 1, 1))
		for index = 1, count do
			local angle = offset + (index / count) * math.pi * 2 + random:NextNumber(-0.12, 0.12)
			local direction = Vector3.new(math.cos(angle), 0, math.sin(angle))
			local spot = center.Position + direction * ringRadius * random:NextNumber(0.9, 1.08)
			-- Cada roca busca su propio suelo (escaleras, pendientes); si no hay, no sale
			local ground = findGround(spot + Vector3.new(0, 2, 0), ignore, 8)
			if not ground or math.abs(ground.Position.Y - center.Position.Y) > 5 then
				continue
			end
			local edge = ringSize * random:NextNumber(0.75, 1.3)
			local rock = newRock(ground, Vector3.new(edge * random:NextNumber(0.9, 1.4), edge * random:NextNumber(0.8, 1.5), edge * random:NextNumber(0.7, 1.1)))
			if not rock then
				break
			end
			-- Inclinadas hacia fuera, como si el golpe las levantara
			local base = surfaceFrame(ground.Position, ground.Normal, -angle + math.pi / 2)
			local final = base
				* CFrame.new(0, rock.Size.Y * 0.32, 0)
				* CFrame.Angles(math.rad(random:NextNumber(18, 42)), random:NextNumber(-0.4, 0.4), math.rad(random:NextNumber(-12, 12)))
			local delay = (ring - 1) * 0.07 + (ringRadius / math.max(radius, 1)) * 0.06 + random:NextNumber(0, 0.04)
			animateRock(rock, final, ground.Normal, delay, life + random:NextNumber(-0.25, 0.35))
		end
	end
	if opts.Dust ~= false and VfxController.Has and VfxController.Has("LandingDust") then
		VfxController.Play("LandingDust", center.Position, { Scale = math.clamp(radius / 5, 0.8, 4) })
	end
	if (opts.Debris or 0) > 0 then
		GroundFx.Debris(center.Position, opts.Debris :: number, opts.DebrisPower or math.clamp(radius / 10, 0.6, 1.8), size * 0.55, center)
	end
end

--------------------------------------------------------------------------------
-- Rastro (embestidas, cargas)
--------------------------------------------------------------------------------
export type TrailOptions = {
	Time: number?,
	Spacing: number?,
	Width: number?,
	Size: number?,
	Life: number?,
}

function GroundFx.Trail(part: BasePart, options: TrailOptions?)
	if not enabled() or not nearCamera(part.Position) then
		return
	end
	local opts: TrailOptions = options or {}
	local endTime = os.clock() + (opts.Time or 0.4)
	local spacing = opts.Spacing or 2.6
	local width = opts.Width or 2.4
	local size = opts.Size or 1.1
	local life = opts.Life or 1.5
	local ignore = ignoreList()
	local last: Vector3? = nil
	local step = 0
	local connection: RBXScriptConnection
	connection = RunService.Heartbeat:Connect(function()
		if os.clock() > endTime or not part.Parent then
			connection:Disconnect()
			return
		end
		local position = part.Position
		local previous = last
		if previous and (Vector3.new(position.X - previous.X, 0, position.Z - previous.Z)).Magnitude < spacing then
			return
		end
		local direction = if previous then Vector3.new(position.X - previous.X, 0, position.Z - previous.Z) else part.CFrame.LookVector
		last = position
		local flat = Vector3.new(direction.X, 0, direction.Z)
		if flat.Magnitude < 0.01 then
			return
		end
		flat = flat.Unit
		local right = flat:Cross(Vector3.yAxis).Unit
		step += 1
		-- Las rocas crecen a medida que avanza (como en el módulo original, con tope)
		local grow = math.min(1 + step * 0.12, 1.8)
		for _, side in { -1, 1 } do
			local spot = position + right * side * width * random:NextNumber(0.85, 1.15)
			local ground = findGround(spot, ignore, 10)
			if not ground then
				continue
			end
			local edge = size * grow * random:NextNumber(0.8, 1.2)
			local rock = newRock(ground, Vector3.new(edge, edge * random:NextNumber(0.9, 1.4), edge * random:NextNumber(0.8, 1.2)))
			if not rock then
				return
			end
			local base = surfaceFrame(ground.Position, ground.Normal, math.atan2(-flat.X, -flat.Z))
			local final = base
				* CFrame.new(0, rock.Size.Y * 0.3, 0)
				* CFrame.Angles(math.rad(random:NextNumber(-25, -10)), 0, math.rad(side * random:NextNumber(15, 35)))
			animateRock(rock, final, ground.Normal, 0, life + random:NextNumber(-0.2, 0.3))
		end
	end)
end

--------------------------------------------------------------------------------
-- Desde la configuración
--------------------------------------------------------------------------------
function GroundFx.Play(spec: any, target: Vector3 | BasePart)
	if type(spec) ~= "table" then
		return
	end
	local position = if typeof(target) == "Vector3" then target else (target :: BasePart).Position
	if spec.Type == "Trail" then
		if typeof(target) == "Instance" then
			GroundFx.Trail(target :: BasePart, spec)
		end
	elseif spec.Type == "Debris" then
		GroundFx.Debris(position, spec.Count or 8, spec.Power, spec.Size)
	else
		GroundFx.Crater(position, spec)
	end
end

function GroundFx.FromEffect(name: string, target: Vector3 | BasePart)
	local effect = EffectsConfig[name]
	if effect and effect.Ground then
		GroundFx.Play(effect.Ground, target)
	end
end

return GroundFx
