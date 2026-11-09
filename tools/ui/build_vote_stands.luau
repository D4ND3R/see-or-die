--[[
	build_vote_stands.luau
	Monta los tres stands de votación de mapas (Workspace > MapChoose > A/B/C) con el
	modelo de Blender (assets/models/VoteStand.blend, asset 83647495318045 del grupo) y
	crea su SurfaceGui. Se ejecuta en Studio (modo Edit) con loadstring.

	Cada stand conserva lo que espera VotationManager:
	  · Vote (Part invisible sobre la base): se vota pisándola
	  · MapName (pantalla dentro del marco) > SurfaceGui > Card > ... (ver buildGui)
	Los colores de cada opción están en ACCENTS.
]]

local InsertService = game:GetService("InsertService")

local ASSET_ID = 80743628400151 -- VoteStand v2 (piezas apoyadas en el suelo)
local SCALE = 0.92 -- tamaño del stand (1 = el de Blender: 18.8 studs de ancho)
local SPREAD = 1.4 -- studs que se separan A y C de B (para que los tejados no se toquen)
local ACCENTS = {
	A = Color3.fromRGB(255, 92, 92),
	B = Color3.fromRGB(72, 172, 255),
	C = Color3.fromRGB(98, 222, 128),
}

local TITLE_FONT = Font.new("rbxasset://fonts/families/LuckiestGuy.json")
local BODY_FONT = Font.new("rbxasset://fonts/families/FredokaOne.json")

local WHITE = Color3.new(1, 1, 1)
local NAVY = Color3.fromRGB(24, 22, 44)
local NAVY_LIGHT = Color3.fromRGB(46, 40, 82)

-- Material y color de cada malla (nombre de la malla sin "Stand_")
local function meshLook(name: string, accent: Color3): (Enum.Material, Color3)
	if name == "Stone" then
		return Enum.Material.Slate, Color3.fromRGB(92, 88, 112)
	elseif name == "StoneTop" then
		return Enum.Material.Slate, Color3.fromRGB(128, 122, 150)
	elseif name == "Wood" then
		return Enum.Material.WoodPlanks, Color3.fromRGB(122, 74, 46)
	elseif name == "WoodDark" then
		return Enum.Material.Wood, Color3.fromRGB(78, 46, 30)
	elseif name == "Gold" then
		return Enum.Material.Metal, Color3.fromRGB(255, 196, 74)
	elseif name == "Accent" then
		return Enum.Material.SmoothPlastic, accent:Lerp(Color3.new(0, 0, 0), 0.18)
	elseif name == "Glow" then
		return Enum.Material.Neon, accent
	elseif name == "Lantern" then
		return Enum.Material.Neon, Color3.fromRGB(255, 196, 110)
	end
	return Enum.Material.SmoothPlastic, Color3.fromRGB(200, 200, 200)
end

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

local function corner(scale: number): UICorner
	return new("UICorner", { CornerRadius = UDim.new(scale, 0) }) :: UICorner
end

local function stroke(color: Color3, thickness: number, transparency: number?): UIStroke
	return new("UIStroke", {
		Color = color,
		Thickness = thickness,
		Transparency = transparency or 0,
		StrokeSizingMode = Enum.StrokeSizingMode.ScaledSize,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
	}) :: UIStroke
end

local function textStroke(thickness: number): UIStroke
	return new("UIStroke", {
		Color = Color3.fromRGB(10, 8, 22),
		Thickness = thickness,
		StrokeSizingMode = Enum.StrokeSizingMode.ScaledSize,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual,
	}) :: UIStroke
end

local function label(props: { [string]: any }, children: { Instance }?): TextLabel
	local base = {
		BackgroundTransparency = 1,
		TextScaled = true,
		TextColor3 = WHITE,
		FontFace = BODY_FONT,
	}
	for key, value in props do
		base[key] = value
	end
	return new("TextLabel", base, children) :: TextLabel
end

