--!strict
--[[
	BlindVisionClient
	Tipo: LocalScript
	Ruta: StarterPlayer > StarterPlayerScripts > Client > BlindVisionClient

	Activa la visión del ciego (ReplicatedStorage > Shared > Modules > BlindVision)
	mientras el atributo "Blind" del jugador sea true. Lo pone el servidor en
	PlayerManager: solo vale true para el ciego vivo durante la partida.

	El eco fuerte y la visión total son habilidades del inventario (AbilitiesClient, Q).
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Modules = ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Modules")
local BlindVision = require(Modules:WaitForChild("BlindVision"))

local player = Players.LocalPlayer

local function updateBlindness()
	if player:GetAttribute("Blind") == true then
		BlindVision.Enable()
	else
		BlindVision.Disable()
	end
end

local attributeConnection = player:GetAttributeChangedSignal("Blind"):Connect(updateBlindness)
script.Destroying:Connect(function()
	attributeConnection:Disconnect()
	BlindVision.Disable()
end)
updateBlindness()
