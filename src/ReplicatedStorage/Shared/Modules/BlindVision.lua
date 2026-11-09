--!strict
--[[
	BlindVision
	Tipo: ModuleScript (solo cliente)
	Ruta: ReplicatedStorage > Shared > Modules > BlindVision

	Lo que ve el ciego. Lo activa/desactiva BlindVisionClient según el atributo "Blind"
	del jugador (lo pone el servidor en PlayerManager).

	  · Oscuridad total: ColorCorrectionEffect local (Brightness -1, Saturation -1).
	  · Eco: una onda sale cada pocos segundos del SUELO bajo el ciego (raycast hacia
	    abajo; así no tapa lo que hay debajo al saltar). Cuando la onda llega a un objeto
	    del mapa, se ve su contorno y se desvanece. BlindVision.Pulse lanza uno a mano.
	  · Jugadores: el eco revela sus contornos; un ruido (dash, silbido) revela a quien lo
	    hizo aunque haya paredes; muy cerca se intuyen siempre con un contorno tenue. La
	    habilidad "Visión total" los revela a todos (BlindVision.RevealAll).
	  · Huellas: se ven en la oscuridad (Highlight sobre el modelo LocalFootprints).
	  · Compañeros de equipo (modos por equipos): siempre se ve su contorno, en verde.
	  · Fantasma (atributo Ghost del personaje): ni el eco ni los ruidos lo revelan.
	  · Oculta nombres y barras de vida de los demás mientras está ciego.

	Por qué todo son Highlights: con la oscuridad solo se dibujan los Highlights (ni neón,
	ni SelectionBox, ni BillboardGui). Roblox dibuja como mucho 31 Highlights a la vez y solo
	sobre partes opacas, así que los objetos se agrupan por modelo (un Highlight por
	modelo) y el presupuesto de cada categoría está en GameplayConfig.BlindVision.
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Lighting = game:GetService("Lighting")
local SettingsFolder = game:GetService("ReplicatedStorage"):WaitForChild("Settings")

local GameplayConfig = require(SettingsFolder:WaitForChild("GameplayConfig"))
local ModesConfig = require(SettingsFolder:WaitForChild("ModesConfig"))

local BlindVision = {}

type Slot = {
	Highlight: Highlight,
	Target: Instance?,
	RevealedAt: number,
}

type PlayerReveal = {
	Highlight: Highlight?,
	EchoAt: number,
	NoiseStart: number,
	NoiseUntil: number,
	SightUntil: number, -- Visión total: canal propio (antes compartía el del ruido y se pisaban)
}

type Pending = {
	Target: Instance,
	At: number,
	IsPlayer: boolean,
}

type Ring = {
	Part: Part,
	Highlight: Highlight,
	Origin: Vector3,
	Start: number,
	Range: number,
	Active: boolean,
}

local FOOTPRINT_CONTAINER = "LocalFootprints"
local settings = GameplayConfig.BlindVision
local player = Players.LocalPlayer

local enabled = false
local folder: Folder? = nil
local darkness: ColorCorrectionEffect? = nil
local connections: { RBXScriptConnection } = {}
local geometrySlots: { Slot } = {}
local pending: { Pending } = {}
local playerReveals: { [Model]: PlayerReveal } = {}
local ring: Ring? = nil
local selfHighlight: Highlight? = nil
local footprintHighlight: Highlight? = nil
local hiddenNameTags: { [Humanoid]: Enum.HumanoidDisplayDistanceType } = {}
local nextAutoPulse = 0

local groundParams = RaycastParams.new()
groundParams.FilterType = Enum.RaycastFilterType.Exclude
groundParams.RespectCanCollide = true

--------------------------------------------------------------------------------
-- Utilidades
--------------------------------------------------------------------------------
local function getRoot(character: Model?): BasePart?
	if not character then
		return nil
	end
	local root = character:FindFirstChild("HumanoidRootPart")
	if root and root:IsA("BasePart") then
		return root
	end
	return nil
end

local function isAlive(character: Model?): boolean
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	return humanoid ~= nil and humanoid.Health > 0
end

local function isInMatch(other: Player): boolean
	return other:GetAttribute("Status") == "game"
end

local function isGhost(character: Model?): boolean
	return character ~= nil and character:GetAttribute("Ghost") == true
end

-- Compañero de equipo en un modo por equipos (se ve siempre)
local function isTeammate(other: Player): boolean
	return other ~= player and isInMatch(other) and ModesConfig.SameSide(player, other)
end

-- Distancia desde un punto a la caja de una parte (0 si está dentro).
local function distanceToPart(part: BasePart, point: Vector3): number
	local offset = part.CFrame:PointToObjectSpace(point)
	local half = part.Size * 0.5
	return Vector3.new(
		math.max(math.abs(offset.X) - half.X, 0),
		math.max(math.abs(offset.Y) - half.Y, 0),
		math.max(math.abs(offset.Z) - half.Z, 0)
	).Magnitude
end

-- Agrupa una parte con su objeto: el hijo del contenedor de primer nivel (el mapa, el
-- lobby...) que la contiene. Las carpetas se atraviesan. Un modelo con el atributo
-- EchoGroupWhole = true se revela entero.
local function groupOf(part: BasePart): Instance
	local chain: { Instance } = {}
	local current: Instance? = part
	while current and current ~= workspace do
		table.insert(chain, current)
		current = current.Parent
	end
	if current ~= workspace or #chain <= 1 then
		return part
	end
	local top = chain[#chain]
	if top:IsA("Model") and top:GetAttribute("EchoGroupWhole") == true then
		return top
	end
	local index = #chain - 1
	while index > 1 and chain[index]:IsA("Folder") do
		index -= 1
	end
	local candidate = chain[index]
	if candidate:IsA("PVInstance") then
		return candidate
	end
	return part
end

local function newHighlight(name: string, parent: Instance): Highlight
	local highlight = Instance.new("Highlight")
	highlight.Name = name
	highlight.Enabled = false
	highlight.FillTransparency = 1
	highlight.OutlineTransparency = 1
	highlight.Parent = parent
	return highlight
end

local function characterList(): { Instance }
	local list: { Instance } = {}
	for _, other in Players:GetPlayers() do
		if other.Character then
			table.insert(list, other.Character)
		end
	end
	return list
end

--------------------------------------------------------------------------------
-- Nombres sobre las cabezas
--------------------------------------------------------------------------------
local function hideNameTag(character: Model?)
	if not settings.HideNameTags or not character or character == player.Character then
		return
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if humanoid and hiddenNameTags[humanoid] == nil then
		hiddenNameTags[humanoid] = humanoid.DisplayDistanceType
		humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	end
end

local function restoreNameTags()
	for humanoid, previous in hiddenNameTags do
		if humanoid.Parent then
			humanoid.DisplayDistanceType = previous
		end
	end
	table.clear(hiddenNameTags)
end

--------------------------------------------------------------------------------
-- Eco
--------------------------------------------------------------------------------
-- Punto del suelo del mapa bajo una posición (raycast largo hacia abajo). Ignora
-- personajes, huellas y lo que no colisiona.
local function groundPoint(position: Vector3): Vector3?
	local exclude = characterList()
	if folder then
		table.insert(exclude, folder)
	end
	local footprints = workspace:FindFirstChild(FOOTPRINT_CONTAINER)
	if footprints then
		table.insert(exclude, footprints)
	end
	groundParams.FilterDescendantsInstances = exclude
	local hit = workspace:Raycast(position, Vector3.new(0, -(settings.EchoGroundRay or 500), 0), groundParams)
	return if hit then hit.Position else nil
end

local function startRing(ground: Vector3, range: number, now: number)
	local currentRing = ring
	if not currentRing then
		return
	end
	-- El disco queda justo bajo la superficie del suelo: su contorno se dibuja por encima
	-- (AlwaysOnTop) pero la pieza nunca tapa las huellas ni lo que hay debajo del ciego
	currentRing.Origin = Vector3.new(ground.X, ground.Y - 0.12, ground.Z)
	currentRing.Start = now
	currentRing.Range = range
	currentRing.Active = true
	currentRing.Part.Parent = folder
	currentRing.Highlight.Enabled = true
end

local function pulse(range: number)
	local root = getRoot(player.Character)
	if not root or not folder then
		return
	end
	local now = os.clock()
	local ground = groundPoint(root.Position)
	-- El eco nace en el suelo; sin suelo debajo (en el aire sobre el vacío), en el ciego
	local origin = if ground then ground + Vector3.new(0, 1, 0) else root.Position
	if ground then
		startRing(ground, range, now)
	end

	local exclude = characterList()
	table.insert(exclude, folder)
	table.insert(exclude, workspace.Terrain)
	local footprints = workspace:FindFirstChild(FOOTPRINT_CONTAINER)
	if footprints then
		table.insert(exclude, footprints)
	end
	local params = OverlapParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = exclude
	params.RespectCanCollide = true
	params.MaxParts = settings.MaxQueryParts

	-- Objetos del mapa, agrupados y ordenados por distancia
	local distances: { [Instance]: number } = {}
	for _, part in workspace:GetPartBoundsInRadius(origin, range, params) do
		if part.Transparency > 0.05 or part:GetAttribute("BlindEchoIgnore") == true then
			continue
		end
		local group = groupOf(part)
		if group ~= part and group:GetAttribute("BlindEchoIgnore") == true then
			continue
		end
		local distance = distanceToPart(part, origin)
		if distance <= range and (distances[group] == nil or distance < distances[group]) then
			distances[group] = distance
		end
	end
	local sorted: { { Target: Instance, Distance: number } } = {}
	for group, distance in distances do
		table.insert(sorted, { Target = group, Distance = distance })
	end
	table.sort(sorted, function(a, b)
		return a.Distance < b.Distance
	end)
	for index = 1, math.min(#sorted, settings.MaxGeometryHighlights) do
		local item = sorted[index]
		table.insert(pending, { Target = item.Target, At = now + item.Distance / settings.WaveSpeed, IsPlayer = false })
	end

	-- Jugadores en partida dentro del alcance
	for _, other in Players:GetPlayers() do
		if other == player or not isInMatch(other) or isGhost(other.Character) then
			continue
		end
		local character = other.Character
		local otherRoot = getRoot(character)
		if character and otherRoot and isAlive(character) then
			local distance = (otherRoot.Position - origin).Magnitude
			if distance <= range then
				table.insert(pending, { Target = character, At = now + distance / settings.WaveSpeed, IsPlayer = true })
			end
		end
	end
end

local function getReveal(character: Model): PlayerReveal
	local reveal = playerReveals[character]
	if not reveal then
		reveal = { Highlight = nil, EchoAt = -math.huge, NoiseStart = 0, NoiseUntil = 0, SightUntil = 0 }
		playerReveals[character] = reveal
	end
	return reveal
end

local function revealGeometry(target: Instance, now: number)
	if not target.Parent then
		return
	end
	local chosen: Slot? = nil
	local oldest: Slot? = nil
	for _, slot in geometrySlots do
		if slot.Target == target then
			chosen = slot
			break
		elseif slot.Target == nil and not chosen then
			chosen = slot
		elseif slot.Target ~= nil and (oldest == nil or slot.RevealedAt < oldest.RevealedAt) then
			oldest = slot
		end
	end
	local slot = chosen or oldest
	if not slot then
		return
	end
	slot.Target = target
	slot.RevealedAt = now
	local highlight = slot.Highlight
	highlight.Adornee = target
	highlight.Enabled = true
end

--------------------------------------------------------------------------------
-- Actualización por frame
--------------------------------------------------------------------------------
local function updateGeometry(now: number)
	for _, slot in geometrySlots do
		local target = slot.Target
		if not target then
			continue
		end
		local t = (now - slot.RevealedAt) / settings.FadeTime
		local highlight = slot.Highlight
		if t >= 1 or not target.Parent then
			slot.Target = nil
			highlight.Enabled = false
			highlight.Adornee = nil
		else
			highlight.OutlineTransparency = t ^ 1.5
			highlight.FillTransparency = settings.GeometryFillTransparency + (1 - settings.GeometryFillTransparency) * t
		end
	end
end

local function countPlayerHighlights(): number
	local count = 0
	for _, reveal in playerReveals do
		if reveal.Highlight then
			count += 1
		end
	end
	return count
end

local function updatePlayers(now: number)
	local myRoot = getRoot(player.Character)
	-- Los jugadores muy cercanos se intuyen siempre
	if myRoot then
		for _, other in Players:GetPlayers() do
			if other == player or not isInMatch(other) then
				continue
			end
			local character = other.Character
			local root = getRoot(character)
			if not character or not root then
				continue
			end
			if isTeammate(other) or (not isGhost(character) and (root.Position - myRoot.Position).Magnitude <= settings.ProximityRange) then
				getReveal(character)
			end
		end
	end

	for character, reveal in playerReveals do
		local root = getRoot(character)
		local alive = character.Parent ~= nil and root ~= nil and isAlive(character)
		local echo = math.clamp(1 - (now - reveal.EchoAt) / settings.FadeTime, 0, 1)
		local noise = 0
		if now < reveal.NoiseUntil then
			local t = (now - reveal.NoiseStart) / math.max(reveal.NoiseUntil - reveal.NoiseStart, 0.01)
			noise = 1 - t * t
		end
		-- Visión total: a tope hasta el final y se apaga en el último 0,4 s
		local sight = math.clamp((reveal.SightUntil - now) / 0.4, 0, 1)
		local proximity = 0
		local owner = Players:GetPlayerFromCharacter(character)
		local teammate = owner ~= nil and isTeammate(owner)
		if isGhost(character) and not teammate then
			echo, noise, sight = 0, 0, 0
		elseif myRoot and root and (root.Position - myRoot.Position).Magnitude <= settings.ProximityRange then
			proximity = 1 - settings.ProximityTransparency
		end
		if teammate then
			proximity = 0.85
		end
		local visible = if alive then math.max(echo, noise, proximity, sight) else 0
		-- Marcado por Terminator / Rugido: ya lleva su propio Highlight rojo (lo pone el
		-- servidor). Dos Highlights sobre el mismo personaje se mezclan, así que mientras
		-- dure la marca no se pone el de aquí.
		local marked = character:FindFirstChild("TerminatorMark") ~= nil

		if visible <= 0.01 or marked then
			if reveal.Highlight then
				reveal.Highlight:Destroy()
				reveal.Highlight = nil
			end
			if not marked and now >= reveal.NoiseUntil and now >= reveal.SightUntil and echo <= 0 then
				playerReveals[character] = nil
			end
			continue
		end

		local highlight = reveal.Highlight
		if not highlight then
			if countPlayerHighlights() >= settings.MaxPlayerHighlights or not folder then
				continue
			end
			local created = newHighlight("PlayerReveal", folder)
			created.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
			created.FillColor = settings.PlayerFill
			created.Adornee = character
			created.Enabled = true
			reveal.Highlight = created
			highlight = created
		end
		local current = highlight :: Highlight
		if teammate then
			current.OutlineColor = settings.TeammateOutline or Color3.fromRGB(110, 255, 170)
		else
			-- Un color por cada forma de revelar (prioridad: visión total, ruido, eco)
			if sight > 0 and sight >= noise then
				current.OutlineColor = settings.SightOutline or Color3.fromRGB(190, 120, 255)
			elseif noise > echo then
				current.OutlineColor = settings.NoiseOutline
			else
				current.OutlineColor = settings.PlayerOutline
			end
		end
		current.OutlineTransparency = 1 - visible
		current.FillTransparency = 1 - visible * 0.35
	end
end

local function updateRing(now: number)
	local currentRing = ring
	if not currentRing or not currentRing.Active then
		return
	end
	local radius = (now - currentRing.Start) * settings.WaveSpeed
	if radius >= currentRing.Range then
		currentRing.Active = false
		currentRing.Highlight.Enabled = false
		currentRing.Part.Parent = nil
		return
	end
	local diameter = math.max(radius * 2, 0.1)
	currentRing.Part.Size = Vector3.new(0.05, diameter, diameter)
	currentRing.Part.CFrame = CFrame.new(currentRing.Origin) * CFrame.Angles(0, 0, math.pi / 2)
	currentRing.Highlight.OutlineTransparency = (radius / currentRing.Range) ^ 2
end

local function updateAttachments()
	local character = player.Character
	if selfHighlight and selfHighlight.Adornee ~= character then
		selfHighlight.Adornee = character
		selfHighlight.Enabled = character ~= nil
	end
	if footprintHighlight and not footprintHighlight.Adornee then
		local footprints = workspace:FindFirstChild(FOOTPRINT_CONTAINER)
		if footprints and footprints:IsA("Model") then
			footprintHighlight.Adornee = footprints
			footprintHighlight.Enabled = true
		end
	end
end

local function step()
	local now = os.clock()
	updateAttachments()

	local autoPulse = settings.AutoPulse
	if autoPulse.Enabled and now >= nextAutoPulse then
		nextAutoPulse = now + autoPulse.Interval
		pulse(autoPulse.Range)
	end

	for index = #pending, 1, -1 do
		local item = pending[index]
		if now >= item.At then
			table.remove(pending, index)
			if item.IsPlayer then
				if item.Target:IsA("Model") then
					getReveal(item.Target).EchoAt = now
				end
			else
				revealGeometry(item.Target, now)
			end
		end
	end

	updateGeometry(now)
	updatePlayers(now)
	updateRing(now)
end

--------------------------------------------------------------------------------
-- API pública
--------------------------------------------------------------------------------
function BlindVision.IsEnabled(): boolean
	return enabled
end

function BlindVision.Enable()
	if enabled then
		return
	end
	enabled = true

	local newFolder = Instance.new("Folder")
	newFolder.Name = "BlindVision_Local"
	newFolder.Parent = workspace
	folder = newFolder

	local effect = Instance.new("ColorCorrectionEffect")
	effect.Name = "BlindVision_Darkness"
	effect.Brightness = settings.Darkness.Brightness
	effect.Saturation = settings.Darkness.Saturation
	effect.Parent = Lighting
	darkness = effect

	for index = 1, settings.MaxGeometryHighlights do
		local highlight = newHighlight("Echo" .. index, newFolder)
		highlight.DepthMode = Enum.HighlightDepthMode.Occluded
		highlight.OutlineColor = settings.GeometryOutline
		highlight.FillColor = settings.GeometryFill
		table.insert(geometrySlots, { Highlight = highlight, Target = nil, RevealedAt = 0 })
	end

	if settings.RingEnabled then
		local part = Instance.new("Part")
		part.Name = "EchoRing"
		part.Shape = Enum.PartType.Cylinder
		part.Anchored = true
		part.CanCollide = false
		part.CanQuery = false
		part.CanTouch = false
		part.CastShadow = false
		part.Material = Enum.Material.SmoothPlastic
		part.Color = Color3.new(0, 0, 0)
		local highlight = newHighlight("EchoRingHighlight", newFolder)
		highlight.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
		highlight.OutlineColor = settings.RingColor
		highlight.Adornee = part
		ring = { Part = part, Highlight = highlight, Origin = Vector3.zero, Start = 0, Range = 0, Active = false }
	end

	if settings.SelfOutline then
		local highlight = newHighlight("SelfOutline", newFolder)
		highlight.DepthMode = Enum.HighlightDepthMode.Occluded
		highlight.OutlineColor = settings.PlayerOutline
		highlight.OutlineTransparency = 0.6
		selfHighlight = highlight
	end

	if settings.FootprintHighlight then
		local highlight = newHighlight("FootprintGlow", newFolder)
		highlight.DepthMode = Enum.HighlightDepthMode.Occluded
		highlight.FillColor = GameplayConfig.Footprints.BlindColor
		highlight.FillTransparency = 0.15
		footprintHighlight = highlight
	end

	for _, other in Players:GetPlayers() do
		hideNameTag(other.Character)
		table.insert(connections, other.CharacterAdded:Connect(hideNameTag))
	end
	table.insert(connections, Players.PlayerAdded:Connect(function(other)
		table.insert(connections, other.CharacterAdded:Connect(hideNameTag))
	end))

	nextAutoPulse = 0
	table.insert(connections, RunService.RenderStepped:Connect(step))
end

function BlindVision.Disable()
	if not enabled then
		return
	end
	enabled = false
	for _, connection in connections do
		connection:Disconnect()
	end
	table.clear(connections)
	for _, reveal in playerReveals do
		if reveal.Highlight then
			reveal.Highlight:Destroy()
		end
	end
	table.clear(playerReveals)
	table.clear(pending)
	table.clear(geometrySlots)
	if ring then
		ring.Part:Destroy()
		ring = nil
	end
	selfHighlight = nil
	footprintHighlight = nil
	if folder then
		folder:Destroy()
		folder = nil
	end
	if darkness then
		darkness:Destroy()
		darkness = nil
	end
	restoreNameTags()
end

-- Eco de alcance range lanzado a mano. false si la visión no está activa.
function BlindVision.Pulse(range: number): boolean
	if not enabled then
		return false
	end
	nextAutoPulse = os.clock() + settings.AutoPulse.Interval
	pulse(range)
	return true
end

-- Revela durante duration el contorno de todos los jugadores en partida a menos de range
-- studs, aunque haya paredes (habilidad "Visión total").
function BlindVision.RevealAll(range: number, duration: number): boolean
	local myRoot = getRoot(player.Character)
	if not enabled or not myRoot then
		return false
	end
	local now = os.clock()
	for _, other in Players:GetPlayers() do
		if other == player or not isInMatch(other) or isGhost(other.Character) then
			continue
		end
		local character = other.Character
		local root = getRoot(character)
		if character and root and isAlive(character) and (root.Position - myRoot.Position).Magnitude <= range then
			local reveal = getReveal(character)
			reveal.SightUntil = math.max(reveal.SightUntil, now + duration)
		end
	end
	local ground = groundPoint(myRoot.Position)
	if ground then
		startRing(ground, range, now)
	end
	return true
end

-- Un ruido (dash, silbido...) revela durante revealTime el contorno de quien lo hizo.
function BlindVision.OnNoise(character: Model?, revealTime: number)
	if not enabled or not character or character == player.Character then
		return
	end
	local owner = Players:GetPlayerFromCharacter(character)
	if not owner or not isInMatch(owner) or isGhost(character) then
		return
	end
	local now = os.clock()
	local reveal = getReveal(character)
	reveal.NoiseStart = now
	reveal.NoiseUntil = math.max(reveal.NoiseUntil, now + revealTime)
end

return BlindVision
