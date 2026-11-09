--[[
	build_props.luau
	Coloca en Workspace > Props todos los props modelados en Blender, por categorías, y les
	añade su funcionalidad en Roblox:
	  · Luces: PointLight / SpotLight en las bombillas (piezas D_Light / H_LightGlow)
	  · Pantallas: SurfaceGui con contenido (monitor, tele, recreativa) y SurfaceLight
	  · Asientos: Seat invisible donde se sienta uno (sillas, sofá, trono, camas...)
	  · Chimenea: Fire + luz que parpadea (script)
	Packs: PropsPack (95345320006110) y HospitalProps (118463643677127), fuentes en
	assets/models/VoteStand.blend (colecciones Props y Hospital). Se ejecuta en Studio (Edit).
]]

local HttpService = game:GetService("HttpService")
local Kit = loadstring(HttpService:GetAsync("http://127.0.0.1:34873/tools/maps/MapKit.luau?t=" .. os.clock()))()

local PALETTE = {
	D_Wood = { Color3.fromRGB(150, 98, 56), Enum.Material.Wood },
	D_WoodDark = { Color3.fromRGB(88, 54, 32), Enum.Material.Wood },
	D_WoodLight = { Color3.fromRGB(214, 176, 124), Enum.Material.WoodPlanks },
	D_White = { Color3.fromRGB(238, 238, 238), Enum.Material.SmoothPlastic },
	D_Black = { Color3.fromRGB(26, 26, 30), Enum.Material.SmoothPlastic },
	D_Grey = { Color3.fromRGB(120, 124, 134), Enum.Material.SmoothPlastic },
	D_Metal = { Color3.fromRGB(190, 194, 202), Enum.Material.Metal },
	D_Red = { Color3.fromRGB(204, 46, 50), Enum.Material.SmoothPlastic },
	D_Blue = { Color3.fromRGB(60, 104, 186), Enum.Material.Fabric },
	D_Beige = { Color3.fromRGB(226, 202, 160), Enum.Material.Fabric },
	D_Green = { Color3.fromRGB(86, 148, 96), Enum.Material.Fabric },
	D_Leaf = { Color3.fromRGB(72, 166, 80), Enum.Material.Grass },
	D_LeafDark = { Color3.fromRGB(40, 118, 60), Enum.Material.Grass },
	D_Pot = { Color3.fromRGB(190, 104, 62), Enum.Material.Brick },
	D_Gold = { Color3.fromRGB(255, 196, 70), Enum.Material.Metal },
	D_Velvet = { Color3.fromRGB(150, 22, 40), Enum.Material.Fabric },
	D_Ceramic = { Color3.fromRGB(244, 246, 248), Enum.Material.Marble },
	D_Glass = { Color3.fromRGB(170, 220, 255), Enum.Material.Glass, 0.4 },
	D_Purple = { Color3.fromRGB(124, 72, 176), Enum.Material.SmoothPlastic },
	D_Yellow = { Color3.fromRGB(255, 210, 70), Enum.Material.SmoothPlastic },
	D_Orange = { Color3.fromRGB(245, 132, 40), Enum.Material.SmoothPlastic },
	D_Screen = { Color3.fromRGB(70, 150, 255), Enum.Material.Neon },
	D_ScreenOff = { Color3.fromRGB(10, 12, 16), Enum.Material.SmoothPlastic },
	D_Light = { Color3.fromRGB(255, 232, 180), Enum.Material.Neon },
}
for key, value in Kit.Palette do
	PALETTE[key] = value
end

local packs = {
	Kit.loadPack(95345320006110, PALETTE),
	Kit.loadPack(118463643677127, PALETTE),
}