-- Cartel de la pantalla (todo en Scale, editable en Studio)
local function buildGui(letter: string, accent: Color3): SurfaceGui
	local gui = new("SurfaceGui", {
		Name = "SurfaceGui",
		Face = Enum.NormalId.Front,
		SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud,
		PixelsPerStud = 60,
		LightInfluence = 0,
		Brightness = 1.4,
		ZOffset = 0,
		ResetOnSpawn = false,
	}) :: SurfaceGui

	local card = new("Frame", {
		Name = "Card",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = WHITE,
		BorderSizePixel = 0,
	}, {
		new("UIGradient", {
			Rotation = 90,
			Color = ColorSequence.new(NAVY_LIGHT, NAVY),
		}),
	})
	card.Parent = gui

	-- Brillo diagonal del color de la opción
	new("Frame", {
		Name = "Glow",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = accent,
		BackgroundTransparency = 0,
		BorderSizePixel = 0,
		ZIndex = 1,
		Parent = card,
	}, {
		new("UIGradient", {
			Rotation = 120,
			Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 0.55),
				NumberSequenceKeypoint.new(0.45, 0.95),
				NumberSequenceKeypoint.new(1, 1),
			}),
		}),
	})

	-- Cabecera: placa con la letra + "MAP A"
	local header = new("Frame", {
		Name = "Header",
		Size = UDim2.fromScale(1, 0.2),
		BackgroundColor3 = accent,
		BorderSizePixel = 0,
		ZIndex = 2,
		Parent = card,
	}, {
		new("UIGradient", {
			Rotation = 90,
			Color = ColorSequence.new(accent:Lerp(WHITE, 0.25), accent:Lerp(Color3.new(0, 0, 0), 0.15)),
		}),
	})
	label({
		Name = "Title",
		Text = "MAP " .. letter,
		FontFace = TITLE_FONT,
		Size = UDim2.fromScale(0.46, 0.62),
		Position = UDim2.fromScale(0.235, 0.22),
		TextXAlignment = Enum.TextXAlignment.Left,
		ZIndex = 3,
		Parent = header,
	}, { textStroke(0.07) })
	label({
		Name = "Leading",
		Text = "LEADING",
		FontFace = TITLE_FONT,
		Size = UDim2.fromScale(0.26, 0.52),
		Position = UDim2.fromScale(0.71, 0.24),
		BackgroundTransparency = 0,
		BackgroundColor3 = Color3.fromRGB(255, 206, 70),
		TextColor3 = Color3.fromRGB(70, 38, 10),
		Visible = false,
		ZIndex = 3,
		Parent = header,
	}, {
		corner(0.5),
		new("UIPadding", {
			PaddingTop = UDim.new(0.16, 0),
			PaddingBottom = UDim.new(0.12, 0),
			PaddingLeft = UDim.new(0.08, 0),
			PaddingRight = UDim.new(0.08, 0),
		}),
	})
	local badge = new("Frame", {
		Name = "Badge",
		Size = UDim2.fromScale(0.17, 1.2),
		Position = UDim2.fromScale(0.025, 0.1),
		BackgroundColor3 = NAVY,
		ZIndex = 4,
		Parent = header,
	}, {
		new("UIAspectRatioConstraint", { AspectRatio = 1 }),
		corner(0.5),
		stroke(WHITE, 0.07),
	})
	label({
		Name = "Letter",
		Text = letter,
		FontFace = TITLE_FONT,
		TextColor3 = accent,
		Size = UDim2.fromScale(0.7, 0.7),
		Position = UDim2.fromScale(0.15, 0.2),
		ZIndex = 5,
		Parent = badge,
	})

	-- Imagen grande del mapa (render; atributo Thumbnail del modelo del mapa)
	local picture = new("Frame", {
		Name = "Picture",
		Size = UDim2.fromScale(0.92, 0.53),
		Position = UDim2.fromScale(0.04, 0.225),
		BackgroundColor3 = accent:Lerp(NAVY, 0.55),
		ClipsDescendants = true,
		ZIndex = 2,
		Parent = card,
	}, {
		corner(0.06),
		stroke(accent:Lerp(WHITE, 0.2), 0.018),
		new("UIGradient", {
			Rotation = 135,
			Color = ColorSequence.new(WHITE, Color3.fromRGB(150, 150, 170)),
		}),
	})
	-- Mientras no hay imagen: interrogación grande
	label({
		Name = "Placeholder",
		Text = "?",
		FontFace = TITLE_FONT,
		TextColor3 = accent:Lerp(WHITE, 0.45),
		TextTransparency = 0.15,
		Size = UDim2.fromScale(0.5, 0.62),
		Position = UDim2.fromScale(0.25, 0.08),
		ZIndex = 3,
		Parent = picture,
	}, { textStroke(0.05) })
	new("ImageLabel", {
		Name = "Thumbnail",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		ScaleType = Enum.ScaleType.Crop,
		Image = "",
		Visible = false,
		ZIndex = 4,
		Parent = picture,
	}, { corner(0.06) })
	-- Franja oscura con el nombre del mapa sobre el borde de abajo de la imagen
	local nameBar = new("Frame", {
		Name = "NameBar",
		Size = UDim2.fromScale(1, 0.34),
		Position = UDim2.fromScale(0, 0.66),
		BackgroundColor3 = Color3.fromRGB(8, 6, 18),
		BorderSizePixel = 0,
		ZIndex = 5,
		Parent = picture,
	}, {
		new("UIGradient", {
			Rotation = 90,
			Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 1),
				NumberSequenceKeypoint.new(0.45, 0.35),
				NumberSequenceKeypoint.new(1, 0.1),
			}),
		}),
	})
	label({
		Name = "MapName",
		Text = "Waiting...",
		FontFace = TITLE_FONT,
		Size = UDim2.fromScale(0.92, 0.62),
		Position = UDim2.fromScale(0.04, 0.32),
		ZIndex = 6,
		Parent = nameBar,
	}, { textStroke(0.06) })

	-- Fila de abajo: votos a la izquierda, barra con el porcentaje a la derecha
	local votes = new("Frame", {
		Name = "Votes",
		Size = UDim2.fromScale(0.27, 0.12),
		Position = UDim2.fromScale(0.04, 0.775),
		BackgroundTransparency = 1,
		ZIndex = 2,
		Parent = card,
	})
	label({
		Name = "Count",
		Text = "0",
		FontFace = TITLE_FONT,
		TextColor3 = accent:Lerp(WHITE, 0.35),
		Size = UDim2.fromScale(0.42, 1),
		Position = UDim2.fromScale(0, 0),
		TextXAlignment = Enum.TextXAlignment.Right,
		ZIndex = 3,
		Parent = votes,
	}, { textStroke(0.06) })
	label({
		Name = "Label",
		Text = "VOTES",
		FontFace = TITLE_FONT,
		TextColor3 = Color3.fromRGB(205, 200, 235),
		Size = UDim2.fromScale(0.54, 0.5),
		Position = UDim2.fromScale(0.46, 0.3),
		TextXAlignment = Enum.TextXAlignment.Left,
		ZIndex = 3,
		Parent = votes,
	}, { textStroke(0.06) })

	local bar = new("Frame", {
		Name = "Bar",
		Size = UDim2.fromScale(0.62, 0.075),
		Position = UDim2.fromScale(0.34, 0.8),
		BackgroundColor3 = Color3.fromRGB(14, 12, 28),
		ZIndex = 2,
		Parent = card,
	}, {
		corner(0.5),
		stroke(Color3.fromRGB(90, 82, 140), 0.12),
	})
	new("Frame", {
		Name = "Fill",
		Size = UDim2.fromScale(0, 1),
		BackgroundColor3 = accent,
		ZIndex = 3,
		Parent = bar,
	}, {
		corner(0.5),
		new("UIGradient", {
			Rotation = 90,
			Color = ColorSequence.new(accent:Lerp(WHITE, 0.35), accent),
		}),
	})
	label({
		Name = "Percent",
		Text = "0%",
		FontFace = TITLE_FONT,
		Size = UDim2.fromScale(0.4, 0.8),
		Position = UDim2.fromScale(0.3, 0.12),
		ZIndex = 4,
		Parent = bar,
	}, { textStroke(0.1) })

	label({
		Name = "Hint",
		Text = "STAND ON THE CIRCLE TO VOTE",
		Size = UDim2.fromScale(0.86, 0.06),
		Position = UDim2.fromScale(0.07, 0.915),
		TextColor3 = Color3.fromRGB(190, 184, 225),
		ZIndex = 2,
		Parent = card,
	})

	-- Compatibilidad: TextLabel con el texto plano (por si algún script antiguo lo lee)
	label({
		Name = "TextLabel",
		Text = "",
		Visible = false,
		Size = UDim2.fromScale(0, 0),
		Parent = gui,
	})
	return gui
