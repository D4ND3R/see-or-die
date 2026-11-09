--!strict
--[[
	UiAnimClient
	Tipo: LocalScript
	Ruta: StarterPlayer > StarterPlayerScripts > Client > UiAnimClient

	Anima toda la interfaz según sus atributos (Anim, Entrance... ver UiAnimator): iconos
	que se menean, brillos que cruzan los botones, personajes que flotan, el HUD que entra
	deslizándose al salir del menú principal. Para animar algo nuevo basta con ponerle el
	atributo en Studio.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local UiAnimator = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Controllers"):WaitForChild("UiAnimator"))

local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")
UiAnimator.Watch(playerGui)
