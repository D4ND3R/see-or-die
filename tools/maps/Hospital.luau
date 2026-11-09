--[[
	Hospital.luau — mapa "Hospital" (isla flotante con un hospital de una planta, sin techo)
	Planta (X derecha, Z hacia el aparcamiento, suelo en Y = 0):
	  Norte (Z -48..4):  Sala A · Sala B · Quirófano · Consulta · Almacén
	  Pasillo (Z 4..16) de lado a lado
	  Sur (Z 16..48):    Habitación · Farmacia · Recepción (entrada) · Urgencias (garaje)
	Muebles: pack de Blender HospitalProps (asset 118463643677127).
]]

local HttpService = game:GetService("HttpService")
local Kit = loadstring(HttpService:GetAsync("http://127.0.0.1:34873/tools/maps/MapKit.luau?t=" .. os.clock()))()

local P = Kit.loadPack(118463643677127)
local map = Kit.newMap("Hospital")
local S, PR, NA = map.Structure, map.Props, map.Nature
local V3, V2, CF = Vector3.new, Vector2.new, CFrame.new
local rad = math.rad
local random = Random.new(11)

local WHITE = Color3.fromRGB(240, 242, 246)
local WALL_IN = Color3.fromRGB(214, 236, 230)
local MINT = Color3.fromRGB(120, 200, 182)
local H = 13 -- altura de pared
local T = 1 -- grosor

local function prop(name: string, x: number, z: number, yaw: number?, y: number?)
	local template = P[name]
	if not template then
		warn("sin mueble " .. name)
		return
	end
	return Kit.place(PR, template, CF(x, y or 0, z) * CFrame.Angles(0, rad(yaw or 0), 0))
end

--------------------------------------------------------------------------------
-- Isla y exterior
--------------------------------------------------------------------------------
Kit.block(S, V3(232, 6, 196), V3(0, -3, 6), Color3.fromRGB(96, 178, 92), Enum.Material.Grass, { Name = "Ground" })
Kit.block(S, V3(214, 6, 180), V3(0, -9, 6), Color3.fromRGB(122, 96, 72), Enum.Material.Ground, { Name = "Dirt" })
-- Acantilados de roca colgando bajo los bordes
for i = 0, 27 do
	local a = i / 28 * math.pi * 2
	local x, z = math.cos(a) * 112, math.sin(a) * 94 + 6
	local rock = Kit.placeWork(NA, (i % 3 == 0) and "LargeRock2" or "LargeRock1", V3(x, -30 - random:NextNumber(0, 8), z), random:NextNumber(0, 360), random:NextNumber(1.1, 1.6))
	if rock and rock:IsA("Model") then
		for _, part in rock:GetDescendants() do
			if part:IsA("BasePart") then
				part.Color = Color3.fromRGB(118, 108, 132)
			end
		end
	end
end
for i = 1, 7 do
	Kit.placeWork(NA, "LargeRock1", V3(random:NextNumber(-70, 70), -62 - random:NextNumber(0, 10), random:NextNumber(-55, 65)), random:NextNumber(0, 360), random:NextNumber(1.6, 2.2))
end

-- Aparcamiento y acera
Kit.block(S, V3(150, 0.4, 36), V3(0, 0.2, 68), Color3.fromRGB(64, 66, 76), Enum.Material.Asphalt, { Name = "Parking" })
for i = -6, 6 do
	Kit.block(S, V3(0.5, 0.05, 12), V3(i * 11, 0.42, 74), Color3.fromRGB(240, 240, 240), Enum.Material.SmoothPlastic)
end
Kit.block(S, V3(140, 0.6, 4), V3(0, 0.3, 50), Color3.fromRGB(196, 196, 204), Enum.Material.Concrete, { Name = "Sidewalk" })
Kit.block(S, V3(16, 0.6, 12), V3(0, 0.3, 54), Color3.fromRGB(196, 196, 204), Enum.Material.Concrete)
-- Bahía de la ambulancia frente al garaje de urgencias
Kit.block(S, V3(24, 0.4, 20), V3(80, 0.2, 33), Color3.fromRGB(64, 66, 76), Enum.Material.Asphalt)
Kit.block(S, V3(22, 0.05, 0.6), V3(80, 0.42, 24), Color3.fromRGB(255, 208, 70), Enum.Material.SmoothPlastic)
Kit.block(S, V3(22, 0.05, 0.6), V3(80, 0.42, 42), Color3.fromRGB(255, 208, 70), Enum.Material.SmoothPlastic)
prop("Ambulance", 82, 33, 90)
prop("Ambulance", -40, 70, 180)

