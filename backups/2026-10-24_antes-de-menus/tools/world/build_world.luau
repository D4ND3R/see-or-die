--[[
	build_world.luau
	Se ejecuta a través de tools/ui/run.luau (recibe { Kit = kit }). Crea como instancias
	editables lo que el juego necesita en el mundo:

	  ServerStorage > Weapons      Puno, Martillo, Escopeta, Bazuca (y el icono de todas)
	  ReplicatedStorage > Assets   Coin, Mine, Crown, Rocket (plantillas)
	  Workspace > WinnerStage      escenario de la cinemática de ganadores

	PLACEHOLDER: las armas nuevas están hechas con piezas básicas; puedes sustituir sus
	piezas (manteniendo la Tool, el Handle y el Attachment "Muzzle" de las armas de fuego).
	Lo que ya existe no se toca salvo que esté en la lista de regenerar.
]]

local args = ...
local kit = args.Kit
local make, img = kit.make, kit.img
local log = kit.log
local REBUILD = kit.rebuild

local ServerStorage = game:GetService("ServerStorage")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local function part(name: string, size: Vector3, cframe: CFrame, color: Color3, material: Enum.Material?, shape: Enum.PartType?): Part
	return make("Part", {
		Name = name,
		Size = size,
		CFrame = cframe,
		Color = color,
		Material = material or Enum.Material.SmoothPlastic,
		Shape = shape or Enum.PartType.Block,
		TopSurface = Enum.SurfaceType.Smooth,
		BottomSurface = Enum.SurfaceType.Smooth,
		CanCollide = false,
		Massless = true,
	}) :: Part
end

-- Suelda las piezas al Handle (como la Espada original)
local function weldAll(tool: Tool)
	local handle = tool:FindFirstChild("Handle")
	for _, item in tool:GetChildren() do
		if item:IsA("BasePart") and item ~= handle then
			make("WeldConstraint", { Part0 = handle, Part1 = item, Parent = item })
		end
	end
end

local function newTool(name: string, icon: string, requiresHandle: boolean): Tool
	return make("Tool", {
		Name = name,
		TextureId = img(icon),
		RequiresHandle = requiresHandle,
		CanBeDropped = false,
		ToolTip = name,
	}) :: Tool
end

