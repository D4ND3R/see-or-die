--[[
	MapKit.luau
	Herramientas para construir mapas en Studio (modo Edit) con loadstring. Cada mapa tiene
	su script en tools/maps/<Mapa>.luau que hace:
		local Kit = loadstring(HttpGet(".../tools/maps/MapKit.luau"))()
		local map = Kit.newMap("Hospital")
		...
		Kit.finish(map)   -- RoundSpawns, Spawns, CoinSpawns, anclado, pivote
	Unidades: studs. El suelo jugable del mapa está en Y = 0 de su pivote.
]]

local InsertService = game:GetService("InsertService")

local Kit = {}

-- Colores y materiales de los packs de Blender (sufijo "__Material" de cada malla)
Kit.Palette = {
	H_White = { Color3.fromRGB(236, 238, 242), Enum.Material.SmoothPlastic },
	H_Mint = { Color3.fromRGB(140, 216, 198), Enum.Material.SmoothPlastic },
	H_Steel = { Color3.fromRGB(160, 168, 182), Enum.Material.Metal },
	H_Blue = { Color3.fromRGB(90, 150, 232), Enum.Material.SmoothPlastic },
	H_Dark = { Color3.fromRGB(34, 36, 46), Enum.Material.SmoothPlastic },
	H_Red = { Color3.fromRGB(228, 54, 60), Enum.Material.SmoothPlastic },
	H_Wood = { Color3.fromRGB(160, 108, 68), Enum.Material.Wood },
	H_Glass = { Color3.fromRGB(160, 216, 255), Enum.Material.Glass, 0.35 },
	H_Yellow = { Color3.fromRGB(255, 208, 70), Enum.Material.SmoothPlastic },
	H_Teal = { Color3.fromRGB(40, 140, 152), Enum.Material.SmoothPlastic },
	H_Card = { Color3.fromRGB(194, 150, 98), Enum.Material.Cardboard },
	H_ScreenGlow = { Color3.fromRGB(90, 255, 140), Enum.Material.Neon },
	H_LightGlow = { Color3.fromRGB(255, 248, 230), Enum.Material.Neon },
}

function Kit.new(className: string, props: { [string]: any }): Instance
	local item = Instance.new(className)
	local parent = props.Parent
	for key, value in props do
		if key ~= "Parent" then
			(item :: any)[key] = value
		end
	end
	if parent then
		item.Parent = parent
	end
	return item
end

-- Carga un pack de Blender y devuelve { [nombreMueble] = Model } con el pivote abajo en el
-- centro y mirando a -Z (el frente de Blender, -Y, llega como -Z)
function Kit.loadPack(assetId: number, palette: { [string]: any }?): { [string]: Model }
	local pal = palette or Kit.Palette
	local source = InsertService:LoadAsset(assetId)
	local root = source:FindFirstChildWhichIsA("Model") or source
	local groups: { [string]: Model } = {}
	for _, part in root:GetDescendants() do
		if part:IsA("MeshPart") then
			local propName, matName = part.Name:match("^(.-)__(.+)$")
			if matName then
				matName = matName:gsub("%.%d+$", "") -- sin el sufijo ".001" del FBX
			end
			if propName then
				local model = groups[propName]
				if not model then
					model = Instance.new("Model")
					model.Name = propName
					groups[propName] = model
				end
				local look = pal[matName]
				if look then
					part.Color = look[1]
					part.Material = look[2]
					part.Transparency = look[3] or 0
				end
				part.Name = matName
				part.Anchored = true
				part.CastShadow = not (look and look[2] == Enum.Material.Neon)
				part.Parent = model
			end
		end
	end
	for _, model in groups do
		local cframe, size = model:GetBoundingBox()
		model.WorldPivot = CFrame.new(cframe.X, cframe.Y - size.Y / 2, cframe.Z)
	end
	source:Destroy()
	return groups
end

