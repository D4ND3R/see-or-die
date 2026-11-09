--!strict
--[[
	WeaponService
	Tipo: ModuleScript (servidor)
	Ruta: ServerScriptService > Server > Modules > WeaponService

	Entrega y retira las armas. Las Tools están en ServerStorage > Weapons y su nombre es
	la clave de WeaponsConfig. Cada Tool entregada lleva el atributo "WeaponName" (lo usa
	WeaponClient), la skin del jugador (SkinApplier) y un WeaponModule que atiende el
	ataque en el servidor.

	Quién recibe arma lo decide cada modo de juego (GameModes). El daño lo decide
	DamageService con las reglas del modo.

	WeaponRemote (RemoteEvent):
	  cliente → servidor  ("Fire", tool, dirección)   escopeta y bazuca (apuntan con la cámara)
	  servidor → clientes ("Shot", personaje, nombre, origen, { puntos de impacto })
]]

local ServerStorage = game:GetService("ServerStorage")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

assert(RunService:IsServer(), "WeaponService solo funciona en el servidor")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local SharedModules = Shared:WaitForChild("Modules")
local WeaponModule = require(script.Parent:WaitForChild("WeaponModule"))
local WeaponsConfig = require(SharedModules:WaitForChild("WeaponsConfig"))
local SkinApplier = require(SharedModules:WaitForChild("SkinApplier"))
local WeaponRemote = Shared:WaitForChild("Remotes"):WaitForChild("WeaponRemote") :: RemoteEvent

local WeaponsFolder = ServerStorage:WaitForChild("Weapons")

local WeaponService = {}

local instances: { [Tool]: WeaponModule.WeaponInstance } = {}
local started = false

-- Clona la Tool en la mochila del jugador con su skin. Devuelve la Tool o nil.
function WeaponService.Give(player: Player, weaponName: string, skinId: string?): Tool?
	local settings = WeaponsConfig[weaponName]
	local template = WeaponsFolder:FindFirstChild(weaponName)
	if not settings or not template or not template:IsA("Tool") then
		warn(("[WeaponService] No existe el arma %q (ServerStorage.Weapons + WeaponsConfig)."):format(weaponName))
		return nil
	end
	local backpack = player:FindFirstChildOfClass("Backpack")
	if not backpack then
		return nil
	end

	local tool = template:Clone()
	tool:SetAttribute("WeaponName", weaponName)
	tool.CanBeDropped = false
	SkinApplier.Apply(tool, skinId or "Default")
	tool.Parent = backpack

	local instance = WeaponModule.new(player, tool, weaponName, settings, skinId or "Default")
	instances[tool] = instance
	tool.Activated:Connect(function()
		if settings.Kind == "Melee" then
			instance:Attack()
		end
	end)
	tool.Equipped:Connect(function()
		instance:OnEquipped()
	end)
	tool.Unequipped:Connect(function()
		instance:OnUnequipped()
	end)
	tool.Destroying:Connect(function()
		instance:Destroy()
		instances[tool] = nil
	end)
	return tool
end

-- Quita todas las armas del jugador (mochila y manos).
function WeaponService.StripAll(player: Player)
	local containers: { Instance? } = { player:FindFirstChildOfClass("Backpack"), player.Character }
	for _, container in containers do
		if not container then
			continue
		end
		for _, child in container:GetChildren() do
			if child:IsA("Tool") and child:GetAttribute("WeaponName") ~= nil then
				child:Destroy()
			end
		end
	end
end

function WeaponService.Start()
	if started then
		return
	end
	started = true
	WeaponRemote.OnServerEvent:Connect(function(player: Player, action: unknown, tool: unknown, direction: unknown)
		if action ~= "Fire" or typeof(tool) ~= "Instance" or typeof(direction) ~= "Vector3" then
			return
		end
		local instance = instances[tool :: Tool]
		if instance and instance.Player == player then
			instance:Fire(direction :: Vector3)
		end
	end)
end

return WeaponService
