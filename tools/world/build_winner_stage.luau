--[[
	build_winner_stage.luau
	Se ejecuta en Studio (execute_luau, modo Edit). Rehace Workspace > WinnerStage (el
	escenario de la cinemática de los ganadores) en el mismo sitio:
	  · Plataforma redonda con aro de neón y pasarela roja hacia la cámara.
	  · Podio 1/2/3 (oro, plata, bronce) con números y bordes de neón: Pads > Pad1..Pad3;
	    Pad4..Pad8 son pedestales bajos a los lados (para más de 3 ganadores).
	  · Pared curva de fondo con el cartel "WINNERS!", columnas con orbes de luz,
	    globos y focos sobre una estructura (Spotlights > Spot1..Spot4, cada uno con
	    SpotLight y un haz de luz: CutsceneClient los mueve durante la cinemática).
	  · FireworkPoints: desde dónde salen los fuegos artificiales.
	  · Confetti: emisor de confeti encima del podio (lo activa CutsceneClient).
	  · CameraStart / CameraEnd: se mantienen (plano general inicial y final).
	Todo es editable en Studio; los nombres de arriba los usan CutsceneService y
	CutsceneClient. La versión anterior queda en ServerStorage > UiBackups.
]]

local old = workspace:FindFirstChild("WinnerStage")
assert(old, "Falta Workspace > WinnerStage")
-- Origen: el centro del suelo actual, a la altura de su cara de arriba
-- (las versiones nuevas lo guardan en el atributo Origin; la antigua era un Part plano)
local floor = old:FindFirstChild("Floor")
local savedOrigin = old:GetAttribute("Origin")
local originPosition = if typeof(savedOrigin) == "Vector3" then savedOrigin
	elseif floor and floor:IsA("BasePart") then floor.Position + Vector3.new(0, floor.Size.Y / 2, 0)
	else old:GetPivot().Position
local O = CFrame.new(originPosition)

local backups = game.ServerStorage:FindFirstChild("UiBackups") or Instance.new("Folder")
backups.Name = "UiBackups"
backups.Parent = game.ServerStorage
if not backups:FindFirstChild("WinnerStage_antes") then
	local copy = old:Clone()
	copy.Name = "WinnerStage_antes"
	copy.Parent = backups
end

local stage = Instance.new("Model")
stage.Name = "WinnerStage"

local NAVY = Color3.fromRGB(22, 26, 58)
local GOLD = Color3.fromRGB(255, 200, 50)
local LUCKIEST = Font.new("rbxasset://fonts/families/LuckiestGuy.json")

local function part(name: string, parent: Instance, props: { [string]: any }): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.CanCollide = true
	p.CanTouch = false
	p.CanQuery = false
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Material = Enum.Material.SmoothPlastic
	for key, value in props do
		(p :: any)[key] = value
	end
	p.Parent = parent
	return p
end

-- Posición local (x derecha, y arriba, z hacia el fondo) -> CFrame del mundo
local function at(x: number, y: number, z: number, rotation: CFrame?): CFrame
	return O * CFrame.new(x, y, z) * (rotation or CFrame.identity)
end

local function folder(name: string): Folder
	local f = Instance.new("Folder")
	f.Name = name
	f.Parent = stage
	return f
end

local function surfaceText(target: BasePart, face: Enum.NormalId, text: string, color: Color3, strokeColor: Color3)
	local gui = Instance.new("SurfaceGui")
	gui.Name = "Label"
	gui.Face = face
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 40
	gui.LightInfluence = 0
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.FontFace = LUCKIEST
	label.Text = text
	label.TextScaled = true
	label.TextColor3 = color
	label.Parent = gui
	local stroke = Instance.new("UIStroke")
	stroke.Color = strokeColor
	stroke.Thickness = 6
	stroke.Parent = label
	gui.Parent = target
	return label
end