-- Árboles, arbustos, farolas y bancos alrededor
local trees = { "OakTree1", "OakTree3", "Tree1", "Tree2", "Tree3", "BirchTree1" }
for _, spot in { { -95, -70 }, { -60, -78 }, { -20, -80 }, { 25, -78 }, { 65, -76 }, { 98, -60 }, { -100, -20 }, { -102, 30 }, { 100, -10 }, { 104, 60 }, { -98, 76 }, { 70, 86 }, { 30, 90 }, { -75, 88 } } do
	Kit.placeWork(NA, trees[random:NextInteger(1, #trees)], V3(spot[1], 0, spot[2]), random:NextNumber(0, 360), random:NextNumber(0.75, 0.95))
end
for _, spot in { { -80, 50 }, { 80, 55 }, { -72, -58 }, { 50, -60 }, { -88, 5 }, { 88, 8 }, { -30, 86 }, { 10, 86 }, { 52, 82 } } do
	Kit.placeWork(NA, random:NextInteger(1, 2) == 1 and "Bush1" or "Bush2", V3(spot[1], 0, spot[2]), random:NextNumber(0, 360))
end
for _, x in { -60, -20, 20, 60 } do
	Kit.placeWork(NA, "LanternPost", V3(x, 0.4, 85), 0)
end
Kit.placeWork(NA, "Bench1", V3(-28, 0.6, 55), 180)
Kit.placeWork(NA, "Bench1", V3(28, 0.6, 55), 180)

--------------------------------------------------------------------------------
-- Edificio
--------------------------------------------------------------------------------
-- Suelos por zonas
local function floor(x0: number, z0: number, x1: number, z1: number, color: Color3, material: Enum.Material, name: string)
	Kit.block(S, V3(x1 - x0, 0.4, z1 - z0), V3((x0 + x1) / 2, 0.2, (z0 + z1) / 2), color, material, { Name = name })
end
floor(-66, -48, 66, 48, Color3.fromRGB(226, 228, 220), Enum.Material.SmoothPlastic, "FloorBase")
floor(-66, 4, 66, 16, Color3.fromRGB(196, 222, 216), Enum.Material.Marble, "Corridor")
floor(-20, 16, 20, 48, Color3.fromRGB(240, 240, 236), Enum.Material.Marble, "Lobby")
floor(-14, -48, 14, 4, Color3.fromRGB(120, 196, 196), Enum.Material.SmoothPlastic, "SurgeryFloor")
floor(40, -48, 66, 4, Color3.fromRGB(150, 150, 156), Enum.Material.Concrete, "StorageFloor")
floor(20, 16, 66, 48, Color3.fromRGB(206, 214, 224), Enum.Material.SmoothPlastic, "EmergencyFloor")
for i = -2, 2 do -- franjas de color guía en el pasillo
	Kit.block(S, V3(132, 0.05, 0.6), V3(0, 0.43, 10 + i * 0.01), Color3.fromRGB(90, 170, 230), Enum.Material.SmoothPlastic)
end

local DOOR, WIN = 7, 9
-- Exterior (con ventanas y puertas): norte, sur, oeste, este
Kit.wall(S, V2(-66, -48), V2(66, -48), H, T, WHITE, { { 13, WIN, 6, 4 }, { 39, WIN, 6, 4 }, { 66, WIN, 6, 4 }, { 93, WIN, 6, 4 }, { 119, WIN, 6, 4 } }, { Trim = MINT })
Kit.wall(S, V2(-66, 48), V2(66, 48), H, T, WHITE, { { 11, WIN, 6, 4 }, { 34, WIN, 6, 4 }, { 66, 10, 9 }, { 50, 6, 6, 4 }, { 82, 6, 6, 4 }, { 98, WIN, 6, 4 }, { 120, WIN, 6, 4 } }, { Trim = MINT })
Kit.wall(S, V2(-66, -48), V2(-66, 48), H, T, WHITE, { { 22, WIN, 6, 4 }, { 54, 6, 7 }, { 80, WIN, 6, 4 } }, { Trim = MINT })
Kit.wall(S, V2(66, -48), V2(66, 48), H, T, WHITE, { { 22, WIN, 6, 4 }, { 54, 6, 7 }, { 81, 13, 10 } }, { Trim = MINT })
-- Pasillo
Kit.wall(S, V2(-66, 4), V2(66, 4), H, T, WALL_IN, { { 13, DOOR, 9 }, { 39, DOOR, 9 }, { 66, 10, 10 }, { 93, DOOR, 9 }, { 119, DOOR, 9 } })
Kit.wall(S, V2(-66, 16), V2(-20, 16), H, T, WALL_IN, { { 11.5, DOOR, 9 }, { 34.5, DOOR, 9 } })
Kit.wall(S, V2(20, 16), V2(66, 16), H, T, WALL_IN, { { 23, 12, 10 } })
-- Tabiques norte
for _, x in { -40, -14, 14, 40 } do
	Kit.wall(S, V2(x, -48), V2(x, 4), H, T, WALL_IN, (x == 14) and { { 30, 5, 9 } } or nil)
end
-- Tabiques sur
Kit.wall(S, V2(-43, 16), V2(-43, 48), H, T, WALL_IN)
Kit.wall(S, V2(-20, 16), V2(-20, 48), H, T, WALL_IN, { { 16, DOOR, 9 } })
Kit.wall(S, V2(20, 16), V2(20, 48), H, T, WALL_IN, { { 22, DOOR, 9 } })
-- Columnas de la entrada y marquesina con el letrero
for _, x in { -9, 9 } do
	Kit.block(S, V3(2, H + 2, 2), V3(x, (H + 2) / 2, 56), WHITE, Enum.Material.SmoothPlastic)
end
Kit.block(S, V3(24, 1, 10), V3(0, H + 1.5, 53), MINT, Enum.Material.SmoothPlastic, { Name = "Canopy" })
local sign = Kit.block(S, V3(36, 6, 1), V3(0, H + 4.5, 48.6), WHITE, Enum.Material.SmoothPlastic, { Name = "Sign" })
local gui = Kit.new("SurfaceGui", { Face = Enum.NormalId.Back, SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud, PixelsPerStud = 40, LightInfluence = 0.3, Parent = sign })
Kit.new("TextLabel", {
	Size = UDim2.fromScale(0.76, 0.86),
	Position = UDim2.fromScale(0.22, 0.07),
	BackgroundTransparency = 1,
	Text = "HOSPITAL",
	TextScaled = true,
	TextColor3 = Color3.fromRGB(228, 54, 60),
	FontFace = Font.new("rbxasset://fonts/families/LuckiestGuy.json"),
	Parent = gui,
})
Kit.new("TextLabel", {
	Size = UDim2.fromScale(0.16, 0.9),
	Position = UDim2.fromScale(0.03, 0.05),
	BackgroundTransparency = 1,
	Text = "+",
	TextScaled = true,
	TextColor3 = Color3.fromRGB(228, 54, 60),
	FontFace = Font.new("rbxasset://fonts/families/LuckiestGuy.json"),
	Parent = gui,
})
-- Cruz roja de neón sobre el garaje de urgencias
Kit.block(S, V3(1, 5, 1.6), V3(66.6, H + 3, 33), Color3.fromRGB(255, 60, 70), Enum.Material.Neon)
Kit.block(S, V3(1, 1.6, 5), V3(66.6, H + 3, 33), Color3.fromRGB(255, 60, 70), Enum.Material.Neon)

--------------------------------------------------------------------------------
-- Muebles por sala
--------------------------------------------------------------------------------
-- Salas A y B (norte, dos camas cada una)
for _, cx in { -53, -27 } do
	for _, dx in { -6.5, 6.5 } do
		prop("Bed", cx + dx, -42.5, 0)
		prop("IVStand", cx + dx + 3.2, -45, 0)
		prop("HeartMonitor", cx + dx - 3.2, -45.5, 0)
	end
	prop("Curtain", cx, -38, 90)
	prop("Wheelchair", cx + 8, -6, 200)
	prop("MedCabinet", cx - 10, -14, 90)
end
-- Quirófano
prop("OperatingTable", 0, -26, 0)
prop("SurgeryLamp", 2.5, -26, 180)
prop("HeartMonitor", -4.5, -30, 30)
prop("IVStand", 4.5, -30, 0)
prop("MedCabinet", -11, -42, 90)
prop("MedCabinet", 11, -42, -90)
prop("Gurney", -8, -6, 90)
prop("Curtain", 0, -10, 0)
-- Consulta
prop("DoctorDesk", 27, -36, 180)
prop("WaitingChairs", 27, -16, 180)
prop("MedCabinet", 37, -44, -90)
prop("HeartMonitor", 17, -44, 90)
-- Almacén
for _, z in { -42, -30, -18 } do
	prop("StorageShelf", 47, z, 90)
	prop("StorageShelf", 60, z, -90)
end
Kit.placeWork(PR, "Crate1", V3(53, 0.4, -8), 20)
Kit.placeWork(PR, "Crate2", V3(56, 0.4, -6), 0)
Kit.placeWork(PR, "Crate4", V3(54, 3.4, -7), 45)
Kit.placeWork(PR, "Barrel1", V3(62, 0.4, -6), 0)
-- Habitación (sur oeste)
prop("Bed", -55, 41, 180)
prop("IVStand", -50, 44, 0)
prop("HeartMonitor", -61, 44, 180)
prop("Wheelchair", -48, 24, 140)
-- Farmacia
prop("MedCabinet", -40, 26, 90)
prop("MedCabinet", -40, 34, 90)
prop("MedCabinet", -40, 42, 90)
prop("DoctorDesk", -28, 34, 90)
-- Recepción
prop("ReceptionDesk", 0, 22, 180)
prop("WaitingChairs", -11, 36, 90)
prop("WaitingChairs", 11, 36, -90)
prop("VendingMachine", -17, 44, 90)
prop("VendingMachine", 17, 44, -90)
for _, x in { -18, 18 } do
	Kit.placeWork(PR, "PlantPot1", V3(x, 0.4, 19), 0, 2.2)
end
-- Urgencias (con garaje)
for i, z in { 22, 30, 38 } do
	prop("Gurney", 30 + (i - 1) * 0.5, z, 90)
	prop("HeartMonitor", 25, z - 2, 90)
end
prop("Curtain", 38, 26, 90)
prop("Curtain", 38, 34, 90)
prop("MedCabinet", 46, 46, 180)
prop("Wheelchair", 52, 20, 0)
-- Pasillo
prop("WaitingChairs", -53, 6.2, 0)
prop("WaitingChairs", 53, 6.2, 0)
prop("VendingMachine", -64, 10, 90)
prop("Gurney", 30, 13.5, 90)

--------------------------------------------------------------------------------
-- Luces (una por sala, colgadas a la altura del techo que no hay)
--------------------------------------------------------------------------------
for _, spot in { { -53, -22 }, { -27, -22 }, { 0, -24 }, { 27, -22 }, { 53, -22 }, { -54, 32 }, { -31, 32 }, { 0, 34 }, { 43, 32 }, { -40, 10 }, { 0, 10 }, { 40, 10 } } do
	Kit.light(map, V3(spot[1], 11, spot[2]), nil, 30, 0.9)
end
Kit.light(map, V3(2.5, 8.6, -23), Color3.fromRGB(230, 255, 250), 18, 1.6)

--------------------------------------------------------------------------------
-- Spawns y monedas
--------------------------------------------------------------------------------
Kit.spawn(map, "RoundSpawns", "Blind", V3(53, 0.4, -10))
Kit.spawn(map, "RoundSpawns", "Survivors", V3(0, 0.4, 66))
for i, spot in ipairs({ { -53, -22 }, { -27, -22 }, { 0, -16 }, { 27, -26 }, { -55, 30 }, { -31, 28 }, { 0, 40 }, { 44, 28 }, { -45, 10 }, { 45, 10 }, { -60, 66 }, { 60, 66 } }) do
	Kit.spawn(map, "Spawns", ("P%02d"):format(i), V3(spot[1], 0.4, spot[2]))
end
for i, spot in ipairs({ { -60, -30 }, { -46, -14 }, { -33, -40 }, { -20, -14 }, { -8, -40 }, { 8, -14 }, { 20, -30 }, { 34, -10 }, { 53, -36 }, { 53, -24 }, { -60, 22 }, { -48, 34 }, { -35, 22 }, { -26, 44 }, { -6, 30 }, { 6, 44 }, { 28, 44 }, { 58, 30 }, { 60, 44 }, { -30, 10 }, { 10, 10 }, { 58, 12 }, { -85, 30 }, { 88, -30 }, { 0, -70 }, { -70, 70 } }) do
	Kit.spawn(map, "CoinSpawns", ("C%02d"):format(i), V3(spot[1], 0.4, spot[2]))
end

Kit.bounds(map, 114, 96)
return Kit.finish(map)
