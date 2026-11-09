--!strict
--[[
	PlayerListClient
	Tipo: LocalScript
	Ruta: StarterPlayer > StarterPlayerScripts > Client > PlayerListClient

	Sustituye la lista de jugadores de Roblox por una propia que ven todos, agrupada por
	equipos. En partida los equipos son los del modo (Ciegos, Supervivientes, Equipo
	rojo/azul, Rey, Aspirantes, Todos contra todos: ModesConfig.Teams); fuera de ella,
	Espectadores, Lobby y No juegan. Cada fila muestra las victorias del jugador (atributo
	"Wins") y el nombre dorado si es VIP. Tab la muestra u oculta.

	El diseño está en StarterGui > PlayerListGui (editable en Studio):
	  Container                (aquí van las secciones)
	  Templates
	    Section > Header (Icon, Title, Count) · List
	    PlayerRow > Avatar, PlayerName, Tag ("Tú"), Wins (Icon, Amount)

	Puedes cambiar colores, tamaños y posiciones; el script solo rellena textos e iconos.
]]

local Players = game:GetService("Players")
local StarterGui = game:GetService("StarterGui")
local UserInputService = game:GetService("UserInputService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SettingsFolder = game:GetService("ReplicatedStorage"):WaitForChild("Settings")

local Modules = ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Modules")
local AssetIds = require(Modules:WaitForChild("AssetIds"))
local ModesConfig = require(SettingsFolder:WaitForChild("ModesConfig"))

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local GUI_NAME = "PlayerListGui"
local VIP_COLOR = Color3.fromRGB(255, 210, 74)

type Section = {
	Id: string,
	Title: string,
	Color: Color3,
	Icon: string,
	Order: number,
}

local STATUS_SECTIONS: { [string]: Section } = {
	spectator = { Id = "spectator", Title = "Spectators", Color = Color3.fromRGB(180, 180, 190), Icon = "IconCamera", Order = 50 },
	lobby = { Id = "lobby", Title = "Lobby", Color = Color3.fromRGB(120, 180, 255), Icon = "IconHouse", Order = 60 },
	noplay = { Id = "noplay", Title = "Not playing", Color = Color3.fromRGB(130, 130, 140), Icon = "IconNoPlay", Order = 70 },
}

--------------------------------------------------------------------------------
-- Desactivar la lista de Roblox
--------------------------------------------------------------------------------
task.spawn(function()
	for _ = 1, 20 do
		local ok = pcall(function()
			StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.PlayerList, false)
		end)
		if ok then
			return
		end
		task.wait(0.5)
	end
end)

--------------------------------------------------------------------------------
-- Render
--------------------------------------------------------------------------------
local gui: ScreenGui? = nil
local visible = true
local thumbnails: { [number]: string } = {}
local renderQueued = false

local function getGui(): ScreenGui?
	local existing = playerGui:FindFirstChild(GUI_NAME)
	if existing and existing:IsA("ScreenGui") then
		return existing
	end
	return nil
end

local function loadThumbnail(userId: number, avatar: ImageLabel)
	local cached = thumbnails[userId]
	if cached then
		avatar.Image = cached
		return
	end
	task.spawn(function()
		local ok, image = pcall(function()
			return Players:GetUserThumbnailAsync(userId, Enum.ThumbnailType.HeadShot, Enum.ThumbnailSize.Size48x48)
		end)
		if ok and type(image) == "string" then
			thumbnails[userId] = image
			if avatar.Parent then
				avatar.Image = image
			end
		end
	end)
end

local function sectionFor(other: Player): Section
	local status = other:GetAttribute("Status")
	local statusText = if type(status) == "string" then status else "lobby"
	if statusText == "game" then
		local teamId = other:GetAttribute("Team")
		local team = ModesConfig.GetTeam(if type(teamId) == "string" then teamId else nil)
		if team and teamId ~= "Lobby" then
			return { Id = "team_" .. tostring(teamId), Title = team.Name, Color = team.Color, Icon = team.Icon, Order = team.Order }
		end
	end
	return STATUS_SECTIONS[statusText] or STATUS_SECTIONS.lobby
end