--------------------------------------------------------------------------------
-- Plataforma
--------------------------------------------------------------------------------
local base = folder("Base")
local CYL = CFrame.Angles(0, 0, math.rad(90)) -- los cilindros de Roblox van a lo largo del eje X
part("Floor", base, { Shape = Enum.PartType.Cylinder, Size = Vector3.new(2, 56, 56), CFrame = at(0, -1, 4, CYL), Color = Color3.fromRGB(70, 40, 130) })
part("FloorTop", base, { Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.2, 48, 48), CFrame = at(0, 0.05, 4, CYL), Color = Color3.fromRGB(110, 70, 190), CanCollide = false })
part("Ring", base, { Shape = Enum.PartType.Cylinder, Size = Vector3.new(1.2, 58, 58), CFrame = at(0, -1.5, 4, CYL), Color = Color3.fromRGB(255, 80, 200), Material = Enum.Material.Neon, CanCollide = false })
part("Step", base, { Shape = Enum.PartType.Cylinder, Size = Vector3.new(1, 62, 62), CFrame = at(0, -2.4, 4, CYL), Color = Color3.fromRGB(45, 25, 90) })
-- Pasarela roja hacia la cámara con bordes dorados
part("Carpet", base, { Size = Vector3.new(9, 0.25, 30), CFrame = at(0, 0.15, -12), Color = Color3.fromRGB(205, 40, 70), Material = Enum.Material.Fabric, CanCollide = false })
for _, side in { -1, 1 } do
	part("CarpetTrim", base, { Size = Vector3.new(0.5, 0.3, 30), CFrame = at(side * 4.7, 0.2, -12), Color = GOLD, Material = Enum.Material.Neon, CanCollide = false })
end

--------------------------------------------------------------------------------
-- Podio (Pads)
--------------------------------------------------------------------------------
local pads = folder("Pads")
local PODIUM = {
	-- La cámara mira hacia +Z: +X sale a la IZQUIERDA en pantalla (el 2 a la izquierda del 1)
	{ Name = "Pad1", X = 0, Z = 4, H = 5, Color = Color3.fromRGB(255, 200, 50), Text = "1" },
	{ Name = "Pad2", X = 7.5, Z = 5, H = 3.5, Color = Color3.fromRGB(200, 210, 230), Text = "2" },
	{ Name = "Pad3", X = -7.5, Z = 5, H = 2.5, Color = Color3.fromRGB(215, 130, 70), Text = "3" },
	{ Name = "Pad4", X = -14.5, Z = 8, H = 1.2, Color = Color3.fromRGB(150, 110, 230) },
	{ Name = "Pad5", X = 14.5, Z = 8, H = 1.2, Color = Color3.fromRGB(150, 110, 230) },
	{ Name = "Pad6", X = -20.5, Z = 11, H = 1.2, Color = Color3.fromRGB(150, 110, 230) },
	{ Name = "Pad7", X = 20.5, Z = 11, H = 1.2, Color = Color3.fromRGB(150, 110, 230) },
	{ Name = "Pad8", X = -24, Z = 2, H = 1.2, Color = Color3.fromRGB(150, 110, 230) },
}
for _, info in PODIUM do
	local size = if info.Text then Vector3.new(7, info.H, 7) else Vector3.new(4.5, info.H, 4.5)
	local pad = part(info.Name, pads, { Size = size, CFrame = at(info.X, info.H / 2, info.Z), Color = info.Color })
	-- Borde de neón arriba
	part("Trim", pad, { Size = Vector3.new(size.X + 0.3, 0.35, size.Z + 0.3), CFrame = pad.CFrame * CFrame.new(0, size.Y / 2 - 0.1, 0), Color = Color3.new(1, 1, 1), Material = Enum.Material.Neon, CanCollide = false })
	if info.Text then
		-- Número en la cara que mira a la cámara (Front = -Z)
		local plate = part("NumberPlate", pad, { Size = Vector3.new(size.X * 0.7, math.min(size.Y * 0.8, 3.2), 0.2), CFrame = pad.CFrame * CFrame.new(0, -0.15, -size.Z / 2 - 0.1), Transparency = 1, CanCollide = false })
		surfaceText(plate, Enum.NormalId.Front, info.Text, Color3.new(1, 1, 1), NAVY)
	end
end

--------------------------------------------------------------------------------
-- Fondo: pared curva, cartel y columnas
--------------------------------------------------------------------------------
local back = folder("Backdrop")
local WALL_RADIUS, WALL_HEIGHT = 30, 34
for index = -4, 4 do
	local angle = math.rad(index * 15)
	local x, z = math.sin(angle) * WALL_RADIUS, math.cos(angle) * WALL_RADIUS + 4
	local rotation = CFrame.Angles(0, angle, 0)
	part("Wall", back, { Size = Vector3.new(8.2, WALL_HEIGHT, 1), CFrame = at(x, WALL_HEIGHT / 2 - 2, z, rotation), Color = if index % 2 == 0 then Color3.fromRGB(40, 30, 95) else Color3.fromRGB(55, 40, 120) })
	-- Franjas de neón en la pared
	part("WallStripe", back, { Size = Vector3.new(0.35, WALL_HEIGHT - 4, 0.3), CFrame = at(x, WALL_HEIGHT / 2 - 2, z, rotation) * CFrame.new(4.1, 0, -0.6), Color = Color3.fromRGB(120, 200, 255), Material = Enum.Material.Neon, CanCollide = false })
