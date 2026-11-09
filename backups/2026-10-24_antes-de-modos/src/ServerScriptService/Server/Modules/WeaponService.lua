--!strict
--[[
	WeaponService
	Tipo: ModuleScript (servidor)
	Ruta: ServerScriptService > Server > Modules > WeaponService

	Entrega y retira las armas. Las Tools están en ServerStorage > Weapons y su nombre es
	la clave de WeaponsConfig. Cada Tool entregada lleva el atributo "WeaponName" (lo usa
	WeaponClient) y un WeaponModule que atiende Tool.Activated en el servidor.

	Reglas de daño: solo durante la partida, entre jugadores vivos de roles distintos
	(el ciego daña a los supervivientes y viceversa). Los modelos que no son jugadores
	solo reciben daño si tienen el atributo WeaponTarget = true (muñeco de pruebas).
]]

local ServerStorage = game:GetService("ServerStorage")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

assert(RunService:IsServer(), "WeaponService solo funciona en el servidor")

local WeaponModule = require(script.Parent:WaitForChild("WeaponModule"))
local PlayerManager = require(script.Parent:WaitForChild("PlayerManager"))
local WeaponsConfig = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Modules"):WaitForChild("WeaponsConfig"))

local WeaponsFolder = ServerStorage:WaitForChild("Weapons")

local WeaponService = {}

local function canDamage(attacker: Player, target: Player?, targetModel: Model): boolean
	if not target then
		return targetModel:GetAttribute("WeaponTarget") == true
	end
	if target == attacker then
		return false
	end
	if PlayerManager:GetStatus(attacker) ~= "game" or PlayerManager:GetStatus(target) ~= "game" then
		return false
	end
	if PlayerManager:IsAlive(attacker) ~= true or PlayerManager:IsAlive(target) ~= true then
		return false
	end
	local attackerRole = PlayerManager:GetRole(attacker)
	local targetRole = PlayerManager:GetRole(target)
	return attackerRole ~= nil and targetRole ~= nil and attackerRole ~= "na" and attackerRole ~= targetRole
end

-- Clona la Tool en la mochila del jugador. Devuelve la Tool o nil si no se pudo.
function WeaponService.Give(player: Player, weaponName: string): Tool?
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
	tool.Parent = backpack

	local instance = WeaponModule.new(player, tool, weaponName, settings, canDamage)
	tool.Activated:Connect(function()
		instance:Attack()
	end)
	tool.Destroying:Connect(function()
		instance:Destroy()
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

return WeaponService