function Kit.newMap(name: string): Model
	local stage = workspace:FindFirstChild("__MapBuild") or Kit.new("Folder", { Name = "__MapBuild", Parent = workspace })
	local old = stage:FindFirstChild(name)
	if old then
		old:Destroy()
	end
	local map = Kit.new("Model", { Name = name, Parent = stage }) :: Model
	map.WorldPivot = CFrame.new(0, 0, 0)
	for _, folder in { "Structure", "Props", "Nature", "RoundSpawns", "Spawns", "CoinSpawns", "Lights" } do
		Kit.new("Folder", { Name = folder, Parent = map })
	end
	return map
end

-- Bloque: size, posición del CENTRO
function Kit.block(parent: Instance, size: Vector3, cframe: CFrame | Vector3, color: Color3, material: Enum.Material?, props: { [string]: any }?): Part
	local part = Kit.new("Part", {
		Size = size,
		CFrame = if typeof(cframe) == "Vector3" then CFrame.new(cframe) else cframe,
		Color = color,
		Material = material or Enum.Material.SmoothPlastic,
		Anchored = true,
		TopSurface = Enum.SurfaceType.Smooth,
		BottomSurface = Enum.SurfaceType.Smooth,
		Parent = parent,
	}) :: Part
	for key, value in props or {} do
		(part :: any)[key] = value
	end
	return part
end

-- Pared de (a) a (b) en planta (X,Z), con huecos { {centro desde a, ancho, alto, base} }.
-- Un hueco con base > 0 es una ventana (se rellena de cristal).
function Kit.wall(parent: Instance, a: Vector2, b: Vector2, height: number, thickness: number, color: Color3, holes: { { number } }?, opts: { [string]: any }?)
	opts = opts or {}
	local base = opts.Y or 0
	local delta = b - a
	local length = delta.Magnitude
	local dir = delta.Unit
	local angle = math.atan2(-dir.Y, dir.X)
	local material = opts.Material or Enum.Material.SmoothPlastic
	local function piece(from: number, to: number, y0: number, y1: number, col: Color3?, mat: Enum.Material?, extra: { [string]: any }?)
		if to - from < 0.05 or y1 - y0 < 0.05 then
			return
		end
		local mid = a + dir * ((from + to) / 2)
		Kit.block(parent, Vector3.new(to - from, y1 - y0, thickness), CFrame.new(mid.X, base + (y0 + y1) / 2, mid.Y) * CFrame.Angles(0, angle, 0), col or color, mat or material, extra)
	end
	local sorted = table.clone(holes or {})
	table.sort(sorted, function(x, y)
		return x[1] < y[1]
	end)
	local cursor = 0
	for _, hole in sorted do
		local center, width, h, sill = hole[1], hole[2], hole[3], hole[4] or 0
		local from, to = center - width / 2, center + width / 2
		piece(cursor, from, 0, height)
		piece(from, to, sill + h, height) -- dintel
		if sill > 0 then
			piece(from, to, 0, sill) -- antepecho
			piece(from, to, sill, sill + h, opts.GlassColor or Color3.fromRGB(170, 220, 255), Enum.Material.Glass, { Transparency = 0.45, CastShadow = false })
		end
		cursor = to
	end
	piece(cursor, length, 0, height)
	-- Zócalo y remate (detalle)
	if opts.Trim then
		local mid = a + dir * (length / 2)
		Kit.block(parent, Vector3.new(length, 0.6, thickness + 0.2), CFrame.new(mid.X, base + height + 0.3, mid.Y) * CFrame.Angles(0, angle, 0), opts.Trim, Enum.Material.SmoothPlastic)
	end
end

-- Coloca un modelo (plantilla) con su pivote en `cframe`
function Kit.place(parent: Instance, template: Model, cframe: CFrame, scale: number?): Model
	local clone = template:Clone()
	if scale and scale ~= 1 then
		clone:ScaleTo(scale)
	end
	clone:PivotTo(cframe)
	clone.Parent = parent
	return clone
end

-- Modelo de ServerStorage.work por nombre (la primera coincidencia)
function Kit.work(name: string): Instance?
	local work = game:GetService("ServerStorage"):FindFirstChild("work")
	return work and work:FindFirstChild(name, true)
