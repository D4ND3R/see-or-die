--!strict
--[[
	NameTagClient
	Tipo: LocalScript
	Ruta: StarterPlayer > StarterPlayerScripts > Client > NameTagClient

	Sustituye los nombres de Roblox sobre las cabezas por una etiqueta con el estilo del
	juego que dice de qué bando es cada uno (equipo, color e icono de ModesConfig.Teams),
	sus victorias y si es VIP (nombre dorado).

	  · En el lobby se ven siempre (hasta 100 studs).
	  · En partida, las de los enemigos no atraviesan paredes (hasta 60 studs); las de tus
	    compañeros sí. Con Sigilo o Fantasma el enemigo no muestra etiqueta.
	  · Si eres el ciego no ves ninguna (con la oscuridad solo se ven los contornos).

	Plantilla editable en Studio: ReplicatedStorage > Assets > UI > NameTag (BillboardGui)
	  Container > TeamIcon, PlayerName, TeamLabel, VipBadge, Wins > Amount
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SettingsFolder = game:GetService("ReplicatedStorage"):WaitForChild("Settings")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Modules = Shared:WaitForChild("Modules")
local ModesConfig = require(SettingsFolder:WaitForChild("ModesConfig"))
local AssetIds = require(Modules:WaitForChild("AssetIds"))

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

local VIP_COLOR = Color3.fromRGB(255, 210, 74)
local LOBBY_DISTANCE = 100
local MATCH_DISTANCE = 60
local UPDATE_INTERVAL = 0.25

type Tag = {
	Player: Player,
	Gui: BillboardGui,
	Character: Model,
}

local folder = Instance.new("Folder")
folder.Name = "NameTags"
folder.Parent = playerGui

local tags: { [Player]: Tag } = {}

local function template(): BillboardGui?
	local assets = ReplicatedStorage:FindFirstChild("Assets")
	local ui = assets and assets:FindFirstChild("UI")
	local tag = ui and ui:FindFirstChild("NameTag")
	return if tag and tag:IsA("BillboardGui") then tag else nil
end

local function text(parent: Instance, name: string): TextLabel?
	local found = parent:FindFirstChild(name, true)
	return if found and found:IsA("TextLabel") then found else nil
end

local function removeTag(other: Player)
	local tag = tags[other]
	if tag then
		tag.Gui:Destroy()
		tags[other] = nil
	end
end

local function fill(tag: Tag)
	local other = tag.Player
	local gui = tag.Gui
	local status = other:GetAttribute("Status")
	local inMatch = status == "game"
	local teamId = other:GetAttribute("Team")
	local team = ModesConfig.GetTeam(if inMatch and type(teamId) == "string" then teamId else "Lobby")
	if status == "spectator" then
		team = { Name = "Spectator", Color = Color3.fromRGB(190, 190, 200), Icon = "IconCamera", Collide = false, Order = 0 }
	elseif status == "noplay" then
		team = { Name = "Not playing", Color = Color3.fromRGB(150, 150, 160), Icon = "IconNoPlay", Collide = false, Order = 0 }
	end
	local vip = other:GetAttribute("VIP") == true
	local name = text(gui, "PlayerName")
	if name then
		name.Text = other.DisplayName
		name.TextColor3 = if vip then VIP_COLOR else Color3.new(1, 1, 1)
	end
	local teamLabel = text(gui, "TeamLabel")
	if teamLabel and team then
		teamLabel.Text = string.upper(team.Name)
		teamLabel.TextColor3 = team.Color
	end
	local icon = gui:FindFirstChild("TeamIcon", true)
	if icon and icon:IsA("ImageLabel") and team then
		icon.Image = AssetIds.Images[team.Icon] or ""
	end
	local badge = gui:FindFirstChild("VipBadge", true)
	if badge and badge:IsA("GuiObject") then
		badge.Visible = vip
	end
	local wins = gui:FindFirstChild("Wins", true)
	local amount = wins and text(wins, "Amount")
	if amount then
		local value = other:GetAttribute("Wins")
		amount.Text = tostring(if type(value) == "number" then value else 0)
	end
end

local function hideDefault(character: Model)
	local humanoid = character:FindFirstChildOfClass("Humanoid") or character:WaitForChild("Humanoid", 5)
	if humanoid and humanoid:IsA("Humanoid") then
		humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	end
end

local function attach(other: Player, character: Model)
	removeTag(other)
	task.spawn(hideDefault, character)
	if other == player then
		return
	end
	local source = template()
	local head = character:WaitForChild("Head", 5)
	if not source or not head or not head:IsA("BasePart") or other.Character ~= character then
		return
	end
	local gui = source:Clone()
	gui.Name = other.Name
	gui.Adornee = head
	gui.ResetOnSpawn = false
	gui.Parent = folder
	local tag = { Player = other, Gui = gui, Character = character }
	tags[other] = tag
	fill(tag)
end

local function watch(other: Player)
	if other.Character then
		task.spawn(attach, other, other.Character)
	end
	other.CharacterAdded:Connect(function(character)
		attach(other, character)
	end)
	for _, attribute in { "Team", "Status", "VIP", "Wins", "Role" } do
		other:GetAttributeChangedSignal(attribute):Connect(function()
			local tag = tags[other]
			if tag then
				fill(tag)
			end
		end)
	end
end


-- NPC (muñecos del tutorial, etiqueta AnimatedNPC): misma etiqueta que los jugadores.
-- Atributos del modelo: TagName (nombre), TagLabel (texto de abajo), TagColor
local CollectionService = game:GetService("CollectionService")
local function attachNpc(model: Instance)
	if not model:IsA("Model") then
		return
	end
	local source = template()
	local head = model:WaitForChild("Head", 5)
	if not source or not head or not head:IsA("BasePart") or not model.Parent then
		return
	end
	local humanoid = model:FindFirstChildOfClass("Humanoid")
	if humanoid then
		humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	end
	local gui = source:Clone()
	gui.Name = "NpcTag"
	gui.Adornee = head
	gui.MaxDistance = LOBBY_DISTANCE
	gui.AlwaysOnTop = false
	local tagName = model:GetAttribute("TagName")
	local tagLabel = model:GetAttribute("TagLabel")
	local tagColor = model:GetAttribute("TagColor")
	local color = if typeof(tagColor) == "Color3" then tagColor else Color3.fromRGB(190, 190, 200)
	local name = text(gui, "PlayerName")
	if name then
		name.Text = if type(tagName) == "string" then tagName else model.Name
		name.TextColor3 = Color3.new(1, 1, 1)
	end
	local teamLabel = text(gui, "TeamLabel")
	if teamLabel then
		teamLabel.Text = if type(tagLabel) == "string" then tagLabel else "NPC"
		teamLabel.TextColor3 = color
	end
	local icon = gui:FindFirstChild("TeamIcon", true)
	if icon and icon:IsA("ImageLabel") then
		local iconKey = model:GetAttribute("TagIcon")
		icon.Image = if type(iconKey) == "string" then AssetIds.Images[iconKey] or "" else ""
		icon.Visible = icon.Image ~= ""
	end
	for _, hiddenName in { "VipBadge", "Wins" } do
		local item = gui:FindFirstChild(hiddenName, true)
		if item and item:IsA("GuiObject") then
			item.Visible = false
		end
	end
	gui.Parent = model -- se va con el muñeco
end
CollectionService:GetInstanceAddedSignal("AnimatedNPC"):Connect(attachNpc)
for _, model in CollectionService:GetTagged("AnimatedNPC") do
	task.spawn(attachNpc, model)
end

for _, other in Players:GetPlayers() do
	watch(other)
end
Players.PlayerAdded:Connect(watch)
Players.PlayerRemoving:Connect(removeTag)

-- Visibilidad según la situación (cada poco, no cada frame)
local accumulator = 0
RunService.Heartbeat:Connect(function(dt: number)
	accumulator += dt
	if accumulator < UPDATE_INTERVAL then
		return
	end
	accumulator = 0
	local iAmBlind = player:GetAttribute("Blind") == true
	local iAmInMatch = player:GetAttribute("Status") == "game"
	for other, tag in tags do
		local character = tag.Character
		if not character.Parent or other.Character ~= character then
			removeTag(other)
			continue
		end
		local otherInMatch = other:GetAttribute("Status") == "game"
		local teammate = otherInMatch and iAmInMatch and ModesConfig.SameSide(player, other)
		local hiddenByAbility = otherInMatch and not teammate
			and (character:GetAttribute("Stealth") == true or character:GetAttribute("Ghost") == true)
		tag.Gui.Enabled = not iAmBlind and not hiddenByAbility
		tag.Gui.AlwaysOnTop = not otherInMatch or teammate
		tag.Gui.MaxDistance = if otherInMatch then MATCH_DISTANCE else LOBBY_DISTANCE
	end
end)