end

local function buildLetterGui(letter: string, accent: Color3): SurfaceGui
	local gui = new("SurfaceGui", {
		Name = "LetterGui",
		Face = Enum.NormalId.Front,
		SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud,
		PixelsPerStud = 60,
		LightInfluence = 0,
		Brightness = 2,
	}) :: SurfaceGui
	label({
		Name = "Letter",
		Text = letter,
		FontFace = TITLE_FONT,
		TextColor3 = WHITE,
		Size = UDim2.fromScale(0.8, 0.8),
		Position = UDim2.fromScale(0.1, 0.14),
		Parent = gui,
	}, { textStroke(0.08) })
	return gui
end

local source = InsertService:LoadAsset(ASSET_ID)
local template = source:FindFirstChildWhichIsA("Model") :: Model
assert(template, "El asset no trae un Model")

local mapChoose = workspace:WaitForChild("MapChoose")
local report = {}

-- Pivote guardado (suelo y orientación de la plataforma original), sin separar
local function basePivot(holder: Model): CFrame
	local pivot = holder:GetAttribute("StandPivot")
	if typeof(pivot) == "CFrame" then
		return pivot
	end
	local oldVote = holder:FindFirstChild("Vote") :: BasePart
	local ground = oldVote.Position.Y - oldVote.Size.Y / 2
	local cframe = CFrame.new(oldVote.Position.X, ground, oldVote.Position.Z) * oldVote.CFrame.Rotation
	holder:SetAttribute("StandPivot", cframe)
	return cframe