-- Categoría → { {nombre en el pack, nombre en Roblox, pack} }
local CATEGORIES = {
	{ "Medical", { { "Bed", "HospitalBed", 2 }, { "HeartMonitor", "HospitalMonitor", 2 }, { "IVStand", nil, 2 }, { "Gurney", nil, 2 }, { "Wheelchair", nil, 2 }, { "MedCabinet", nil, 2 }, { "Curtain", nil, 2 }, { "OperatingTable", nil, 2 }, { "SurgeryLamp", nil, 2 }, { "ReceptionDesk", nil, 2 }, { "WaitingChairs", nil, 2 }, { "DoctorDesk", nil, 2 }, { "StorageShelf", nil, 2 }, { "VendingMachine", nil, 2 }, { "Ambulance", nil, 2 } } },
	{ "Office", { { "Monitor" }, { "Computer" }, { "Keyboard" }, { "Mouse" }, { "Laptop" }, { "Desk" }, { "OfficeChair" }, { "FilingCabinet" }, { "Printer" }, { "WaterCooler" }, { "Whiteboard" }, { "Locker" } } },
	{ "Home", { { "Bed" }, { "Wardrobe" }, { "Nightstand" }, { "Chair" }, { "DiningTable" }, { "Sofa" }, { "Armchair" }, { "TV" }, { "Bookshelf" }, { "Fireplace" }, { "Piano" }, { "Rug" }, { "WallClock" }, { "Painting" }, { "CoatRack" } } },
	{ "KitchenBath", { { "Fridge" }, { "Stove" }, { "KitchenCounter" }, { "Toilet" }, { "Bathtub" }, { "BathroomSink" } } },
	{ "Lighting", { { "CeilingLamp" }, { "DeskLamp" }, { "FloorLamp" }, { "Chandelier" }, { "StreetLamp" } } },
	{ "Decor", { { "Throne" }, { "PottedPlant" }, { "PottedTree" }, { "Cactus" }, { "FlowerPot" } } },
	{ "Misc", { { "ArcadeMachine" }, { "TrashCan" }, { "TrafficCone" }, { "FireExtinguisher" }, { "CardboardBoxes" } } },
}

-- Asientos: (altura del asiento, desplazamiento X, Z desde el pivote, ancho) por prop
local SEATS = {
	Chair = { { 2.4, 0, 0, 1.6 } },
	OfficeChair = { { 2.1, 0, 0, 1.8 } },
	Armchair = { { 2.25, 0, -0.3, 2.0 } },
	Sofa = { { 2.3, -1.9, -0.4, 2.8 }, { 2.3, 1.9, -0.4, 2.8 } },
	Throne = { { 3.35, 0, 0.1, 2.6 } },
	WaitingChairs = { { 1.9, -3, 0, 2 }, { 1.9, 0, 0, 2 }, { 1.9, 3, 0, 2 } },
	Wheelchair = { { 1.75, 0, 0, 1.8 } },
	HospitalBed = { { 2.9, 0, 0, 3 } },
	Bed = { { 2.6, 0, 0, 4 } },
	Toilet = { { 1.45, 0, -0.5, 1.4 } },
}

-- Contenido de las pantallas
local function screenGui(part: BasePart, kind: string)
	local gui = Kit.new("SurfaceGui", { Face = Enum.NormalId.Front, SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud, PixelsPerStud = 50, LightInfluence = 0, Brightness = 1.5, Parent = part })
	local bg = Kit.new("Frame", { Size = UDim2.fromScale(1, 1), BorderSizePixel = 0, BackgroundColor3 = Color3.fromRGB(40, 90, 200), Parent = gui })
	Kit.new("UIGradient", { Rotation = 90, Color = ColorSequence.new(Color3.fromRGB(80, 150, 255), Color3.fromRGB(40, 50, 140)), Parent = bg })
	local font = Font.new("rbxasset://fonts/families/LuckiestGuy.json")
	if kind == "desktop" then
		Kit.new("Frame", { Size = UDim2.fromScale(1, 0.1), Position = UDim2.fromScale(0, 0.9), BackgroundColor3 = Color3.fromRGB(20, 22, 34), BorderSizePixel = 0, Parent = bg })
		local window = Kit.new("Frame", { Size = UDim2.fromScale(0.55, 0.5), Position = UDim2.fromScale(0.3, 0.18), BackgroundColor3 = Color3.fromRGB(240, 240, 245), BorderSizePixel = 0, Parent = bg })
		Kit.new("Frame", { Size = UDim2.fromScale(1, 0.16), BackgroundColor3 = Color3.fromRGB(60, 120, 230), BorderSizePixel = 0, Parent = window })
		for i = 0, 3 do
			Kit.new("Frame", { Size = UDim2.fromScale(0.08, 0.13), Position = UDim2.fromScale(0.04, 0.08 + i * 0.18), BackgroundColor3 = Color3.fromRGB(255, 210, 90), BorderSizePixel = 0, Parent = bg })
		end
	else
		Kit.new("TextLabel", { Size = UDim2.fromScale(0.9, 0.5), Position = UDim2.fromScale(0.05, 0.25), BackgroundTransparency = 1, Text = if kind == "arcade" then "INSERT COIN" else "SEE OR DIE", TextScaled = true, TextColor3 = Color3.fromRGB(255, 220, 90), FontFace = font, Parent = bg })
	end
