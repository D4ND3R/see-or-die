--!strict
--[[
	AdminClient
	Tipo: LocalScript
	Ruta: StarterPlayer > StarterPlayerScripts > Client > AdminClient

	Consola de admin (Cmdr) en el cliente. Solo se activa si el servidor te dio nivel de
	admin (atributo "AdminLevel" > 0, AdminService). Se abre con F2
	(AdminConfig.ActivationKeys) o escribiendo /cmdr en el chat (sirve en móvil y consola).
	Los permisos los comprueba el servidor; esto solo decide si se enseña la consola.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TextChatService = game:GetService("TextChatService")

local AdminConfig = require(ReplicatedStorage:WaitForChild("Settings"):WaitForChild("AdminConfig")) :: any

local player = Players.LocalPlayer
local CmdrClient = require(ReplicatedStorage:WaitForChild("CmdrClient")) :: any

CmdrClient:SetActivationKeys(AdminConfig.ActivationKeys)
CmdrClient:SetPlaceName("SEE OR DIE")

local function isAdmin(): boolean
	local level = player:GetAttribute("AdminLevel")
	return type(level) == "number" and level > 0
end

local function refresh()
	CmdrClient:SetEnabled(isAdmin())
end
player:GetAttributeChangedSignal("AdminLevel"):Connect(refresh)
refresh()

-- /cmdr en el chat abre o cierra la consola (sin teclado físico)
local command = Instance.new("TextChatCommand")
command.Name = "CmdrToggle"
command.PrimaryAlias = AdminConfig.ChatCommand
command.Parent = TextChatService
command.Triggered:Connect(function(source: TextSource)
	if source.UserId == player.UserId and isAdmin() then
		CmdrClient:Toggle()
	end
end)
