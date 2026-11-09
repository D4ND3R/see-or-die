--[[
	build_tutorial.luau
	Se ejecuta en Studio (execute_luau, modo Edit). Monta la zona del tutorial
	(ServerStorage > Tutorial) sobre el mapa "Tutorial map" de Workspace (isla low poly):
	  · Copia el mapa (sin scripts ni SpawnLocation) y lo coloca lejos del lobby.
	  · Coloca las piezas que usa TutorialService con los mismos nombres y atributos que
	    la zona anterior (se copian de ServerStorage > UiBackups > Tutorial_antes):
	    Start, Ring_<Paso> (Step), Glow_<Paso> (GlowOf), BlindSpot / DummySpot (Spawn),
	    Coin1..3 (TutorialCoin), Portal, y el atributo Origin del modelo.
	  · Añade una caja para el paso de saltar, carteles flotantes por paso (Label_<Paso>)
	    y los extremos de la ronda del Ciego (BlindPatrolA / BlindPatrolB).
	Las posiciones de cada estación están en STATIONS (relativas al centro del mapa
	original): se pueden retocar aquí y volver a ejecutar.
]]

local source = workspace:FindFirstChild("Tutorial map")
assert(source and source:IsA("Model"), "Falta Workspace > Tutorial map")
local oldZone = game.ServerStorage.UiBackups:FindFirstChild("Tutorial_antes")
assert(oldZone, "Falta ServerStorage > UiBackups > Tutorial_antes (piezas de la zona antigua)")

local NAVY = Color3.fromRGB(22, 26, 58)
local LUCKIEST = Font.new("rbxasset://fonts/families/LuckiestGuy.json")

-- Centro del mapa original y dónde se coloca (lejos del lobby, donde estaba la zona)
local mapCenter = source:GetBoundingBox().Position
local NEW_CENTER = Vector3.new(-1700, 420, 0)
local function at(x: number, y: number, z: number): Vector3
	-- (x, y, z) en coordenadas del mapa original -> posición final
	return NEW_CENTER + (Vector3.new(x, y, z) - mapCenter)
end

local zone = Instance.new("Model")
zone.Name = "Tutorial"
local map = source:Clone()
map.Name = "Map"
for _, item in map:GetDescendants() do
	if item:IsA("LuaSourceContainer") or item:IsA("SpawnLocation") then
		item:Destroy()
	end
end
map:PivotTo(map:GetPivot() + (NEW_CENTER - mapCenter))
map.Parent = zone
-- En Workspace mientras se construye, para poder medir el suelo con rayos
zone.Parent = workspace
local groundParams = RaycastParams.new()
groundParams.FilterType = Enum.RaycastFilterType.Include
groundParams.FilterDescendantsInstances = { map }

-- Suelo del mapa bajo (x, z) del mapa original (si no hay, se usa y)
local function ground(x: number, y: number, z: number): Vector3
	local top = at(x, 400, z)
	local hit = workspace:Raycast(top, Vector3.new(0, -300, 0), groundParams)
	return if hit then hit.Position else at(x, y, z)
end

local function copy(name: string, position: Vector3, rename: string?): BasePart
	local original = oldZone:FindFirstChild(name)
	assert(original and original:IsA("BasePart"), "Falta " .. name .. " en Tutorial_antes")
	local part = original:Clone()
	part.Name = rename or name
	part.CFrame = (original.CFrame - original.Position) + position
	part.Parent = zone
	return part
end

-- Estaciones: posición del anillo en el mapa original (y = suelo)
local STATIONS = {
	{ Id = "Move", Pos = Vector3.new(-262, 274, 32), Title = "1 · MOVE", Color = Color3.fromRGB(110, 220, 120) },
	{ Id = "Jump", Pos = Vector3.new(-264, 277.5, 55), Title = "2 · JUMP", Color = Color3.fromRGB(90, 160, 255) },
	{ Id = "Sprint", Pos = Vector3.new(-258, 274, 82), Title = "3 · SPRINT", Color = Color3.fromRGB(255, 200, 60) },
	{ Id = "Dash", Pos = Vector3.new(-245, 274, 98), Title = "4 · DASH", Color = Color3.fromRGB(255, 170, 60) },
	{ Id = "Leap", Pos = Vector3.new(-229, 284.5, 80), Title = "5 · SUPER JUMP", Color = Color3.fromRGB(255, 130, 190) },
	{ Id = "Whistle", Pos = Vector3.new(-205, 287, 55), Title = "6 · WHISTLE", Color = Color3.fromRGB(150, 230, 255) },
	{ Id = "Blind", Pos = Vector3.new(-219, 284.5, 6), Title = "7 · SNEAK PAST THE BLIND", Color = Color3.fromRGB(255, 80, 80) },
	{ Id = "Weapon", Pos = Vector3.new(-203, 284.5, 4), Title = "8 · FIGHT", Color = Color3.fromRGB(200, 170, 255) },
	{ Id = "Coins", Pos = Vector3.new(-232, 274, -16), Title = "9 · COINS", Color = Color3.fromRGB(255, 210, 60) },
	{ Id = "Finish", Pos = Vector3.new(-226, 274, -22), Title = "FINISH!", Color = Color3.fromRGB(255, 200, 50) },
}
local RING_LIFT = 0.2 -- el anillo queda justo encima del suelo
local GLOW_LIFT = 5.2

