--!strict
--[[
	SkinApplier
	Tipo: ModuleScript
	Ruta: ReplicatedStorage > Shared > Modules > SkinApplier

	Aplica una skin de SkinsConfig a un arma (o a cualquier conjunto de piezas). Lo usa el
	servidor (WeaponService) sobre la Tool antes de dársela al jugador, así todos la ven.

	  SkinApplier.Apply(container, skinId)   container: Tool o Model
	  SkinApplier.ApplyToParts(parts, skinId)

	"Rainbow" deja el atributo SkinRainbow = true: cada cliente va cambiando el color
	(WeaponClient). "Sausage" esconde las piezas del arma y pone una salchicha del mismo
	largo soldada al Handle.
]]

local SettingsFolder = game:GetService("ReplicatedStorage"):WaitForChild("Settings")

local SkinsConfig = require(SettingsFolder:WaitForChild("SkinsConfig"))
local AssetIds = require(script.Parent:WaitForChild("AssetIds"))

local SkinApplier = {}

local SAUSAGE_COLOR = Color3.fromRGB(196, 92, 70)
local MUSTARD_COLOR = Color3.fromRGB(255, 214, 64)

local function visibleParts(container: Instance): { BasePart }
	local parts: { BasePart } = {}
	for _, item in container:GetDescendants() do
		if item:IsA("BasePart") and item.Transparency < 1 then
			table.insert(parts, item)
		end
	end
	return parts
end

local function largest(parts: { BasePart }): BasePart?
	local best: BasePart? = nil
	local bestSize = -1
	for _, part in parts do
		local size = part.Size.X * part.Size.Y * part.Size.Z
		if size > bestSize then
			best, bestSize = part, size
		end
	end
	return best
end

local function addEffect(part: BasePart, skin: SkinsConfig.SkinSettings)
	if skin.Effect == "Sparkles" then
		local sparkles = Instance.new("Sparkles")
		sparkles.Name = "SkinEffect"
		sparkles.SparkleColor = skin.Color or Color3.new(1, 1, 1)
		sparkles.Parent = part
	elseif skin.Effect == "Fire" then
		local fire = Instance.new("Fire")
		fire.Name = "SkinEffect"
		fire.Size = 2
		fire.Heat = 4
		fire.Color = skin.Color or Color3.fromRGB(255, 120, 40)
		fire.SecondaryColor = Color3.fromRGB(255, 220, 90)
		fire.Parent = part
	elseif skin.Effect == "Particles" and skin.ParticleTexture then
		local emitter = Instance.new("ParticleEmitter")
		emitter.Name = "SkinEffect"
		emitter.Texture = (AssetIds.VfxTextures :: any)[skin.ParticleTexture] or ""
		emitter.Color = ColorSequence.new(skin.ParticleColor or Color3.new(1, 1, 1))
		emitter.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.35), NumberSequenceKeypoint.new(1, 0) })
		emitter.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.1), NumberSequenceKeypoint.new(1, 1) })
		emitter.Lifetime = NumberRange.new(0.6, 1.1)
		emitter.Rate = 6
		emitter.Speed = NumberRange.new(0.5, 1.5)
		emitter.SpreadAngle = Vector2.new(180, 180)
		emitter.LightEmission = 0.6
		emitter.Parent = part
	end
end

local function recolor(parts: { BasePart }, skin: SkinsConfig.SkinSettings)
	for _, part in parts do
		if skin.Color then
			part.Color = skin.Color
		end
		if skin.Material then
			part.Material = skin.Material
		end
		if skin.Transparency then
			part.Transparency = math.max(part.Transparency, skin.Transparency)
		end
		if skin.Reflectance then
			part.Reflectance = skin.Reflectance
		end
		-- Sin textura para que se vea el color de la skin
		for _, child in part:GetChildren() do
			if child:IsA("SpecialMesh") then
				child.TextureId = ""
			elseif child:IsA("Decal") or child:IsA("Texture") then
				(child :: Decal).Transparency = 1
			end
		end
		if part:IsA("MeshPart") then
			pcall(function()
				part.TextureID = ""
			end)
		end
	end
end

local function weldTo(part: BasePart, anchor: BasePart)
	part.Anchored = false
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.Massless = true
	local weld = Instance.new("WeldConstraint")
	weld.Part0 = anchor
	weld.Part1 = part
	weld.Parent = part
