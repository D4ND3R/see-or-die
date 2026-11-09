--!strict
--[[
	CoinService
	Tipo: ModuleScript (servidor)
	Ruta: ServerScriptService > Server > Modules > CoinService

	Monedas repartidas por el mapa durante la ronda (ShopConfig.Economy.MapCoins).
	Los jugadores en partida las recogen al tocarlas; cada moneda da Value monedas por
	el multiplicador del jugador (VIP, Monedas x2, multiplicador temporal). Al recogerla,
	otra aparece en un sitio distinto tras RespawnDelay.

	Dónde aparecen: en la carpeta "CoinSpawns" del mapa si existe (partes); si no, en
	puntos al azar sobre el suelo dentro de los límites del mapa (atributo "Bounds").

	La moneda es ReplicatedStorage > Assets > Coin (editable en Studio). Lleva la etiqueta
	"MapCoin": WorldFxClient la hace girar en cada cliente.
]]

local Players = game:GetService("Players")
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SettingsFolder = game:GetService("ReplicatedStorage"):WaitForChild("Settings")

assert(RunService:IsServer(), "CoinService solo funciona en el servidor")

local ShopConfig = require(SettingsFolder:WaitForChild("ShopConfig"))
local DataService = require(script.Parent:WaitForChild("DataService"))
local EffectService = require(script.Parent:WaitForChild("EffectService"))

local settings = ShopConfig.Economy.MapCoins
local TAG = "MapCoin"
local MIN_SPACING = 7

local CoinService = {}
CoinService.Collected = Instance.new("BindableEvent") -- (player, credited)

local folder: Folder? = nil
local currentMap: Model? = nil
local active = false
local random = Random.new()

local function template(): BasePart
	local assets = ReplicatedStorage:FindFirstChild("Assets")
	local coin = assets and assets:FindFirstChild("Coin")
	if coin and coin:IsA("BasePart") then
		return coin
	end
	local part = Instance.new("Part")
	part.Name = "Coin"
	part.Shape = Enum.PartType.Cylinder
	part.Size = Vector3.new(0.4, 2.2, 2.2)
	part.Color = Color3.fromRGB(255, 200, 40)
	part.Material = Enum.Material.Neon
	return part
end

local function existingPositions(): { Vector3 }
	local list: { Vector3 } = {}
	if folder then
		for _, coin in folder:GetChildren() do
			if coin:IsA("BasePart") then
				table.insert(list, coin.Position)
			end
		end
	end
	return list
end

local function farFromOthers(position: Vector3): boolean
	for _, other in existingPositions() do
		if (other - position).Magnitude < MIN_SPACING then
			return false
		end
	end
	return true
end

local function findSpot(map: Model): Vector3?
	local spawns = map:FindFirstChild("CoinSpawns")
	if spawns then
		local parts: { BasePart } = {}
		for _, child in spawns:GetChildren() do
			if child:IsA("BasePart") and farFromOthers(child.Position) then
				table.insert(parts, child)
			end
		end
		if #parts > 0 then
			return parts[random:NextInteger(1, #parts)].Position
		end
	end
	local pivot = map:GetPivot()
	local bounds = map:GetAttribute("Bounds")
	local size: Vector3
	if typeof(bounds) == "Vector3" then
		size = bounds
	else
		local _, boxSize = map:GetBoundingBox()
		size = boxSize
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { map }
	params.RespectCanCollide = true
	local overlap = OverlapParams.new()
	overlap.FilterType = Enum.RaycastFilterType.Include
	overlap.FilterDescendantsInstances = { map }
	overlap.RespectCanCollide = true
	for _ = 1, 30 do
		local offset = Vector3.new(random:NextNumber(-0.45, 0.45) * size.X, 0, random:NextNumber(-0.45, 0.45) * size.Z)
		local origin = pivot.Position + offset + Vector3.new(0, size.Y + 5, 0)
		local hit = workspace:Raycast(origin, Vector3.new(0, -(size.Y + 30), 0), params)
		if hit and hit.Normal.Y > 0.7 then
			local position = hit.Position + Vector3.new(0, 2.2, 0)
			local blocked = #workspace:GetPartBoundsInBox(CFrame.new(position), Vector3.new(2, 2.6, 2), overlap) > 0
			if not blocked and farFromOthers(position) then
				return position
			end
		end
	end
	return nil
end

local spawnCoin: (map: Model) -> ()

local function collect(coin: BasePart, player: Player)
	if not active or coin:GetAttribute("Collected") then
		return
	end
	if player:GetAttribute("Status") ~= "game" or player:GetAttribute("Alive") ~= true then
		return
	end
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not root or not root:IsA("BasePart") or (root.Position - coin.Position).Magnitude > settings.PickupRadius + coin.Size.Magnitude then
		return
	end
	coin:SetAttribute("Collected", true)
	local credited = math.max(1, math.floor(settings.Value * DataService.GetCoinMultiplier(player) + 0.5))
	DataService.AddCoins(player, credited, true)
	DataService.Notify(player, "CoinGain", { Amount = credited, Position = coin.Position })
	EffectService.Play("CoinPickup", coin.Position)
	CoinService.Collected:Fire(player, credited)
	coin:Destroy()
	local map = currentMap
	task.delay(settings.RespawnDelay, function()
		if active and map and map == currentMap and map.Parent then
			spawnCoin(map)
		end
	end)
end

spawnCoin = function(map: Model)
	if not folder then
		return
	end
	local position = findSpot(map)
	if not position then
		return
	end
	local coin = template():Clone()
	coin.Anchored = true
	coin.CanCollide = false
	coin.CanQuery = false
	coin.CanTouch = true
	coin.CFrame = CFrame.new(position) -- cilindro con el eje en X: la moneda queda de canto
	coin:SetAttribute("BaseY", position.Y)
	CollectionService:AddTag(coin, TAG)
	coin.Touched:Connect(function(hit)
		local model = hit:FindFirstAncestorOfClass("Model")
		local player = model and Players:GetPlayerFromCharacter(model)
		if player then
			collect(coin, player)
		end
	end)
	coin.Parent = folder
end

function CoinService.SpawnForRound(map: Model, playerCount: number)
	CoinService.Clear()
	local newFolder = Instance.new("Folder")
	newFolder.Name = "MapCoins"
	newFolder.Parent = workspace
	folder = newFolder
	currentMap = map
	active = true
	local count = math.min(settings.Max, settings.Base + settings.PerPlayer * playerCount)
	for _ = 1, count do
		spawnCoin(map)
	end
end

function CoinService.Clear()
	active = false
	currentMap = nil
	if folder then
		folder:Destroy()
		folder = nil
	end
end

return CoinService
