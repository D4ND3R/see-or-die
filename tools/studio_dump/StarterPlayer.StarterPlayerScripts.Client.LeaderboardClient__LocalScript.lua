--!strict
--[[
	LeaderboardClient
	Tipo: LocalScript
	Ruta: StarterPlayer > StarterPlayerScripts > Client > LeaderboardClient

	Panel LEADERBOARDS (mosaico STATS del MENÚ): las tablas globales de todos los
	servidores (GlobalStatsService, Settings > LeaderboardsConfig). Una pestaña por tabla;
	cada fila con el puesto (oro, plata y bronce para los tres primeros), la cara del
	jugador, su nombre y su valor. Tu fila sale resaltada y abajo ves tu propio valor.

	GUI en StarterGui > LeaderboardGui (editable en Studio):
	  Panel
	    Title · Back · Close · Tabs (un botón por tabla: atributo BoardId) · ListBack · List
	    Footer > Status · Mine (Icon, Text)
	  Templates > Row (Rank, Avatar, Name, Value, Highlight)
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SettingsFolder = ReplicatedStorage:WaitForChild("Settings")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Modules = Shared:WaitForChild("Modules")
local Controllers = Shared:WaitForChild("Controllers")
local LeaderboardsConfig = require(SettingsFolder:WaitForChild("LeaderboardsConfig")) :: any
local AssetIds = require(Modules:WaitForChild("AssetIds"))
local DataController = require(Controllers:WaitForChild("DataController"))
local PanelController = require(Controllers:WaitForChild("PanelController"))
local SfxController = require(Controllers:WaitForChild("SfxController"))
local UiVfxController = require(Controllers:WaitForChild("UiVfxController"))
local StatsRemote = Shared:WaitForChild("Remotes"):WaitForChild("StatsRemote") :: RemoteFunction

local player = Players.LocalPlayer
local gui = player:WaitForChild("PlayerGui"):WaitForChild("LeaderboardGui", 30)
if not gui then
	warn("[LeaderboardClient] Falta StarterGui > LeaderboardGui.")
	return
end

local CACHE_TIME = 30
local MEDALS = {
	Color3.fromRGB(255, 205, 50),
	Color3.fromRGB(205, 215, 235),
	Color3.fromRGB(230, 150, 90),
}

local panel = gui:WaitForChild("Panel") :: GuiObject
local list = panel:WaitForChild("List")
local tabs = panel:FindFirstChild("Tabs")
local footer = panel:FindFirstChild("Footer")
local rowTemplate = gui:WaitForChild("Templates"):WaitForChild("Row") :: GuiObject
rowTemplate.Visible = false

local current = (LeaderboardsConfig.Boards[1] or {}).Id or "Wins"
local data: { [string]: any }? = nil
local fetchedAt = -math.huge
local fetching = false

local function text(parent: Instance?, name: string): TextLabel?
	local found = parent and parent:FindFirstChild(name, true)
	return if found and found:IsA("TextLabel") then found else nil
end

local function boardInfo(id: string): any
	for _, board in LeaderboardsConfig.Boards do
		if board.Id == id then
			return board
		end
	end
	return nil
end

local function formatNumber(value: number): string
	local textValue = tostring(math.floor(value))
	local result = textValue:reverse():gsub("(%d%d%d)", "%1,"):reverse()
	return (result:gsub("^,", ""))
end

local function myValue(path: string): number
	local value: any = DataController.Get()
	for key in string.gmatch(path, "[^%.]+") do
		if type(value) ~= "table" then
			return 0
		end
		value = value[key]
	end
	return if type(value) == "number" then value else 0
end

local function clearRows()
	for _, child in list:GetChildren() do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end
end

local function render()
	local board = boardInfo(current)
	clearRows()
	if tabs then
		for _, tab in tabs:GetChildren() do
			if tab:IsA("GuiButton") then
				PanelController.SetTabSelected(tab, tab:GetAttribute("BoardId") == current)
			end
		end
	end
	local entries = if data and data.Boards then data.Boards[current] else nil
	local status = text(footer, "Status")
	if status then
		if fetching and not data then
			status.Text = "Loading…"
		elseif not entries or #entries == 0 then
			status.Text = "No data yet: play some rounds!"
		else
			local minutes = math.max(0, math.floor((os.time() - (data :: any).UpdatedAt) / 60))
			status.Text = if minutes < 1 then "Updated just now" else ("Updated %d min ago"):format(minutes)
		end
	end
	local mine = footer and footer:FindFirstChild("Mine")
	if mine and board then
		local mineText = text(mine, "Text")
		if mineText then
			mineText.Text = ("YOUR %s: %s"):format(board.Title, formatNumber(myValue(board.Stat)))
		end
		local icon = mine:FindFirstChild("Icon")
		if icon and icon:IsA("ImageLabel") then
			icon.Image = AssetIds.Images[board.Icon] or ""
		end
	end
	for _, entry in entries or {} do
		local row = rowTemplate:Clone()
		row.Name = "Row" .. entry.Rank
		row.LayoutOrder = entry.Rank
		row.Visible = true
		local rank = text(row, "Rank")
		if rank then
			rank.Text = "#" .. entry.Rank
			rank.TextColor3 = MEDALS[entry.Rank] or Color3.new(1, 1, 1)
		end
		local avatar = row:FindFirstChild("Avatar", true)
		if avatar and avatar:IsA("ImageLabel") then
			avatar.Image = ("rbxthumb://type=AvatarHeadShot&id=%d&w=48&h=48"):format(entry.UserId)
		end
		local name = text(row, "Name")
		if name then
			name.Text = entry.Name
		end
		local value = text(row, "Value")
		if value then
			value.Text = formatNumber(entry.Value)
			if board then
				value.TextColor3 = board.Color
			end
		end
		local highlight = row:FindFirstChild("Highlight", true)
		if highlight and highlight:IsA("GuiObject") then
			highlight.Visible = entry.UserId == player.UserId
		end
		row.Parent = list
	end
	UiVfxController.Stagger(list, 0.02)
end

local function fetch()
	if fetching or os.clock() - fetchedAt < CACHE_TIME then
		return
	end
	fetching = true
	local ok, result = pcall(function()
		return StatsRemote:InvokeServer("Leaderboards")
	end)
	fetching = false
	if ok and type(result) == "table" then
		data = result
		fetchedAt = os.clock()
	end
end

PanelController.Register("Leaderboards", panel, function()
	render()
	task.spawn(function()
		fetch()
		if PanelController.IsOpen("Leaderboards") then
			render()
		end
	end)
end)

if tabs then
	for _, tab in tabs:GetChildren() do
		local boardId = tab:GetAttribute("BoardId")
		if tab:IsA("GuiButton") and type(boardId) == "string" then
			UiVfxController.BindButton(tab, { Sound = false })
			tab.Activated:Connect(function()
				if current == boardId then
					return
				end
				current = boardId
				SfxController.Play("UITab", { Group = "Ui" })
				render()
			end)
		end
	end
end
local closeButton = panel:FindFirstChild("Close")
if closeButton and closeButton:IsA("GuiButton") then
	UiVfxController.BindButton(closeButton, { Sound = false })
	closeButton.Activated:Connect(function()
		PanelController.Close("Leaderboards")
	end)
end
