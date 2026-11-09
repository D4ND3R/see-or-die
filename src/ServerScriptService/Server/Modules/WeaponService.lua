--!strict
--[[
	WeaponService
	Tipo: ModuleScript (servidor)
	Ruta: ServerScriptService > Server > Modules > WeaponService

	Entrega y retira las armas. Las Tools están en ServerStorage > Weapons y su nombre es
	la clave de WeaponsConfig. Cada Tool entregada lleva el atributo "WeaponName" (lo usa
	WeaponClient), la skin del jugador (SkinApplier) y quién atiende el ataque:
	  Melee               MeleeService (sistema de combate común; atributo "MeleeWeapon"
	                      para MeleeClient)
	  Hitscan/Projectile  WeaponModule (WeaponRemote "Fire")
	  Tool                la propia Tool con sus scripts (el RPG)
	Los atributos Item* (nombre, icono, rareza, skin y su color) dicen cómo se ve el botón
	del arma del HUD (WeaponSlotClient).

	Quién recibe arma lo decide cada modo de juego (GameModes). El daño lo decide
	DamageService con las reglas del modo.

	WeaponRemote (RemoteEvent):
	  cliente → servidor  ("Fire", tool, dirección)   escopeta y bazuca (apuntan con la cámara)
	  servidor → clientes ("Shot", personaje, nombre, origen, { puntos de impacto })
]]

local ServerStorage = game:GetService("ServerStorage")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SettingsFolder = game:GetService("ReplicatedStorage"):WaitForChild("Settings")

assert(RunService:IsServer(), "WeaponService solo funciona en el servidor")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local SharedModules = Shared:WaitForChild("Modules")
local WeaponModule = require(script.Parent:WaitForChild("WeaponModule"))
local MeleeService = require(script.Parent:WaitForChild("MeleeService"))
local WeaponsConfig = require(SettingsFolder:WaitForChild("WeaponsConfig"))
local SkinApplier = require(SharedModules:WaitForChild("SkinApplier"))
local SkinsConfig = require(SettingsFolder:WaitForChild("SkinsConfig"))
local AntiCheatService = require(script.Parent:WaitForChild("AntiCheatService"))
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
	-- Cómo se ve en el botón del arma del HUD (WeaponSlotClient)
	local skin = SkinsConfig[skinId or "Default"] or SkinsConfig.Default
	tool:SetAttribute("ItemName", settings.DisplayName)
	tool:SetAttribute("ItemDescription", settings.Description)
	tool:SetAttribute("ItemIcon", settings.Icon)
	tool:SetAttribute("ItemRarity", settings.Rarity)
	tool:SetAttribute("ItemOrder", settings.Order)
	if skin and (skinId or "Default") ~= "Default" then
		tool:SetAttribute("ItemSkin", skin.Name)
		tool:SetAttribute("ItemSkinRarity", skin.Rarity)
		tool:SetAttribute("ItemColor", skin.Swatch)
	end
	tool.Parent = backpack

	local instance = WeaponModule.new(player, tool, weaponName, settings, skinId or "Default")
	instances[tool] = instance
	if settings.Kind == "Melee" then
		tool:SetAttribute("MeleeWeapon", weaponName)
	end
	tool.Equipped:Connect(function()
		instance:OnEquipped()
		if settings.Kind == "Melee" then
			MeleeService.Equip(player, tool, weaponName)
		end
	end)
	tool.Unequipped:Connect(function()
		instance:OnUnequipped()
		if settings.Kind == "Melee" then
			MeleeService.Unequip(tool)
		end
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
	MeleeService.Start()
	WeaponRemote.OnServerEvent:Connect(function(player: Player, action: unknown, tool: unknown, direction: unknown)
		if action ~= "Fire" or typeof(tool) ~= "Instance" or typeof(direction) ~= "Vector3" then
			return
		end
		-- Direcciones imposibles (NaN, infinito): solo las manda un cliente manipulado
		local aim = direction :: Vector3
		if aim.X ~= aim.X or aim.Y ~= aim.Y or aim.Z ~= aim.Z or aim.Magnitude > 1e4 then
			AntiCheatService.Flag(player, 5, "BadInput", "WeaponRemote")
			return
		end
		local instance = instances[tool :: Tool]
		if instance and instance.Player == player then
			instance:Fire(direction :: Vector3)
		end
	end)
end

return WeaponService