end
-- Cartel "WINNERS!"
local sign = part("Sign", back, { Size = Vector3.new(30, 8, 1), CFrame = at(0, 19, 28), Color = NAVY })
local signLabel = surfaceText(sign, Enum.NormalId.Front, "WINNERS!", GOLD, NAVY)
local gradient = Instance.new("UIGradient")
gradient.Color = ColorSequence.new(Color3.fromRGB(255, 245, 160), Color3.fromRGB(255, 160, 30))
gradient.Rotation = 90
gradient.Parent = signLabel
for _, offset in { { 0, 4.2, 31, 0.5 }, { 0, -4.2, 31, 0.5 }, { -15.2, 0, 0.5, 9 }, { 15.2, 0, 0.5, 9 } } do
	part("SignFrame", back, { Size = Vector3.new(offset[3], offset[4], 1.2), CFrame = sign.CFrame * CFrame.new(offset[1], offset[2], -0.1), Color = GOLD, Material = Enum.Material.Neon, CanCollide = false })
end
-- Columnas con orbes de luz
for _, info in { { -22, 20 }, { 22, 20 }, { -27, 10 }, { 27, 10 } } do
	local pillar = part("Pillar", back, { Shape = Enum.PartType.Cylinder, Size = Vector3.new(20, 2.4, 2.4), CFrame = at(info[1], 9, info[2], CFrame.Angles(0, 0, math.rad(90))), Color = Color3.fromRGB(240, 235, 255) })
	for _, y in { 3, 9, 15 } do
		part("PillarRing", pillar, { Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.4, 2.8, 2.8), CFrame = at(info[1], y, info[2], CFrame.Angles(0, 0, math.rad(90))), Color = Color3.fromRGB(255, 80, 200), Material = Enum.Material.Neon, CanCollide = false })
	end
	local orb = part("Orb", pillar, { Shape = Enum.PartType.Ball, Size = Vector3.one * 3, CFrame = at(info[1], 20.5, info[2]), Color = Color3.fromRGB(255, 230, 140), Material = Enum.Material.Neon, CanCollide = false })
	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(255, 220, 150)
	light.Range = 22
	light.Brightness = 2
	light.Parent = orb
end

--------------------------------------------------------------------------------
-- Globos
--------------------------------------------------------------------------------
local balloons = folder("Balloons")
local BALLOON_COLORS = { Color3.fromRGB(255, 80, 120), Color3.fromRGB(80, 180, 255), Color3.fromRGB(255, 210, 60), Color3.fromRGB(150, 230, 90), Color3.fromRGB(190, 120, 255) }
local random = Random.new(42)
for _, cluster in { { -25, 14 }, { 25, 14 }, { -18, 22 }, { 18, 22 } } do
	for index = 1, 5 do
		local x = cluster[1] + random:NextNumber(-2.5, 2.5)
		local z = cluster[2] + random:NextNumber(-2, 2)
		local y = 20 + random:NextNumber(0, 6)
		local balloon = part("Balloon", balloons, { Shape = Enum.PartType.Ball, Size = Vector3.new(2.6, 2.6, 2.6), CFrame = at(x, y, z), Color = BALLOON_COLORS[(index - 1) % #BALLOON_COLORS + 1], CanCollide = false, Reflectance = 0.1 })
		part("String", balloon, { Size = Vector3.new(0.06, 6, 0.06), CFrame = at(x, y - 4.3, z), Color = Color3.new(1, 1, 1), CanCollide = false })
	end
end

--------------------------------------------------------------------------------
-- Focos sobre una estructura
--------------------------------------------------------------------------------
local truss = folder("Truss")
part("Beam", truss, { Size = Vector3.new(46, 1, 1), CFrame = at(0, 28, -6), Color = Color3.fromRGB(60, 60, 75), Material = Enum.Material.Metal })
for _, x in { -23, 23 } do
	part("Leg", truss, { Size = Vector3.new(1, 30, 1), CFrame = at(x, 13, -6), Color = Color3.fromRGB(60, 60, 75), Material = Enum.Material.Metal })
end
local spots = folder("Spotlights")
local target = at(0, 5, 4).Position
for index, x in { -16, -6, 6, 16 } do
	local lamp = part("Spot" .. index, spots, {
		Size = Vector3.new(1.6, 1.6, 2.6),
		CFrame = CFrame.lookAt(at(x, 27, -6).Position, target),
		Color = Color3.fromRGB(35, 35, 45),
		Material = Enum.Material.Metal,
		CanCollide = false,
	})
	lamp:SetAttribute("Target", target)
	part("Lens", lamp, { Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.2, 1.4, 1.4), CFrame = lamp.CFrame * CFrame.new(0, 0, -1.35) * CFrame.Angles(0, math.rad(90), 0), Color = Color3.fromRGB(255, 245, 210), Material = Enum.Material.Neon, CanCollide = false })
	local spotlight = Instance.new("SpotLight")
	spotlight.Face = Enum.NormalId.Front
	spotlight.Angle = 28
	spotlight.Range = 45
	spotlight.Brightness = 3
	spotlight.Color = if index % 2 == 0 then Color3.fromRGB(255, 220, 160) else Color3.fromRGB(200, 170, 255)
	spotlight.Parent = lamp
	-- Haz de luz visible (de la lente al suelo)
	local a0 = Instance.new("Attachment")
	a0.Name = "BeamStart"
	a0.Position = Vector3.new(0, 0, -1.4)
	a0.Parent = lamp
	local a1 = Instance.new("Attachment")
	a1.Name = "BeamEnd"
	a1.Position = Vector3.new(0, 0, -(target - lamp.Position).Magnitude - 4)
	a1.Parent = lamp
	local beam = Instance.new("Beam")
	beam.Attachment0 = a0
	beam.Attachment1 = a1
	beam.Width0 = 1.2
	beam.Width1 = 9
	beam.FaceCamera = true
	beam.LightEmission = 0.4
	beam.LightInfluence = 0
	beam.Color = ColorSequence.new(spotlight.Color)
	beam.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.8), NumberSequenceKeypoint.new(1, 1) })
	beam.Segments = 2
	beam.Parent = lamp