-- Salida (mirando hacia el primer anillo)
copy("Start", ground(-266, 274, 20) + Vector3.new(0, 0.2, 0)).Transparency = 1 -- solo marca dónde apareces

for _, station in STATIONS do
	local floor = if station.Id == "Jump" then at(station.Pos.X, station.Pos.Y, station.Pos.Z) else ground(station.Pos.X, station.Pos.Y, station.Pos.Z)
	if oldZone:FindFirstChild("Ring_" .. station.Id) then
		copy("Ring_" .. station.Id, floor + Vector3.new(0, RING_LIFT, 0))
		copy("Glow_" .. station.Id, floor + Vector3.new(0, GLOW_LIFT, 0))
	end
	-- Cartel flotante con el número y el nombre del paso
	local anchor = Instance.new("Part")
	anchor.Name = "Label_" .. station.Id
	anchor.Size = Vector3.one
	anchor.Transparency = 1
	anchor.Anchored = true
	anchor.CanCollide = false
	anchor.CanQuery = false
	anchor.CanTouch = false
	anchor.Position = floor + Vector3.new(0, 9.5, 0)
	local billboard = Instance.new("BillboardGui")
	billboard.Name = "Label"
	billboard.Size = UDim2.fromScale(12, 2.4)
	billboard.LightInfluence = 0
	billboard.MaxDistance = 140
	local text = Instance.new("TextLabel")
	text.BackgroundColor3 = NAVY
	text.BackgroundTransparency = 0.15
	text.Size = UDim2.fromScale(1, 1)
	text.FontFace = LUCKIEST
	text.Text = station.Title
	text.TextScaled = true
	text.TextColor3 = station.Color
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0.3, 0)
	corner.Parent = text
	local stroke = Instance.new("UIStroke")
	stroke.Color = station.Color
	stroke.Thickness = 3
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Parent = text
	local padding = Instance.new("UIPadding")
	padding.PaddingTop = UDim.new(0.16, 0)
	padding.PaddingBottom = UDim.new(0.06, 0)
	padding.PaddingLeft = UDim.new(0.04, 0)
	padding.PaddingRight = UDim.new(0.04, 0)
	padding.Parent = text
	text.Parent = billboard
	billboard.Parent = anchor
	anchor.Parent = zone
end

-- Caja para el paso de saltar (el anillo de JUMP va encima)
local jump = STATIONS[2].Pos
local crate = Instance.new("Part")
crate.Name = "JumpBlock"
crate.Size = Vector3.new(10, 3.5, 10)
crate.Color = Color3.fromRGB(170, 115, 65)
crate.Material = Enum.Material.WoodPlanks
crate.Anchored = true
crate.Position = ground(jump.X, 274, jump.Z) + Vector3.new(0, 1.75, 0)
crate.Parent = zone

-- Ciego de muestra (patrulla entre A y B) y muñeco de práctica
copy("BlindSpot", ground(-225, 285, 38) + Vector3.new(0, 3, 0))
local patrolA = Instance.new("Part")
patrolA.Name = "BlindPatrolA"
patrolA.Size = Vector3.one
patrolA.Transparency = 1
patrolA.Anchored = true
patrolA.CanCollide = false
patrolA.CanQuery = false
patrolA.CanTouch = false
patrolA.Position = ground(-232, 285, 38) + Vector3.new(0, 3, 0)
patrolA.Parent = zone
local patrolB = patrolA:Clone()
patrolB.Name = "BlindPatrolB"
patrolB.Position = ground(-212, 285, 22) + Vector3.new(0, 3, 0)
patrolB.Parent = zone
copy("DummySpot", ground(-200, 284.5, 0) + Vector3.new(0, 3, 0))

-- Monedas en la playa norte y portal final
-- Monedas: las mismas que en las partidas (ReplicatedStorage > Assets > Coin)
for index, spot in { Vector3.new(-242, 274, -20), Vector3.new(-234, 274, -15), Vector3.new(-226, 274, -12) } do
	local coin = game.ReplicatedStorage.Assets.Coin:Clone()
	coin.Name = "Coin" .. index
	coin.CFrame = CFrame.new(ground(spot.X, spot.Y, spot.Z) + Vector3.new(0, 2.4, 0))
	coin.Anchored = true
	coin.CanCollide = false
	coin.CanQuery = false
	coin.CanTouch = true
	coin:SetAttribute("TutorialCoin", true)
	coin.Parent = zone
end
copy("Portal", ground(-226, 274, -26) + Vector3.new(0, 6, 0))

zone:SetAttribute("Origin", ground(-266, 274, 20))
zone.PrimaryPart = nil
local old = game.ServerStorage:FindFirstChild("Tutorial")
if old then
	old:Destroy()
end
zone.Parent = game.ServerStorage
-- El mapa original de Workspace ya está copiado en la zona: se guarda fuera de la vista
source.Parent = game.ServerStorage.UiBackups
return "ok"
