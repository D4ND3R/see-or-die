--[[
	build_leaderboard.luau
	Monta los tableros de clasificaciones globales del lobby (Workspace > Leaderboards > Board_<Id>, uno por tabla)
	con el modelo de Blender (assets/models/VoteStand.blend, colección Leaderboard; asset
	128867746722857 del grupo) y crea sus SurfaceGui. Se ejecuta en Studio (modo Edit).

	Board_<Id> (atributo BoardId)
	  Stand (mallas Board_*, colisiones)
	  Screen (Part) > SurfaceGui > Card > Header (Icon, Title) · List · Footer · Templates > Row
	  Banner (Part) > SurfaceGui > Title
	Los datos los pone LobbyLeaderboardClient (StatsRemote "Leaderboards").
]]

local InsertService = game:GetService("InsertService")

local ASSET_ID = 128867746722857
-- Un tablero por tabla de LeaderboardsConfig (Id), en las esquinas del lobby, mirando al
-- punto de aparición. Si mueves uno a mano, al volver a ejecutar se respeta su sitio.
local GROUND = 330.27
local FACING = Vector3.new(104, GROUND, -80)
local BOARDS = {
	{ Id = "Wins", Title = "TOP WINS", At = Vector3.new(140, GROUND, -114) },
	{ Id = "Kills", Title = "TOP KILLS", At = Vector3.new(70, GROUND, -112) },
}
local ROWS = 10

local TITLE_FONT = Font.new("rbxasset://fonts/families/LuckiestGuy.json")
local BODY_FONT = Font.new("rbxasset://fonts/families/FredokaOne.json")
local WHITE = Color3.new(1, 1, 1)
local NAVY = Color3.fromRGB(24, 22, 44)
local NAVY_LIGHT = Color3.fromRGB(46, 40, 82)
local GOLD = Color3.fromRGB(255, 205, 60)

local LOOKS = {
	Board_Stone = { Enum.Material.Slate, Color3.fromRGB(92, 88, 112) },
	Board_StoneTop = { Enum.Material.Slate, Color3.fromRGB(128, 122, 150) },
	Board_Wood = { Enum.Material.WoodPlanks, Color3.fromRGB(122, 74, 46) },
	Board_WoodDark = { Enum.Material.Wood, Color3.fromRGB(78, 46, 30) },
	Board_Gold = { Enum.Material.Metal, Color3.fromRGB(255, 196, 74) },
	Board_Accent = { Enum.Material.SmoothPlastic, Color3.fromRGB(214, 176, 52) },
	Board_Screen = { Enum.Material.SmoothPlastic, NAVY },
}

local function new(className: string, props: { [string]: any }, children: { Instance }?): Instance
	local item = Instance.new(className)
	for key, value in props do
		if key ~= "Parent" then
			(item :: any)[key] = value
		end
	end
	for _, child in children or {} do
		child.Parent = item
	end
	if props.Parent then
		item.Parent = props.Parent
	end
	return item
end

local function corner(scale: number): Instance
	return new("UICorner", { CornerRadius = UDim.new(scale, 0) })
end

local function textStroke(thickness: number): Instance
	return new("UIStroke", {
		Color = Color3.fromRGB(10, 8, 22),
		Thickness = thickness,
		StrokeSizingMode = Enum.StrokeSizingMode.ScaledSize,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual,
	})
end

local function label(props: { [string]: any }, children: { Instance }?): TextLabel
	local base = { BackgroundTransparency = 1, TextScaled = true, TextColor3 = WHITE, FontFace = BODY_FONT }
	for key, value in props do
		base[key] = value
	end
	return new("TextLabel", base, children) :: TextLabel
end

local function surface(name: string): SurfaceGui
	return new("SurfaceGui", {
		Name = name,
		Face = Enum.NormalId.Front,
		SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud,
		PixelsPerStud = 50,
		LightInfluence = 0,
		Brightness = 1.3,
		ResetOnSpawn = false,
	}) :: SurfaceGui
end