end

--------------------------------------------------------------------------------
-- Fuegos artificiales, confeti y cámaras
--------------------------------------------------------------------------------
local fireworks = folder("FireworkPoints")
for index, info in { { -26, 18 }, { 26, 18 }, { -14, 26 }, { 14, 26 }, { 0, 30 }, { -30, 4 }, { 30, 4 } } do
	part("Point" .. index, fireworks, { Size = Vector3.new(1, 1, 1), CFrame = at(info[1], 1, info[2]), Transparency = 1, CanCollide = false })
end
local confetti = part("Confetti", stage, { Size = Vector3.new(40, 1, 20), CFrame = at(0, 26, 4), Transparency = 1, CanCollide = false })
local emitter = Instance.new("ParticleEmitter")
emitter.Name = "Emitter"
emitter.Enabled = false
emitter.Texture = "rbxasset://textures/particles/sparkles_main.dds"
emitter.Color = ColorSequence.new({
	ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 80, 120)),
	ColorSequenceKeypoint.new(0.25, Color3.fromRGB(255, 210, 60)),
	ColorSequenceKeypoint.new(0.5, Color3.fromRGB(80, 200, 255)),
	ColorSequenceKeypoint.new(0.75, Color3.fromRGB(150, 230, 90)),
	ColorSequenceKeypoint.new(1, Color3.fromRGB(200, 120, 255)),
})
emitter.Size = NumberSequence.new(0.6)
emitter.Squash = NumberSequence.new(-0.5)
emitter.Lifetime = NumberRange.new(4, 6)
emitter.Rate = 120
emitter.Speed = NumberRange.new(2, 6)
emitter.Acceleration = Vector3.new(0, -6, 0)
emitter.Drag = 1
emitter.Rotation = NumberRange.new(0, 360)
emitter.RotSpeed = NumberRange.new(-260, 260)
emitter.SpreadAngle = Vector2.new(30, 30)
emitter.EmissionDirection = Enum.NormalId.Bottom
emitter.LightEmission = 0.6
emitter.Parent = confetti

part("CameraStart", stage, { Size = Vector3.one, CFrame = CFrame.lookAt(at(0, 30, -60).Position, at(0, 5, 4).Position), Transparency = 1, CanCollide = false })
part("CameraEnd", stage, { Size = Vector3.one, CFrame = CFrame.lookAt(at(0, 3.5, -17).Position, at(0, 7.5, 4).Position), Transparency = 1, CanCollide = false })

stage.PrimaryPart = (base :: any).Floor
stage:SetAttribute("Origin", originPosition)
old:Destroy()
stage.Parent = workspace
return "ok"
