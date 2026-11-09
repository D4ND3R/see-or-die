--!strict
--[[
	WorldFxClient
	Tipo: LocalScript
	Ruta: StarterPlayer > StarterPlayerScripts > Client > WorldFxClient

	Efectos del mundo que dibuja cada cliente a partir de lo que replica el servidor:
	  · Monedas del mapa (etiqueta "MapCoin"): giran y flotan.
	  · Escudo (ShieldUntil): barrera azul alrededor del jugador. Para el ciego es una
	    esfera con contorno (Highlight), lo único que se ve en su oscuridad.
	  · Fantasma (Ghost): el personaje se ve medio transparente.
	  · Minas (Workspace > AbilityObjects > Mine): parpadean en rojo cuando están armadas
	    y pitan si estás cerca.
	  · Autodestrucción (ChannelEnds): esfera roja que crece y pitidos cada vez más rápidos.
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Controllers = ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Controllers")
local SfxController = require(Controllers:WaitForChild("SfxController"))

local player = Players.LocalPlayer

local SHIELD_COLOR = Color3.fromRGB(80, 170, 255)
local CHARGE_COLOR = Color3.fromRGB(255, 70, 40)
local MINE_DARK = Color3.fromRGB(45, 45, 50)
local MINE_RED = Color3.fromRGB(255, 40, 40)
local MINE_BEEP_RANGE = 14

local folder = Instance.new("Folder")
folder.Name = "WorldFx_Local"
folder.Parent = workspace

type Bubble = { Part: Part, Highlight: Highlight?, ForBlind: boolean }

local shields: { [Model]: Bubble } = {}
local charges: { [Model]: { Part: Part, NextBeep: number } } = {}
local ghosts: { [Model]: boolean } = {}
local mineBeeps: { [BasePart]: number } = {}

local function now(): number
	return workspace:GetServerTimeNow()
end

local function rootOf(character: Model): BasePart?
	local root = character:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root else nil
end

local function newSphere(name: string): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Shape = Enum.PartType.Ball
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Parent = folder
	return part
end

--------------------------------------------------------------------------------
-- Escudos
--------------------------------------------------------------------------------
local function makeShield(forBlind: boolean): Bubble
	local part = newSphere("ShieldBubble")
	part.Size = Vector3.new(7, 7, 7)
	local highlight: Highlight? = nil
	if forBlind then
		-- Con la oscuridad solo se ven los Highlights, y solo sobre partes opacas
		part.Material = Enum.Material.SmoothPlastic
		part.Color = Color3.new(0, 0, 0)
		part.Transparency = 0
		local created = Instance.new("Highlight")
		created.FillColor = SHIELD_COLOR
		created.FillTransparency = 0.75
		created.OutlineColor = SHIELD_COLOR
		created.OutlineTransparency = 0
		created.DepthMode = Enum.HighlightDepthMode.Occluded
		created.Adornee = part
		created.Parent = part
		highlight = created
	else
		part.Material = Enum.Material.ForceField
		part.Color = SHIELD_COLOR
		part.Transparency = 0.15
	end
	return { Part = part, Highlight = highlight, ForBlind = forBlind }
end

local function updateShields(blind: boolean)
	local current = now()
	for _, other in Players:GetPlayers() do
		local character = other.Character
		if not character then
			continue
		end
		local shieldUntil = character:GetAttribute("ShieldUntil")
		local active = type(shieldUntil) == "number" and shieldUntil > current
		local bubble: Bubble? = shields[character]
		if active then
			if bubble and bubble.ForBlind ~= blind then
				bubble.Part:Destroy()
				bubble = nil
			end
			if not bubble then
				bubble = makeShield(blind)
				shields[character] = bubble
			end
			local root = rootOf(character)
			if root and bubble then
				bubble.Part.CFrame = root.CFrame
			end
		elseif bubble then
			bubble.Part:Destroy()
			shields[character] = nil
		end
	end
	for character, bubble in shields do
		if not character.Parent then
			bubble.Part:Destroy()
			shields[character] = nil
		end
	end
end

--------------------------------------------------------------------------------
-- Fantasma
--------------------------------------------------------------------------------
local function setGhost(character: Model, value: number)
	for _, item in character:GetDescendants() do
		if item:IsA("BasePart") and item.Name ~= "HumanoidRootPart" then
			item.LocalTransparencyModifier = value
		elseif item:IsA("Decal") then
			item.LocalTransparencyModifier = value
		end
	end
end

local function updateGhosts()
	for _, other in Players:GetPlayers() do
		local character = other.Character
		if not character then
			continue
		end
		local ghost = character:GetAttribute("Ghost") == true
		if ghost then
			ghosts[character] = true
			-- El propio personaje lo gestiona la cámara (se desvanece de cerca): solo los demás
			if other ~= player then
				setGhost(character, 0.65)
			end
		elseif ghosts[character] then
			ghosts[character] = nil
			if other ~= player then
				setGhost(character, 0)
			end
		end
	end
end

--------------------------------------------------------------------------------
-- Autodestrucción
--------------------------------------------------------------------------------
local function updateCharges(dt: number)
	local current = now()
	local myRoot = player.Character and rootOf(player.Character)
	for _, other in Players:GetPlayers() do
		local character = other.Character
		if not character then
			continue
		end
		local ends = character:GetAttribute("ChannelEnds")
		local entry = charges[character]
		if type(ends) == "number" and ends > current then
			if not entry then
				local part = newSphere("SelfDestructCharge")
				part.Material = Enum.Material.ForceField
				part.Color = CHARGE_COLOR
				entry = { Part = part, NextBeep = 0 }
				charges[character] = entry
			end
			local root = rootOf(character)
			local left = ends - current
			local progress = 1 - math.clamp(left / 5, 0, 1)
			if root and entry then
				local size = 4 + progress * 18
				entry.Part.Size = Vector3.new(size, size, size)
				entry.Part.CFrame = root.CFrame
				entry.Part.Transparency = 0.2 + 0.5 * (1 - progress)
				entry.NextBeep -= dt
				if entry.NextBeep <= 0 then
					entry.NextBeep = math.max(0.12, 0.8 * (1 - progress))
					if myRoot and (myRoot.Position - root.Position).Magnitude < 120 then
						SfxController.PlayAt("SelfDestructCharge", root, { Pitch = 0.8 + progress * 0.8 })
					end
				end
			end
		elseif entry then
			entry.Part:Destroy()
			charges[character] = nil
		end
	end
	for character, entry in charges do
		if not character.Parent then
			entry.Part:Destroy()
			charges[character] = nil
		end
	end
end

--------------------------------------------------------------------------------
-- Minas
--------------------------------------------------------------------------------
local function updateMines()
	local objects = workspace:FindFirstChild("AbilityObjects")
	if not objects then
		return
	end
	local current = now()
	local myRoot = player.Character and rootOf(player.Character)
	local blink = (os.clock() % 1) < 0.18
	for _, mine in objects:GetChildren() do
		if not mine:IsA("BasePart") or mine.Name ~= "Mine" then
			continue
		end
		local armedAt = mine:GetAttribute("ArmedAt")
		local armed = type(armedAt) == "number" and current >= armedAt
		mine.Color = if armed and blink then MINE_RED else MINE_DARK
		mine.Material = if armed and blink then Enum.Material.Neon else Enum.Material.Metal
		local isOwner = mine:GetAttribute("Owner") == player.UserId
		if armed and blink and myRoot and not isOwner and (myRoot.Position - mine.Position).Magnitude <= MINE_BEEP_RANGE then
			local last = mineBeeps[mine] or 0
			if os.clock() - last > 0.9 then
				mineBeeps[mine] = os.clock()
				SfxController.PlayAt("MineBeep", mine)
			end
		end
	end
	for mine in mineBeeps do
		if not mine.Parent then
			mineBeeps[mine] = nil
		end
	end
end

--------------------------------------------------------------------------------
-- Monedas
--------------------------------------------------------------------------------
local coins: { [BasePart]: number } = {}

local function addCoin(instance: Instance)
	if instance:IsA("BasePart") then
		coins[instance] = Random.new():NextNumber(0, math.pi * 2)
	end
end
for _, coin in CollectionService:GetTagged("MapCoin") do
	addCoin(coin)
end
CollectionService:GetInstanceAddedSignal("MapCoin"):Connect(addCoin)
CollectionService:GetInstanceRemovedSignal("MapCoin"):Connect(function(instance)
	coins[instance :: BasePart] = nil
end)

-- Una moneda pegada a la cámara se veía como un disco amarillo enorme que tapaba la
-- pantalla (sobre todo con la oscuridad del ciego): se desvanece al acercarse
local COIN_HIDE_DISTANCE = 3 -- studs: invisible
local COIN_FADE_DISTANCE = 6 -- studs: empieza a desvanecerse

local function updateCoins()
	local t = os.clock()
	local camera = workspace.CurrentCamera
	local cameraPosition = if camera then camera.CFrame.Position else Vector3.zero
	for coin, phase in coins do
		if not coin.Parent then
			coins[coin] = nil
			continue
		end
		local baseY = coin:GetAttribute("BaseY")
		local position = coin.Position
		local y = if type(baseY) == "number" then baseY + math.sin(t * 2 + phase) * 0.35 else position.Y
		coin.CFrame = CFrame.new(position.X, y, position.Z) * CFrame.Angles(0, t * 2.5 + phase, 0)
		local distance = (coin.Position - cameraPosition).Magnitude
		coin.LocalTransparencyModifier = math.clamp((COIN_FADE_DISTANCE - distance) / (COIN_FADE_DISTANCE - COIN_HIDE_DISTANCE), 0, 1)
	end
end

--------------------------------------------------------------------------------
-- Bucle
--------------------------------------------------------------------------------
RunService.RenderStepped:Connect(function(dt: number)
	local blind = player:GetAttribute("Blind") == true
	updateShields(blind)
	updateGhosts()
	updateCharges(dt)
	updateMines()
	updateCoins()
end)
