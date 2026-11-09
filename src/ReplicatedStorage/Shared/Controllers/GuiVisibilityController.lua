--!strict
--[[
	GuiVisibilityController
	Tipo: ModuleScript (solo cliente)
	Ruta: ReplicatedStorage > Shared > Controllers > GuiVisibilityController

	Oculta la interfaz del juego mientras algo ocupa la pantalla (menú principal, pantalla
	de carga de la partida, cinemática). Cada sistema pide ocultar con su propia clave y la
	interfaz vuelve cuando ya nadie la oculta. Si un script enciende un ScreenGui oculto
	(p. ej. la votación de modo), se recuerda y se enciende al terminar.

	  GuiVisibilityController.Hide(clave, { nombres de ScreenGui }?)   nil = HUD_SCREENS
	  GuiVisibilityController.Show(clave)
	  GuiVisibilityController.HUD_SCREENS
]]

local Players = game:GetService("Players")
local StarterGui = game:GetService("StarterGui")

local GuiVisibilityController = {}

GuiVisibilityController.HUD_SCREENS = {
	"HudGui",
	"MenuGui",
	"RoundGui",
	"PlayerListGui",
	"SoundIndicatorGui",
	"CustomMovementCrosshair",
	"InventoryGui",
	"ArmoryGui",
	"EmotesGui",
	"ShopGui",
	"ModeVoteGui",
	"SpectateGui",
	"HotbarGui",
}

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

local requests: { [string]: { [string]: boolean } } = {}
local wanted: { [ScreenGui]: boolean } = {} -- lo que estaría encendido sin ocultar
local watched: { [ScreenGui]: boolean } = {}

local function isHidden(name: string): boolean
	for _, names in requests do
		if names[name] then
			return true
		end
	end
	return false
end

local function apply(screen: ScreenGui)
	if isHidden(screen.Name) then
		if wanted[screen] == nil then
			wanted[screen] = screen.Enabled
		end
		if screen.Enabled then
			screen.Enabled = false
		end
	elseif wanted[screen] ~= nil then
		local value = wanted[screen]
		wanted[screen] = nil
		screen.Enabled = value
	end
end

local function watch(screen: ScreenGui)
	if watched[screen] then
		return
	end
	watched[screen] = true
	-- Las señales pueden llegar diferidas, así que solo cuenta que alguien lo ENCIENDA
	-- mientras está oculto: se recuerda y se vuelve a apagar
	screen:GetPropertyChangedSignal("Enabled"):Connect(function()
		if isHidden(screen.Name) and screen.Enabled then
			wanted[screen] = true
			screen.Enabled = false
		end
	end)
	screen.Destroying:Connect(function()
		watched[screen] = nil
		wanted[screen] = nil
	end)
	apply(screen)
end

local function refresh()
	for _, descendant in playerGui:GetDescendants() do
		if descendant:IsA("ScreenGui") then
			watch(descendant)
			apply(descendant)
		end
	end
	-- La mochila de Roblox está siempre apagada: la sustituye el botón del arma (HudGui >
	-- WeaponSlot, WeaponSlotClient)
	pcall(function()
		StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Backpack, false)
	end)
end

playerGui.DescendantAdded:Connect(function(descendant)
	if descendant:IsA("ScreenGui") then
		watch(descendant)
	end
end)

function GuiVisibilityController.Hide(key: string, names: { string }?)
	local set: { [string]: boolean } = {}
	local list: { string } = names or GuiVisibilityController.HUD_SCREENS
	for _, name in list do
		set[name] = true
	end
	requests[key] = set
	refresh()
end

function GuiVisibilityController.Show(key: string)
	if requests[key] == nil then
		return
	end
	requests[key] = nil
	refresh()
end

function GuiVisibilityController.IsHiding(key: string): boolean
	return requests[key] ~= nil
end

return GuiVisibilityController