local function buildScreenGui(): SurfaceGui
	local gui = surface("SurfaceGui")
	local card = new("Frame", {
		Name = "Card",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = WHITE,
		BorderSizePixel = 0,
		Parent = gui,
	}, { new("UIGradient", { Rotation = 90, Color = ColorSequence.new(NAVY_LIGHT, NAVY) }) })
	-- Cabecera: icono + nombre de la tabla + puntos (qué tabla se ve)
	local header = new("Frame", {
		Name = "Header",
		Size = UDim2.fromScale(1, 0.13),
		BackgroundColor3 = GOLD,
		BorderSizePixel = 0,
		ZIndex = 2,
		Parent = card,
	}, { new("UIGradient", { Rotation = 90, Color = ColorSequence.new(WHITE, Color3.fromRGB(190, 190, 190)) }) })
	new("ImageLabel", {
		Name = "Icon",
		Size = UDim2.fromScale(0.13, 0.8),
		Position = UDim2.fromScale(0.04, 0.1),
		BackgroundTransparency = 1,
		ScaleType = Enum.ScaleType.Fit,
		ZIndex = 3,
		Parent = header,
	})
	label({
		Name = "Title",
		Text = "WINS",
		FontFace = TITLE_FONT,
		Size = UDim2.fromScale(0.77, 0.62),
		Position = UDim2.fromScale(0.19, 0.22),
		TextXAlignment = Enum.TextXAlignment.Left,
		ZIndex = 3,
		Parent = header,
	}, { textStroke(0.07) })
	-- Lista de puestos
	new("Frame", {
		Name = "List",
		Size = UDim2.fromScale(0.92, 0.76),
		Position = UDim2.fromScale(0.04, 0.155),
		BackgroundTransparency = 1,
		ZIndex = 2,
		Parent = card,
	}, {
		new("UIListLayout", { Padding = UDim.new(0.012, 0), SortOrder = Enum.SortOrder.LayoutOrder }),
	})
	label({
		Name = "Empty",
		Text = "Loading...",
		FontFace = TITLE_FONT,
		TextColor3 = Color3.fromRGB(190, 184, 230),
		Size = UDim2.fromScale(0.8, 0.07),
		Position = UDim2.fromScale(0.1, 0.48),
		ZIndex = 3,
		Parent = card,
	}, { textStroke(0.06) })
	label({
		Name = "Footer",
		Text = "GLOBAL TOP " .. ROWS,
		FontFace = TITLE_FONT,
		TextColor3 = Color3.fromRGB(170, 162, 220),
		Size = UDim2.fromScale(0.6, 0.045),
		Position = UDim2.fromScale(0.2, 0.938),
		ZIndex = 2,
		Parent = card,
	}, { textStroke(0.05) })
	-- Plantilla de fila
	local templates = new("Folder", { Name = "Templates", Parent = gui })
	local row = new("Frame", {
		Name = "Row",
		Size = UDim2.new(1, 0, 1 / ROWS, -4),
		BackgroundColor3 = Color3.fromRGB(14, 12, 30),
		BackgroundTransparency = 0.25,
		Visible = false,
		ZIndex = 3,
		Parent = templates,
	}, { corner(0.25) })
	label({
		Name = "Rank",
		Text = "1",
		FontFace = TITLE_FONT,
		Size = UDim2.fromScale(0.1, 0.7),
		Position = UDim2.fromScale(0.015, 0.15),
		ZIndex = 4,
		Parent = row,
	}, { textStroke(0.07) })
	new("ImageLabel", {
		Name = "Avatar",
		Size = UDim2.fromScale(0.09, 0.84),
		Position = UDim2.fromScale(0.12, 0.08),
		BackgroundColor3 = NAVY_LIGHT,
		ZIndex = 4,
		Parent = row,
	}, { new("UIAspectRatioConstraint", { AspectRatio = 1 }), corner(0.5) })
	label({
		Name = "PlayerName",
		Text = "Player",
		Size = UDim2.fromScale(0.5, 0.56),
		Position = UDim2.fromScale(0.23, 0.22),
		TextXAlignment = Enum.TextXAlignment.Left,
		ZIndex = 4,
		Parent = row,
	}, { textStroke(0.06) })
	label({
		Name = "Value",
		Text = "0",
		FontFace = TITLE_FONT,
		TextColor3 = GOLD,
		Size = UDim2.fromScale(0.24, 0.6),
		Position = UDim2.fromScale(0.74, 0.2),
		TextXAlignment = Enum.TextXAlignment.Right,
		ZIndex = 4,
		Parent = row,
	}, { textStroke(0.07) })
	return gui