end

-- Coloca algo de work apoyado en el suelo (su caja más baja en Y = y)
function Kit.placeWork(parent: Instance, name: string, at: Vector3, yaw: number?, scale: number?): Instance?
	local source = Kit.work(name)
	if not source then
		warn("[MapKit] No está en work: " .. name)
		return nil
	end
	local clone = source:Clone()
	if clone:IsA("Model") then
		if scale and scale ~= 1 then
			clone:ScaleTo(scale)
		end
		local cframe, size = clone:GetBoundingBox()
		local offset = clone:GetPivot().Position - cframe.Position
		clone:PivotTo(CFrame.new(at + Vector3.new(offset.X, size.Y / 2 + offset.Y, offset.Z)) * CFrame.Angles(0, math.rad(yaw or 0), 0))
	elseif clone:IsA("BasePart") then
		if scale and scale ~= 1 then
			clone.Size *= scale
		end
		clone.CFrame = CFrame.new(at + Vector3.new(0, clone.Size.Y / 2, 0)) * CFrame.Angles(0, math.rad(yaw or 0), 0)
	end
	for _, d in clone:GetDescendants() do
		if d:IsA("BaseScript") then
			d:Destroy()
		end
	end
	clone.Parent = parent
	return clone
end

function Kit.spawn(map: Model, folder: string, name: string, at: Vector3)
	Kit.block(map:FindFirstChild(folder) :: Instance, Vector3.new(4, 1, 4), at + Vector3.new(0, 0.5, 0), Color3.fromRGB(255, 255, 255), Enum.Material.SmoothPlastic, {
		Name = name,
		Transparency = 1,
		CanCollide = false,
		CanQuery = false,
		CanTouch = false,
	})
end

function Kit.light(map: Model, at: Vector3, color: Color3?, range: number?, brightness: number?)
	local holder = Kit.block(map:FindFirstChild("Lights") :: Instance, Vector3.new(0.2, 0.2, 0.2), at, Color3.new(1, 1, 1), Enum.Material.SmoothPlastic, {
		Name = "Light",
		Transparency = 1,
		CanCollide = false,
		CanQuery = false,
		CanTouch = false,
	})
	Kit.new("PointLight", { Color = color or Color3.fromRGB(255, 244, 225), Range = range or 24, Brightness = brightness or 1, Shadows = false, Parent = holder })
end

-- Paredes invisibles alrededor (para no caer al vacío por los bordes)
function Kit.bounds(map: Model, halfX: number, halfZ: number, height: number?)
	local h = height or 60
	local folder = map:FindFirstChild("Structure") :: Instance
	for _, spec in { { Vector3.new(halfX * 2, h, 2), Vector3.new(0, h / 2, -halfZ) }, { Vector3.new(halfX * 2, h, 2), Vector3.new(0, h / 2, halfZ) }, { Vector3.new(2, h, halfZ * 2), Vector3.new(-halfX, h / 2, 0) }, { Vector3.new(2, h, halfZ * 2), Vector3.new(halfX, h / 2, 0) } } do
		Kit.block(folder, spec[1], spec[2], Color3.new(1, 1, 1), Enum.Material.SmoothPlastic, { Name = "Boundary", Transparency = 1, CanQuery = false })
	end
end

function Kit.finish(map: Model): string
	local parts = 0
	for _, d in map:GetDescendants() do
		if d:IsA("BasePart") then
			d.Anchored = true
			parts += 1
		end
	end
	local rs = map:FindFirstChild("RoundSpawns") :: Instance
	assert(rs:FindFirstChild("Blind") and rs:FindFirstChild("Survivors"), "Faltan RoundSpawns > Blind / Survivors")
	map.WorldPivot = CFrame.new(0, 0, 0)
	return ("%s: %d piezas, %d spawns, %d monedas"):format(map.Name, parts, #map.Spawns:GetChildren(), #map.CoinSpawns:GetChildren())
end

return Kit