end

-- Funcionalidad de cada prop
local function addFunction(model: Model, name: string)
	for _, part in model:GetChildren() do
		if not part:IsA("BasePart") then
			continue
		end
		if part.Name == "D_Light" or part.Name == "H_LightGlow" then
			if name == "CeilingLamp" or name == "StreetLamp" or name == "SurgeryLamp" or name == "DeskLamp" then
				Kit.new("SpotLight", { Face = Enum.NormalId.Bottom, Angle = 80, Range = if name == "StreetLamp" then 40 else 24, Brightness = 2, Color = Color3.fromRGB(255, 236, 200), Shadows = true, Parent = part })
				Kit.new("PointLight", { Range = 10, Brightness = 0.6, Color = Color3.fromRGB(255, 236, 200), Parent = part })
			elseif name == "Fireplace" then
				part.Color = Color3.fromRGB(255, 130, 40)
				Kit.new("Fire", { Heat = 6, Size = 4, Color = Color3.fromRGB(255, 120, 40), SecondaryColor = Color3.fromRGB(255, 220, 90), Parent = part })
				local light = Kit.new("PointLight", { Name = "FireLight", Range = 22, Brightness = 2, Color = Color3.fromRGB(255, 150, 70), Parent = part })
				local flicker = Kit.new("Script", { Name = "Flicker", Parent = part }) :: Script
				local flickerSource = "-- Parpadeo de la luz de la chimenea\nlocal light = script.Parent:WaitForChild(\"FireLight\")\nwhile true do\n\tlight.Brightness = 1.6 + math.random() * 0.8\n\ttask.wait(0.08 + math.random() * 0.1)\nend\n"
				game:GetService("ScriptEditorService"):UpdateSourceAsync(flicker, function()
					return flickerSource
				end)
				local _ = light
			else
				Kit.new("PointLight", { Range = if name == "Chandelier" then 30 else 18, Brightness = 1.4, Color = Color3.fromRGB(255, 226, 170), Shadows = name == "Chandelier", Parent = part })
			end
		elseif part.Name == "D_Screen" then
			Kit.new("SurfaceLight", { Face = Enum.NormalId.Front, Range = 8, Brightness = 0.8, Color = Color3.fromRGB(140, 190, 255), Parent = part })
			if name == "Monitor" then
				screenGui(part, "desktop")
			elseif name == "TV" then
				screenGui(part, "tv")
			elseif name == "ArcadeMachine" then
				screenGui(part, "arcade")
			end
		end
	end
	for i, seat in SEATS[name] or {} do
		local height, dx, dz, width = seat[1], seat[2], seat[3], seat[4]
		Kit.new("Seat", {
			Name = "Seat" .. i,
			Size = Vector3.new(width, 0.4, width),
			CFrame = model:GetPivot() * CFrame.new(dx, height, dz),
			Transparency = 1,
			Anchored = true,
			CanCollide = false,
			Parent = model,
		})
	end
end

local root = workspace:FindFirstChild("Props")
if root then
	root:Destroy()
end
root = Kit.new("Folder", { Name = "Props", Parent = workspace })

local ORIGIN = Vector3.new(2000, 0, 2000)
local report = {}
for row, category in CATEGORIES do
	local folder = Kit.new("Folder", { Name = category[1], Parent = root })
	local x = 0
	for _, entry in category[2] do
		local source = packs[entry[3] or 1][entry[1]]
		if not source then
			warn("[props] Falta " .. entry[1])
			continue
		end
		local model = source:Clone()
		model.Name = entry[2] or entry[1]
		local _, size = model:GetBoundingBox()
		model:PivotTo(CFrame.new(ORIGIN + Vector3.new(x + size.X / 2, 0, (row - 1) * 24)))
		model.Parent = folder
		addFunction(model, model.Name)
		x += size.X + 4
	end
	table.insert(report, ("%s: %d"):format(category[1], #folder:GetChildren()))
end
return table.concat(report, ", ")