end

local function buildBannerGui(text: string): SurfaceGui
	local gui = surface("SurfaceGui")
	label({
		Name = "Title",
		Text = text,
		FontFace = TITLE_FONT,
		Size = UDim2.fromScale(0.9, 0.7),
		Position = UDim2.fromScale(0.05, 0.17),
		Parent = gui,
	}, { textStroke(0.08) })
	return gui
end

-- Montaje
local folder = workspace:FindFirstChild("Leaderboards") or new("Folder", { Name = "Leaderboards", Parent = workspace })
local template = InsertService:LoadAsset(ASSET_ID)
local report = {}

local function build(spec: { Id: string, Title: string, At: Vector3 })
	local name = "Board_" .. spec.Id
	local old = folder:FindFirstChild(name)
	local root: CFrame
	if old and old:IsA("Model") then
		root = old:GetPivot()
		old:Destroy()
	else
		root = CFrame.lookAt(spec.At, Vector3.new(FACING.X, spec.At.Y, FACING.Z))
	end
	local board = new("Model", { Name = name }) :: Model
	board:SetAttribute("BoardId", spec.Id)
	local stand = new("Model", { Name = "Stand", Parent = board })
	for _, source in template:GetDescendants() do
		if source:IsA("MeshPart") then
			local part = source:Clone()
			local look = LOOKS[part.Name]
			if look then
				part.Material, part.Color = look[1], look[2]
			end
			part.Anchored = true
			part.CanCollide = false
			part.CanQuery = false
			part.CanTouch = false
			part.CFrame = root * (CFrame.new(source.Position) * source.CFrame.Rotation)
			part.Parent = stand
		end
	end
	local function at(x: number, y: number, z: number): CFrame
		return root * CFrame.new(x, y, z)
	end
	local function collider(size: Vector3, cframe: CFrame)
		new("Part", {
			Name = "Collider",
			Size = size,
			CFrame = cframe,
			Anchored = true,
			Transparency = 1,
			CanQuery = false,
			CanTouch = false,
			Parent = stand,
		})
	end
	collider(Vector3.new(15, 1.5, 4.2), at(0, 0.75, 0))
	collider(Vector3.new(14.1, 15, 1.2), at(0, 9, 0))
	local screen = new("Part", {
		Name = "Screen",
		Size = Vector3.new(10.8, 11, 0.1),
		CFrame = at(0, 8.6, -0.3),
		Anchored = true,
		CanCollide = false,
		CanQuery = false,
		CanTouch = false,
		Color = NAVY,
		Material = Enum.Material.SmoothPlastic,
		Parent = board,
	})
	buildScreenGui().Parent = screen
	local banner = new("Part", {
		Name = "Banner",
		Size = Vector3.new(12, 2.4, 0.05),
		CFrame = at(0, 16.2, -0.84),
		Anchored = true,
		CanCollide = false,
		CanQuery = false,
		CanTouch = false,
		Transparency = 1,
		Parent = board,
	})
	buildBannerGui(spec.Title).Parent = banner
	board.WorldPivot = root
	board.Parent = folder
	table.insert(report, name)
end

-- El tablero único de antes ya no se usa
local single = folder:FindFirstChild("Board")
if single then
	single:Destroy()
end
for _, spec in BOARDS do
	build(spec)
end
template:Destroy()
return table.concat(report, ", ")