end
local centerPivot = basePivot(mapChoose:FindFirstChild("B") :: Model)

for letter, accent in ACCENTS do
	local holder = mapChoose:FindFirstChild(letter) :: Model
	local rootCFrame = basePivot(holder)
	local away = rootCFrame.Position - centerPivot.Position
	if away.Magnitude > 0.5 then
		rootCFrame = rootCFrame + away.Unit * SPREAD
	end
	holder:ClearAllChildren()

	local stand = template:Clone()
	stand.Name = "Stand"
	for _, part in stand:GetDescendants() do
		if part:IsA("MeshPart") then
			local material, color = meshLook((part.Name:gsub("^Stand_", "")), accent)
			part.Material = material
			part.Color = color
			part.Anchored = true
			part.CanCollide = false
			part.CanQuery = false
			part.CanTouch = false
			part.CastShadow = part.Name ~= "Stand_Glow" and part.Name ~= "Stand_Lantern"
			part.Size *= SCALE
			part.CFrame = rootCFrame * (CFrame.new(part.Position * SCALE) * part.CFrame.Rotation)
		end
	end
	stand.Parent = holder

	local function local3(x: number, y: number, z: number): CFrame
		return rootCFrame * CFrame.new(x * SCALE, y * SCALE, z * SCALE)
	end
	local function collider(name: string, size: Vector3, at: CFrame, shape: Enum.PartType?)
		new("Part", {
			Name = name,
			Size = size * SCALE,
			CFrame = at,
			Shape = shape or Enum.PartType.Block,
			Anchored = true,
			Transparency = 1,
			CanQuery = false,
			CanTouch = false,
			Parent = stand,
		})
	end
	-- Colisión sencilla: base (dos cilindros) y postes
	collider("Collider_Base", Vector3.new(0.7, 14.6, 14.6), local3(0, 0.35, 0) * CFrame.Angles(0, 0, math.rad(90)), Enum.PartType.Cylinder)
	collider("Collider_Top", Vector3.new(0.45, 13, 13), local3(0, 0.925, 0) * CFrame.Angles(0, 0, math.rad(90)), Enum.PartType.Cylinder)
	for _, x in { -6.1, 6.1 } do
		collider("Collider_Post", Vector3.new(1.9, 17.6, 1.9), local3(x, 8.8, 2.4))
	end
	collider("Collider_Board", Vector3.new(12, 10.2, 0.8), local3(0, 10.6, 2.4))

	-- Luces
	local lantern = stand:FindFirstChild("Stand_Lantern")
	for _, x in { -7.3, 7.3 } do
		local anchor = new("Attachment", { Name = "LanternLight", Parent = stand:FindFirstChild("Stand_Gold") }) :: Attachment
		anchor.WorldCFrame = local3(x, 15.5, 2.25)
		new("PointLight", { Color = Color3.fromRGB(255, 196, 110), Range = 14, Brightness = 1.6, Shadows = false, Parent = anchor })
	end
	local glow = stand:FindFirstChild("Stand_Glow")
	if glow then
		local anchor = new("Attachment", { Name = "RuneLight", Parent = glow }) :: Attachment
		anchor.WorldCFrame = local3(0, 2.5, 0)
		new("PointLight", { Color = accent, Range = 16, Brightness = 1.2, Shadows = false, Parent = anchor })
	end
	local _ = lantern

	-- Zona de voto (lo que pisa el jugador)
	new("Part", {
		Name = "Vote",
		Size = Vector3.new(11.5, 1.2, 11.5) * SCALE,
		CFrame = local3(0, 1.75, 0),
		Anchored = true,
		CanCollide = false,
		CanQuery = false,
		Transparency = 1,
		Parent = holder,
	})

	-- Pantalla dentro del marco
	local screen = new("Part", {
		Name = "MapName",
		Size = Vector3.new(10.6 * SCALE, 8.8 * SCALE, 0.2),
		CFrame = local3(0, 10.6, 2.15),
		Anchored = true,
		CanCollide = false,
		CanQuery = false,
		CanTouch = false,
		Material = Enum.Material.SmoothPlastic,
		Color = NAVY,
		Parent = holder,
	})
	buildGui(letter, accent).Parent = screen

	-- Letra del medallón
	local medal = new("Part", {
		Name = "Medallion",
		Size = Vector3.new(2.9 * SCALE, 2.9 * SCALE, 0.05),
		CFrame = local3(0, 23.3, 2.0),
		Anchored = true,
		CanCollide = false,
		CanQuery = false,
		CanTouch = false,
		Transparency = 1,
		Parent = holder,
	})
	buildLetterGui(letter, accent).Parent = medal

	table.insert(report, letter .. " ok")
end

source:Destroy()
return table.concat(report, ", ")