--------------------------------------------------------------------------------
-- Armas
--------------------------------------------------------------------------------
local weapons = ServerStorage:FindFirstChild("Weapons") or make("Folder", { Name = "Weapons", Parent = ServerStorage })
local BUILDERS: { [string]: () -> Tool } = {
	Puno = function()
		-- Sin piezas: con skin, el servidor pone unos guantes al equiparlo
		local tool = newTool("Puno", "IconFists", false)
		tool.ToolTip = "Puño limpio"
		return tool
	end,
	Martillo = function()
		local tool = newTool("Martillo", "IconMace", true)
		local wood = Color3.fromRGB(130, 85, 50)
		local metal = Color3.fromRGB(120, 125, 135)
		part("Handle", Vector3.new(0.32, 1.2, 0.32), CFrame.new(0, 0, 0), wood, Enum.Material.Wood).Parent = tool
		part("Shaft", Vector3.new(0.28, 2.2, 0.28), CFrame.new(0, 1.7, 0), wood, Enum.Material.Wood).Parent = tool
		part("Head", Vector3.new(1.6, 0.9, 0.9), CFrame.new(0, 3, 0), metal, Enum.Material.Metal).Parent = tool
		part("Band", Vector3.new(1.65, 0.2, 0.95), CFrame.new(0, 3, 0), Color3.fromRGB(220, 180, 60), Enum.Material.Metal).Parent = tool
		weldAll(tool)
		tool.ToolTip = "Martillo"
		return tool
	end,
	Escopeta = function()
		local tool = newTool("Escopeta", "IconPistol", true)
		local wood = Color3.fromRGB(110, 70, 45)
		local metal = Color3.fromRGB(60, 62, 70)
		-- El cañón apunta hacia +Y del Handle (hacia delante al sostenerla)
		local handle = part("Handle", Vector3.new(0.35, 0.9, 0.45), CFrame.new(0, 0, 0), wood, Enum.Material.Wood)
		handle.Parent = tool
		part("Body", Vector3.new(0.45, 1.1, 0.6), CFrame.new(0, 0.85, 0.05), metal, Enum.Material.Metal).Parent = tool
		part("Barrel", Vector3.new(2.4, 0.26, 0.26), CFrame.new(-0.08, 2.5, 0.1) * CFrame.Angles(0, 0, math.rad(90)), metal, Enum.Material.Metal, Enum.PartType.Cylinder).Parent = tool
		part("Barrel2", Vector3.new(2.4, 0.26, 0.26), CFrame.new(0.08, 2.5, 0.1) * CFrame.Angles(0, 0, math.rad(90)), metal, Enum.Material.Metal, Enum.PartType.Cylinder).Parent = tool
		part("Pump", Vector3.new(0.4, 0.7, 0.4), CFrame.new(0, 1.9, -0.18), wood, Enum.Material.Wood).Parent = tool
		make("Attachment", { Name = "Muzzle", Position = Vector3.new(0, 3.75, 0.1), Parent = handle })
		weldAll(tool)
		tool.ToolTip = "Escopeta"
		return tool
	end,
	Bazuca = function()
		local tool = newTool("Bazuca", "IconRocket", true)
		local green = Color3.fromRGB(70, 110, 60)
		local dark = Color3.fromRGB(45, 48, 52)
		local handle = part("Handle", Vector3.new(0.35, 0.8, 0.45), CFrame.new(0, 0, 0), dark, Enum.Material.Metal)
		handle.Parent = tool
		part("Tube", Vector3.new(4.2, 0.8, 0.8), CFrame.new(0, 1.2, 0.35) * CFrame.Angles(0, 0, math.rad(90)), green, Enum.Material.Metal, Enum.PartType.Cylinder).Parent = tool
		part("Front", Vector3.new(0.4, 0.95, 0.95), CFrame.new(0, 3.2, 0.35) * CFrame.Angles(0, 0, math.rad(90)), dark, Enum.Material.Metal, Enum.PartType.Cylinder).Parent = tool
		part("Back", Vector3.new(0.4, 0.95, 0.95), CFrame.new(0, -0.8, 0.35) * CFrame.Angles(0, 0, math.rad(90)), dark, Enum.Material.Metal, Enum.PartType.Cylinder).Parent = tool
		part("Sight", Vector3.new(0.15, 0.4, 0.3), CFrame.new(0, 1.6, -0.15), dark, Enum.Material.Metal).Parent = tool
		make("Attachment", { Name = "Muzzle", Position = Vector3.new(0, 3.5, 0.35), Parent = handle })
		weldAll(tool)
		tool.ToolTip = "Bazuca"
		return tool
	end,
}
for name, build in BUILDERS do
	local existing = weapons:FindFirstChild(name)
	if existing and REBUILD[name] then
		existing:Destroy()
		existing = nil
	end
	if not existing then
		build().Parent = weapons
		table.insert(log, "CREATED ServerStorage.Weapons." .. name)
	end
end
for toolName, icon in { Espada = "IconKatana", Baston = "IconStaff", Puno = "IconFists", Martillo = "IconMace", Escopeta = "IconPistol", Bazuca = "IconRocket" } do
	local tool = weapons:FindFirstChild(toolName)
	if tool and tool:IsA("Tool") and tool.TextureId == "" then
		tool.TextureId = img(icon)
		table.insert(log, "ICON    ServerStorage.Weapons." .. toolName)
	end
end

--------------------------------------------------------------------------------
-- Plantillas
--------------------------------------------------------------------------------
local assets = ReplicatedStorage:FindFirstChild("Assets") or make("Folder", { Name = "Assets", Parent = ReplicatedStorage })
local function template(name: string, build: () -> Instance)
	local existing = assets:FindFirstChild(name)
	if existing and REBUILD[name] then
		existing:Destroy()
		existing = nil
	end
	if not existing then
		build().Parent = assets
		table.insert(log, "CREATED ReplicatedStorage.Assets." .. name)
	end
end