end

local function newPart(name: string, shape: Enum.PartType, size: Vector3, color: Color3, cframe: CFrame, parent: Instance): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Shape = shape
	part.Size = size
	part.Color = color
	part.Material = Enum.Material.SmoothPlastic
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.CFrame = cframe
	part.Parent = parent
	return part
end

-- Salchicha del largo del arma, en el eje más largo, soldada al Handle
local function sausage(container: Instance, parts: { BasePart })
	local handle = container:FindFirstChild("Handle")
	if not handle or not handle:IsA("BasePart") or #parts == 0 then
		return
	end
	-- Caja de todas las piezas en el espacio del Handle
	local minimum = Vector3.new(math.huge, math.huge, math.huge)
	local maximum = -minimum
	for _, part in parts do
		local relative = handle.CFrame:ToObjectSpace(part.CFrame)
		local half = part.Size / 2
		for _, sx in { -1, 1 } do
			for _, sy in { -1, 1 } do
				for _, sz in { -1, 1 } do
					local corner = relative * Vector3.new(half.X * sx, half.Y * sy, half.Z * sz)
					minimum = minimum:Min(corner)
					maximum = maximum:Max(corner)
				end
			end
		end
	end
	local size = maximum - minimum
	local center = handle.CFrame * ((minimum + maximum) / 2)
	local axis: CFrame
	local length: number
	if size.Y >= size.X and size.Y >= size.Z then
		axis, length = CFrame.Angles(0, 0, math.rad(90)), size.Y
	elseif size.Z >= size.X then
		axis, length = CFrame.Angles(0, math.rad(90), 0), size.Z
	else
		axis, length = CFrame.new(), size.X
	end
	local diameter = math.clamp(length * 0.18, 0.55, 1.2)
	local rotation = (handle.CFrame - handle.Position) * axis
	local body = CFrame.new(center) * rotation
	local folder = Instance.new("Folder")
	folder.Name = "SausageSkin"
	folder.Parent = container
	local tube = newPart("Sausage", Enum.PartType.Cylinder, Vector3.new(math.max(length - diameter, 0.2), diameter, diameter), SAUSAGE_COLOR, body, folder)
	local endA = newPart("SausageEnd", Enum.PartType.Ball, Vector3.new(diameter, diameter, diameter), SAUSAGE_COLOR, body * CFrame.new(tube.Size.X / 2, 0, 0), folder)
	local endB = newPart("SausageEnd", Enum.PartType.Ball, Vector3.new(diameter, diameter, diameter), SAUSAGE_COLOR, body * CFrame.new(-tube.Size.X / 2, 0, 0), folder)
	local mustard = newPart("Mustard", Enum.PartType.Block, Vector3.new(tube.Size.X * 0.9, 0.08, diameter * 0.35), MUSTARD_COLOR, body * CFrame.new(0, diameter / 2, 0), folder)
	for _, part in { tube, endA, endB, mustard } do
		weldTo(part, handle)
	end
	for _, part in parts do
		part.Transparency = 1
		for _, child in part:GetChildren() do
			if child:IsA("Decal") or child:IsA("Texture") then
				(child :: Decal).Transparency = 1
			end
		end
	end
end

function SkinApplier.ApplyToParts(parts: { BasePart }, skinId: string)
	local skin = SkinsConfig[skinId]
	if not skin or skin.Style == "None" or #parts == 0 then
		return
	end
	if skin.Style == "Sausage" then
		for _, part in parts do
			part.Color = SAUSAGE_COLOR
			part.Material = Enum.Material.SmoothPlastic
		end
	else
		recolor(parts, skin)
	end
	local main = largest(parts)
	if main then
		addEffect(main, skin)
	end
end

function SkinApplier.Apply(container: Instance, skinId: string)
	local skin = SkinsConfig[skinId]
	container:SetAttribute("Skin", skinId)
	if not skin or skin.Style == "None" then
		return
	end
	local parts = visibleParts(container)
	if skin.Style == "Sausage" then
		sausage(container, parts)
		return
	end
	recolor(parts, skin)
	local main = largest(parts)
	if main then
		addEffect(main, skin)
	end
	if skin.Style == "Rainbow" then
		container:SetAttribute("SkinRainbow", true)
	end
end

return SkinApplier