local function render()
	renderQueued = false
	local currentGui = getGui()
	if not currentGui then
		return -- llega desde StarterGui al aparecer el personaje (ChildAdded vuelve a pedir el render)
	end
	gui = currentGui
	currentGui.Enabled = true
	local container = currentGui:FindFirstChild("Container")
	local templates = currentGui:FindFirstChild("Templates")
	local sectionTemplate = templates and templates:FindFirstChild("Section")
	local rowTemplate = templates and templates:FindFirstChild("PlayerRow")
	if not container or not sectionTemplate or not rowTemplate then
		warn("[PlayerList] PlayerListGui necesita Container y Templates > Section / PlayerRow.")
		return
	end
	if sectionTemplate:IsA("GuiObject") then
		sectionTemplate.Visible = false
	end
	if rowTemplate:IsA("GuiObject") then
		rowTemplate.Visible = false
	end
	if container:IsA("GuiObject") then
		container.Visible = visible
	end

	for _, child in container:GetChildren() do
		if child:GetAttribute("PlayerListGenerated") == true then
			child:Destroy()
		end
	end

	local grouped: { [string]: { Player } } = {}
	local sections: { [string]: Section } = {}
	for _, other in Players:GetPlayers() do
		local section = sectionFor(other)
		sections[section.Id] = section
		grouped[section.Id] = grouped[section.Id] or {}
		table.insert(grouped[section.Id], other)
	end

	for sectionId, members in grouped do
		local section = sections[sectionId]
		table.sort(members, function(a, b)
			local winsA = a:GetAttribute("Wins")
			local winsB = b:GetAttribute("Wins")
			local numberA = if type(winsA) == "number" then winsA else 0
			local numberB = if type(winsB) == "number" then winsB else 0
			if numberA ~= numberB then
				return numberA > numberB
			end
			return a.DisplayName:lower() < b.DisplayName:lower()
		end)
		local sectionFrame = sectionTemplate:Clone()
		sectionFrame:SetAttribute("PlayerListGenerated", true)
		if sectionFrame:IsA("GuiObject") then
			sectionFrame.LayoutOrder = section.Order
			sectionFrame.Visible = true
		end
		local title = sectionFrame:FindFirstChild("Title", true)
		if title and title:IsA("TextLabel") then
			title.Text = section.Title
			title.TextColor3 = section.Color
		end
		local count = sectionFrame:FindFirstChild("Count", true)
		if count and count:IsA("TextLabel") then
			count.Text = tostring(#members)
		end
		local icon = sectionFrame:FindFirstChild("Icon", true)
		if icon and icon:IsA("ImageLabel") then
			icon.Image = AssetIds.Images[section.Icon] or ""
		end
		local list = sectionFrame:FindFirstChild("List") or sectionFrame
		for index, member in members do
			local row = rowTemplate:Clone()
			row.Name = member.Name
			if row:IsA("GuiObject") then
				row.LayoutOrder = index
				row.Visible = true
			end
			local vip = member:GetAttribute("VIP") == true
			local nameLabel = row:FindFirstChild("PlayerName", true)
			if nameLabel and nameLabel:IsA("TextLabel") then
				nameLabel.Text = member.DisplayName
				nameLabel.TextColor3 = if vip then VIP_COLOR else Color3.new(1, 1, 1)
				if member == player then
					nameLabel.Font = Enum.Font.GothamBold
				end
			end
			local tag = row:FindFirstChild("Tag", true)
			if tag and tag:IsA("TextLabel") then
				tag.Text = if member == player then "You" elseif vip then "VIP" else ""
				tag.TextColor3 = if vip and member ~= player then VIP_COLOR else tag.TextColor3
			end
			local wins = row:FindFirstChild("Wins", true)
			local amount = wins and wins:FindFirstChild("Amount", true)
			if amount and amount:IsA("TextLabel") then
				local value = member:GetAttribute("Wins")
				amount.Text = tostring(if type(value) == "number" then value else 0)
			end
			local avatar = row:FindFirstChild("Avatar", true)
			if avatar and avatar:IsA("ImageLabel") then
				loadThumbnail(member.UserId, avatar)
			end
			row.Parent = list
		end
		sectionFrame.Parent = container
	end
end

local function queueRender()
	if renderQueued then
		return
	end
	renderQueued = true
	task.defer(render)
end

local function watchPlayer(other: Player)
	for _, attribute in { "Role", "Status", "Team", "Wins", "VIP" } do
		other:GetAttributeChangedSignal(attribute):Connect(queueRender)
	end
	other:GetPropertyChangedSignal("DisplayName"):Connect(queueRender)
	queueRender()
end

for _, other in Players:GetPlayers() do
	watchPlayer(other)
end
Players.PlayerAdded:Connect(watchPlayer)
Players.PlayerRemoving:Connect(function()
	task.defer(queueRender)
end)

-- Se rellena cuando llega el GUI desde StarterGui (y otra vez si tiene ResetOnSpawn = true)
playerGui.ChildAdded:Connect(function(child: Instance)
	if child.Name == GUI_NAME and child ~= (gui :: Instance?) then
		queueRender()
	end
end)

UserInputService.InputBegan:Connect(function(input, gameProcessed)
	if not gameProcessed and input.KeyCode == Enum.KeyCode.Tab then
		visible = not visible
		queueRender()
	end
end)