template("Coin", function()
	-- Cilindro con el eje en X: queda de canto y gira sobre Y (WorldFxClient)
	local coin = part("Coin", Vector3.new(0.35, 2.2, 2.2), CFrame.new(), Color3.fromRGB(255, 196, 40), Enum.Material.SmoothPlastic, Enum.PartType.Cylinder)
	coin.Massless = false
	coin.Anchored = true
	for _, face in { Enum.NormalId.Left, Enum.NormalId.Right } do
		make("Decal", { Name = "Face", Face = face, Texture = img("IconCoin"), Parent = coin })
	end
	make("PointLight", { Color = Color3.fromRGB(255, 210, 80), Range = 8, Brightness = 1.2, Parent = coin })
	make("Sparkles", { SparkleColor = Color3.fromRGB(255, 230, 120), Parent = coin })
	return coin
end)

template("Mine", function()
	local mine = part("Mine", Vector3.new(0.35, 2, 2), CFrame.new(), Color3.fromRGB(45, 45, 50), Enum.Material.Metal, Enum.PartType.Cylinder)
	mine.Anchored = true
	return mine
end)

template("Crown", function()
	local gold = Color3.fromRGB(255, 200, 40)
	local model = make("Model", { Name = "Crown" }) :: Model
	local base = part("Base", Vector3.new(0.5, 1.7, 1.7), CFrame.Angles(0, 0, math.rad(90)), gold, Enum.Material.Metal, Enum.PartType.Cylinder)
	base.Parent = model
	model.PrimaryPart = base
	for index = 0, 4 do
		local angle = math.rad(index * 72)
		local position = Vector3.new(math.cos(angle) * 0.7, 0.45, math.sin(angle) * 0.7)
		part("Spike", Vector3.new(0.28, 0.6, 0.28), CFrame.new(position) * CFrame.Angles(0, -angle, 0), gold, Enum.Material.Metal).Parent = model
		part("Gem", Vector3.new(0.24, 0.24, 0.24), CFrame.new(position + Vector3.new(0, 0.38, 0)), Color3.fromRGB(255, 70, 90), Enum.Material.Neon, Enum.PartType.Ball).Parent = model
	end
	return model
end)

template("Rocket", function()
	local rocket = part("Rocket", Vector3.new(0.6, 0.6, 2.2), CFrame.new(), Color3.fromRGB(90, 100, 110), Enum.Material.Metal)
	rocket.Anchored = true
	local attachment = make("Attachment", { Name = "Exhaust", Position = Vector3.new(0, 0, 1.1), Parent = rocket })
	make("Fire", { Size = 2, Heat = 6, Color = Color3.fromRGB(255, 140, 40), SecondaryColor = Color3.fromRGB(255, 230, 120), Parent = rocket })
	make("ParticleEmitter", {
		Name = "Smoke",
		Texture = "rbxassetid://" .. tostring(kit.vfxTexture("smoke")),
		Rate = 40,
		Lifetime = NumberRange.new(0.4, 0.8),
		Speed = NumberRange.new(1, 2),
		Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.6), NumberSequenceKeypoint.new(1, 1.6) }),
		Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.3), NumberSequenceKeypoint.new(1, 1) }),
		Parent = attachment,
	})
	return rocket
end)

--------------------------------------------------------------------------------
-- Escenario de ganadores
--------------------------------------------------------------------------------
local stage = workspace:FindFirstChild("WinnerStage")
if stage and REBUILD.WinnerStage then
	stage:Destroy()
	stage = nil
