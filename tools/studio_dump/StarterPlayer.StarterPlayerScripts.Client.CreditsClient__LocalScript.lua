--!strict
--[[
	CreditsClient
	Tipo: LocalScript
	Ruta: StarterPlayer > StarterPlayerScripts > Client > CreditsClient

	Panel CRÉDITOS (desde el MENÚ o el menú principal). El contenido está en
	ReplicatedStorage > Shared > Modules > CreditsConfig; la música de respaldo que suena
	(AudioConfig.Music.FallbackPlaylists) se añade sola.

	GUI en StarterGui > CreditsGui (editable en Studio):
	  Panel > Title · Back · Close · List
	  Templates > Section (TextLabel) · Row (Role, Name)
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SettingsFolder = game:GetService("ReplicatedStorage"):WaitForChild("Settings")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Controllers = Shared:WaitForChild("Controllers")
local CreditsConfig = require(SettingsFolder:WaitForChild("CreditsConfig"))
local AudioConfig = require(SettingsFolder:WaitForChild("AudioConfig"))
local PanelController = require(Controllers:WaitForChild("PanelController"))
local UiVfxController = require(Controllers:WaitForChild("UiVfxController"))

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local gui = playerGui:WaitForChild("CreditsGui", 30)
if not gui then
	warn("[CreditsClient] Falta StarterGui > CreditsGui.")
	return
end
local panel = gui:WaitForChild("Panel") :: GuiObject
local list = panel:WaitForChild("List")
local templates = gui:WaitForChild("Templates")
local sectionTemplate = templates:WaitForChild("Section") :: GuiObject
local rowTemplate = templates:WaitForChild("Row") :: GuiObject
sectionTemplate.Visible = false
rowTemplate.Visible = false

local order = 0

local function addSection(title: string)
	order += 1
	local section = sectionTemplate:Clone()
	section.LayoutOrder = order
	section.Visible = true
	if section:IsA("TextLabel") then
		section.Text = string.upper(title)
	end
	section.Parent = list
end

local function addRow(role: string, name: string)
	order += 1
	local row = rowTemplate:Clone()
	row.LayoutOrder = order
	row.Visible = true
	local roleLabel = row:FindFirstChild("Role")
	if roleLabel and roleLabel:IsA("TextLabel") then
		roleLabel.Text = role
	end
	local nameLabel = row:FindFirstChild("Name")
	if nameLabel and nameLabel:IsA("TextLabel") then
		nameLabel.Text = name
	end
	row.Parent = list
end

for _, section in CreditsConfig.Sections do
	addSection(section.Title)
	for _, row in section.Rows do
		addRow(row.Role, row.Name)
	end
end

-- Música de respaldo (biblioteca de Roblox) mientras no estén subidas las canciones propias
local playlists = (AudioConfig.Music :: any).FallbackPlaylists
if type(playlists) == "table" then
	local titles: { string } = {}
	local seen: { [string]: boolean } = {}
	for _, playlist in playlists do
		for _, track in playlist do
			if type(track) == "table" and type(track.Title) == "string" and not seen[track.Title] then
				seen[track.Title] = true
				table.insert(titles, track.Title)
			end
		end
	end
	if #titles > 0 then
		table.sort(titles)
		addSection("Music")
		for _, title in titles do
			addRow("Roblox audio library", title)
		end
	end
end
addSection(CreditsConfig.Thanks)

PanelController.Register("Credits", panel)
local closeButton = panel:FindFirstChild("Close")
if closeButton and closeButton:IsA("GuiButton") then
	UiVfxController.BindButton(closeButton, { Sound = false })
	closeButton.Activated:Connect(function()
		PanelController.Close("Credits")
	end)
end
