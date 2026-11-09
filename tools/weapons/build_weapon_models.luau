--[[
	build_weapon_models.luau
	Monta las armas modeladas en Blender (assets/models/VoteStand.blend, colección Weapons;
	asset 105431829976377 del grupo) como Tools en ServerStorage > WeaponModels.
	Misma estructura que ServerStorage > Weapons: Handle en el agarre y el resto de piezas
	soldadas (WeldConstraint) a lo largo del eje Y del Handle. Se ejecuta en Studio (Edit).
]]

local InsertService = game:GetService("InsertService")
local ServerStorage = game:GetService("ServerStorage")

local ASSET_ID = 105431829976377

-- Nombre en Blender → nombre de la Tool (en español, como las demás armas)
local NAMES = {
	Bow = "Arco",
	Crossbow = "Ballesta",
	Greatsword = "Mandoble",
	WorldDestroyer = "DestructorDeMundos",
	Rock = "Piedra",
	BattleAxe = "HachaDeGuerra",
	SpikedBat = "BateConClavos",
	FryingPan = "Sarten",
	Trident = "Tridente",
}

local PALETTE = {
	W_Wood = { Color3.fromRGB(150, 96, 56), Enum.Material.Wood },
	W_WoodDark = { Color3.fromRGB(90, 54, 32), Enum.Material.Wood },
	W_Steel = { Color3.fromRGB(200, 206, 218), Enum.Material.Metal },
	W_SteelDark = { Color3.fromRGB(78, 84, 100), Enum.Material.Metal },
	W_Gold = { Color3.fromRGB(255, 196, 70), Enum.Material.Metal },
	W_Leather = { Color3.fromRGB(116, 64, 38), Enum.Material.Fabric },
	W_String = { Color3.fromRGB(244, 238, 222), Enum.Material.SmoothPlastic },
	W_Stone = { Color3.fromRGB(132, 132, 142), Enum.Material.Slate },
	W_Red = { Color3.fromRGB(220, 40, 46), Enum.Material.SmoothPlastic },
	W_Black = { Color3.fromRGB(28, 28, 34), Enum.Material.SmoothPlastic },
	W_Bone = { Color3.fromRGB(236, 226, 196), Enum.Material.SmoothPlastic },
	W_Crystal = { Color3.fromRGB(190, 80, 255), Enum.Material.Neon },
	W_Rune = { Color3.fromRGB(70, 230, 255), Enum.Material.Neon },
}

local source = InsertService:LoadAsset(ASSET_ID)
local root = source:FindFirstChildWhichIsA("Model") or source

-- Agrupar las mallas por arma
local groups: { [string]: { MeshPart } } = {}
for _, part in root:GetDescendants() do
	if part:IsA("MeshPart") then
		local weapon = part.Name:match("^(.-)__")
		if weapon then
			groups[weapon] = groups[weapon] or {}
			table.insert(groups[weapon], part)
		end
	end
end

local folder = ServerStorage:FindFirstChild("WeaponModels") or Instance.new("Folder")
folder.Name = "WeaponModels"
folder.Parent = ServerStorage

local report = {}
for weapon, parts in groups do
	local toolName = NAMES[weapon] or weapon
	local old = folder:FindFirstChild(toolName)
	if old then
		old:Destroy()
	end
	-- El marcador W_Grip dice dónde se agarra
	local gripPoint: Vector3? = nil
	for _, part in parts do
		if part.Name:match("__W_Grip") then
			gripPoint = part.Position
		end
	end
	assert(gripPoint, "Sin marcador de agarre: " .. weapon)

	local tool = Instance.new("Tool")
	tool.Name = toolName
	tool.CanBeDropped = false
	tool.RequiresHandle = true
	tool.GripPos = Vector3.zero
	tool.GripUp = Vector3.new(0, 1, 0)
	tool.GripForward = Vector3.new(0, 0, -1)

	local handle = Instance.new("Part")
	handle.Name = "Handle"
	handle.Size = Vector3.new(0.4, 1.2, 0.4)
	handle.CFrame = CFrame.new(gripPoint :: Vector3)
	handle.Transparency = 1
	handle.CanCollide = false
	handle.CanQuery = false
	handle.Massless = true
	handle.Parent = tool

	local count = 0
	for _, part in parts do
		local matName = part.Name:match("__([%w_]+)") -- sin el sufijo ".001" del FBX
		if matName == "W_Grip" then
			continue
		end
		local look = PALETTE[matName]
		part.Name = matName :: string
		if look then
			part.Color = look[1]
			part.Material = look[2]
		end
		part.Anchored = false
		part.CanCollide = false
		part.CanQuery = false
		part.CanTouch = false
		part.Massless = true
		part.CastShadow = not (look and look[2] == Enum.Material.Neon)
		part.Parent = tool
		local weld = Instance.new("WeldConstraint")
		weld.Part0 = handle
		weld.Part1 = part
		weld.Parent = part
		count += 1
	end
	tool.Parent = folder
	table.insert(report, ("%s (%d piezas)"):format(toolName, count))
end
source:Destroy()
table.sort(report)
return table.concat(report, ", ")