end
if not stage then
	local origin = CFrame.new(0, 600, 0)
	local model = make("Model", { Name = "WinnerStage", ModelStreamingMode = Enum.ModelStreamingMode.Persistent }) :: Model
	local function stagePart(name: string, size: Vector3, offset: CFrame, color: Color3, material: Enum.Material?): Part
		local created = part(name, size, origin * offset, color, material)
		created.Anchored = true
		created.CanCollide = true
		created.Massless = false
		created.Parent = model
		return created
	end
	local floor = stagePart("Floor", Vector3.new(90, 2, 60), CFrame.new(0, -1, 0), Color3.fromRGB(250, 236, 200))
	model.PrimaryPart = floor
	stagePart("Carpet", Vector3.new(40, 0.2, 26), CFrame.new(0, 0.1, 4), Color3.fromRGB(200, 50, 70), Enum.Material.Fabric)
	local backdrop = stagePart("Backdrop", Vector3.new(90, 40, 2), CFrame.new(0, 19, 18), Color3.fromRGB(70, 90, 200))
	local gui = make("SurfaceGui", { Face = Enum.NormalId.Front, PixelsPerStud = 20, LightInfluence = 0, Parent = backdrop })
	kit.label("Title", {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromScale(0.5, 0.08),
		Size = UDim2.fromScale(0.6, 0.18),
		Font = Enum.Font.LuckiestGuy,
		Text = "¡GANADORES!",
		TextColor3 = kit.GOLD,
		StrokeThickness = 6,
		Parent = gui,
	})
	make("ImageLabel", {
		Name = "Trophy",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromScale(0.5, 0.26),
		Size = UDim2.fromScale(0.16, 0.36),
		BackgroundTransparency = 1,
		Image = img("IconTrophy"),
		ScaleType = Enum.ScaleType.Fit,
		Parent = gui,
	})
	-- La cara frontal (−Z) de la pared es la que ve la cámara

	local pads = make("Folder", { Name = "Pads", Parent = model })
	local layout = {
		{ 0, 4, 2 },
		{ -6, 3, 3 },
		{ 6, 3, 3 },
		{ -12, 2, 4.5 },
		{ 12, 2, 4.5 },
		{ -18, 1.4, 6 },
		{ 18, 1.4, 6 },
		{ 0, 1.4, -4 },
	}
	for index, info in layout do
		local x, height, z = info[1], info[2], info[3]
		local position = Vector3.new(x, height / 2, z)
		local pad = part("Pad" .. index, Vector3.new(5, height, 5), origin * CFrame.lookAt(position, position + Vector3.new(0, 0, -1)), if index == 1 then Color3.fromRGB(255, 200, 40) elseif index <= 3 then Color3.fromRGB(200, 205, 215) else Color3.fromRGB(205, 140, 80), Enum.Material.SmoothPlastic)
		pad.Anchored = true
		pad.CanCollide = true
		pad.Massless = false
		pad.Parent = pads
	end
	local center = origin.Position + Vector3.new(0, 5, 2)
	for name, offset in { CameraStart = Vector3.new(14, 12, -42), CameraEnd = Vector3.new(0, 6, -20) } do
		local marker = part(name, Vector3.new(1, 1, 1), CFrame.lookAt(center + offset, center), Color3.new(1, 1, 1))
		marker.Anchored = true
		marker.Transparency = 1
		marker.CanQuery = false
		marker.CanTouch = false
		marker.Parent = model
	end
	for _, x in { -30, 30 } do
		local lamp = stagePart("Lamp", Vector3.new(1, 1, 1), CFrame.new(x, 16, -12), Color3.new(1, 1, 1), Enum.Material.Neon)
		make("SpotLight", { Face = Enum.NormalId.Back, Range = 50, Angle = 60, Brightness = 3, Parent = lamp })
		lamp.CFrame = CFrame.lookAt(lamp.Position, origin.Position + Vector3.new(0, 3, 3))
	end
	local confetti = stagePart("Confetti", Vector3.new(60, 1, 20), CFrame.new(0, 26, 4), Color3.new(1, 1, 1))
	confetti.Transparency = 1
	confetti.CanCollide = false
	make("ParticleEmitter", {
		Name = "Confetti",
		Texture = "rbxassetid://" .. tostring(kit.vfxTexture("confetti")),
		EmissionDirection = Enum.NormalId.Bottom,
		Rate = 25,
		Lifetime = NumberRange.new(3, 5),
		Speed = NumberRange.new(4, 8),
		SpreadAngle = Vector2.new(30, 30),
		RotSpeed = NumberRange.new(-180, 180),
		Rotation = NumberRange.new(0, 360),
		Size = NumberSequence.new(0.6),
		Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 90, 120)),
			ColorSequenceKeypoint.new(0.5, Color3.fromRGB(255, 220, 80)),
			ColorSequenceKeypoint.new(1, Color3.fromRGB(90, 200, 255)),
		}),
		Parent = confetti,
	})
	model.Parent = workspace
	table.insert(log, "CREATED Workspace.WinnerStage")
end

return "ok"
