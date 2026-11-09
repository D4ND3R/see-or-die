--!strict
--[[
	CodesClient
	Tipo: LocalScript
	Ruta: StarterPlayer > StarterPlayerScripts > Client > CodesClient

	Botón CÓDIGOS del menú principal (MainMenuGui > Left > Buttons > Codes, justo debajo
	de JUGAR) y su panel (StarterGui > CodesGui): escribes el código y pulsas CANJEAR (o
	Enter). Los códigos y sus premios están en RewardsConfig.Codes; los valida y entrega
	RewardService (cada código, una vez por cuenta).

	GUI: Panel > Icon · Info · Input (TextBox) · Result · Redeem (Label, Icon)
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Controllers = Shared:WaitForChild("Controllers")
local PanelController = require(Controllers:WaitForChild("PanelController"))
local SfxController = require(Controllers:WaitForChild("SfxController"))
local UiVfxController = require(Controllers:WaitForChild("UiVfxController"))
local RewardsRemote = Shared:WaitForChild("Remotes"):WaitForChild("RewardsRemote") :: RemoteFunction

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local gui = playerGui:WaitForChild("CodesGui", 30)
local mainMenu = playerGui:WaitForChild("MainMenuGui", 30)
if not gui then
	warn("[CodesClient] Falta StarterGui > CodesGui.")
	return
end

local OK_COLOR = Color3.fromRGB(30, 150, 70)
local ERROR_COLOR = Color3.fromRGB(210, 50, 60)

local panel = gui:WaitForChild("Panel") :: GuiObject
local input = panel:WaitForChild("Input") :: TextBox
local result = panel:WaitForChild("Result") :: TextLabel
local redeemButton = panel:WaitForChild("Redeem") :: GuiButton
local busy = false

local function redeem()
	local code = input.Text
	if busy or code:gsub("%s", "") == "" then
		return
	end
	busy = true
	local ok, success, message = pcall(function()
		return RewardsRemote:InvokeServer("Redeem", code)
	end)
	busy = false
	if ok and success then
		result.TextColor3 = OK_COLOR
		result.Text = ("Code redeemed! %s"):format(if type(message) == "string" then message else "")
		input.Text = ""
		SfxController.Play("Purchase", { Group = "Ui" })
		UiVfxController.Burst("PurchaseSuccess", redeemButton, { Scale = 28 })
	else
		result.TextColor3 = ERROR_COLOR
		result.Text = if ok and type(message) == "string" then message else "Couldn't redeem it, try again"
		SfxController.Play("UIDenied", { Group = "Ui" })
		UiVfxController.Shake(input)
	end
end

PanelController.Register("Codes", panel, function()
	result.Text = ""
end)

UiVfxController.BindButton(redeemButton, { Sound = false })
redeemButton.Activated:Connect(redeem)
input.FocusLost:Connect(function(enterPressed)
	if enterPressed then
		redeem()
	end
end)
local closeButton = panel:FindFirstChild("Close")
if closeButton and closeButton:IsA("GuiButton") then
	UiVfxController.BindButton(closeButton, { Sound = false })
	closeButton.Activated:Connect(function()
		PanelController.Close("Codes")
	end)
end

local codesButton = mainMenu and mainMenu:FindFirstChild("Codes", true)
if codesButton and codesButton:IsA("GuiButton") then
	UiVfxController.BindButton(codesButton)
	codesButton.Activated:Connect(function()
		PanelController.Open("Codes")
	end)
end
