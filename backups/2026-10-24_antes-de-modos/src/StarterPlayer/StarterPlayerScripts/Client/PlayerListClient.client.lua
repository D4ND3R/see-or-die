--!strict
--[[
	PlayerListClient
	Tipo: LocalScript
	Ruta: StarterPlayer > StarterPlayerScripts > Client > PlayerListClient

	Sustituye la lista de jugadores de Roblox (esquina superior derecha) por una lista
	propia agrupada por equipos: Ciego, Supervivientes, Espectadores, Lobby y No juegan.
	Los equipos salen de los atributos "Role" y "Status" que el servidor pone en cada
	jugador (PlayerManager). Tab la muestra u oculta.

	El diseño está en StarterGui > PlayerListGui (editable en Studio):

	  PlayerListGui
	    Container              (Frame/ScrollingFrame con un UIListLayout: aquí van las secciones)
	    Templates              (Folder; sus plantillas están ocultas)
	      Section              (Frame)
	        Header             (Frame)
	          Icon             (ImageLabel, opcional)  icono del equipo
	          Title            (TextLabel)  nombre del equipo; su TextColor3 se cambia al color del equipo
	          Count            (TextLabel, opcional)  número de jugadores
	        List               (Frame con un UIListLayout: aquí van las filas)
	      PlayerRow            (Frame)
	        PlayerName         (TextLabel)
	        Avatar             (ImageLabel, opcional)  foto de la cabeza
	        Tag                (TextLabel, opcional)  "Tú" en tu propia fila

	Puedes cambiar colores, tamaños y posiciones; el script solo rellena textos e iconos.
]]

local Players = game:GetService("Players")
local StarterGui = game:GetService("StarterGui")
local UserInputService = game:GetService("UserInputService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local AssetIds = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Modules"):WaitForChild("AssetIds"))

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local GUI_NAME = "PlayerListGui"

type Section = {
	Id: string,
	Title: string,
	Color: Color3,
	Icon: string, -- clave de AssetIds.Images
	Matches: (role: string, status: string) -> boolean,
}

local SECTIONS: { Section } = {
	{
		Id = "blind",
		Title = "Ciego",
		Color = Color3.fromRGB(255, 95, 95),
		Icon = "IconBlindfold",
		Matches = function(role, status)
			return status == "game" and role == "blind"
		end,
	},
	{
		Id = "survivor",
		Title = "Supervivientes",
		Color = Color3.fromRGB(110, 220, 140),
		Icon = "IconSurvivorShoe",
		Matches = function(role, status)
			return status == "game" and role == "survivor"
		end,
	},
	{
		Id = "spectator",
		Title = "Espectadores",
		Color = Color3.fromRGB(180, 180, 190),
		Icon = "IconCamera",
		Matches = function(_role, status)
			return status == "spectator"
		end,
	},
	{
		Id = "lobby",
		Title = "Lobby",
		Color = Color3.fromRGB(120, 180, 255),
		Icon = "IconHouse",
		Matches = function(_role, status)
			return status == "lobby"
		end,
	},
	{
		Id = "noplay",
		Title = "No juegan",
		Color = Color3.fromRGB(130, 130, 140),
		Icon = "IconNoPlay",
		Matches = function(_role, status)
			return status == "noplay"
		end,
	},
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
	local role = other:GetAttribute("Role")
	local status = other:GetAttribute("Status")
	local roleText = if type(role) == "string" then role else "na"
	local statusText = if type(status) == "string" then status else "lobby"
	for _, section in SECTIONS do
		if section.Matches(roleText, statusText) then
			return section
		end
	end
	return SECTIONS[4] -- Lobby por defecto
end

local function render()
	renderQueued = false
	local currentGui = getGui()
	if not currentGui then
		return -- llega desde StarterGui al aparecer el personaje (ChildAdded vuelve a pedir el render)
	end
	gui = currentGui
	local container = currentGui:FindFirstChild("Container")
	local templates = currentGui:FindFirstChild("Templates")
	local sectionTemplate = templates and templates:FindFirstChild("Section")
	local rowTemplate = templates and templates:FindFirstChild("PlayerRow")
	if not container or not sectionTemplate or not rowTemplate then
		warn("[PlayerList] PlayerListGui necesita Container y Templates > Section / PlayerRow.")
		return
	end
	-- Las plantillas no se muestran (las carpetas dentro de un ScreenGui también se dibujan)
	if sectionTemplate:IsA("GuiObject") then
		sectionTemplate.Visible = false
	end
	if rowTemplate:IsA("GuiObject") then
		rowTemplate.Visible = false
	end
	if container:IsA("GuiObject") then
		container.Visible = visible
	end

	-- Se reconstruye entera: con pocas decenas de jugadores es instantáneo
	for _, child in container:GetChildren() do
		if child:GetAttribute("PlayerListGenerated") == true then
			child:Destroy()
		end
	end

	local grouped: { [string]: { Player } } = {}
	for _, other in Players:GetPlayers() do
		local section = sectionFor(other)
		grouped[section.Id] = grouped[section.Id] or {}
		table.insert(grouped[section.Id], other)
	end

	for order, section in SECTIONS do
		local members = grouped[section.Id]
		if not members or #members == 0 then
			continue
		end
		table.sort(members, function(a, b)
			return a.DisplayName:lower() < b.DisplayName:lower()
		end)
		local sectionFrame = sectionTemplate:Clone()
		sectionFrame:SetAttribute("PlayerListGenerated", true)
		if sectionFrame:IsA("GuiObject") then
			sectionFrame.LayoutOrder = order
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
			local nameLabel = row:FindFirstChild("PlayerName", true)
			if nameLabel and nameLabel:IsA("TextLabel") then
				nameLabel.Text = member.DisplayName
				if member == player then
					nameLabel.Font = Enum.Font.GothamBold
				end
			end
			local tag = row:FindFirstChild("Tag", true)
			if tag and tag:IsA("TextLabel") then
				tag.Text = if member == player then "Tú" else ""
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
	other:GetAttributeChangedSignal("Role"):Connect(queueRender)
	other:GetAttributeChangedSignal("Status"):Connect(queueRender)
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
