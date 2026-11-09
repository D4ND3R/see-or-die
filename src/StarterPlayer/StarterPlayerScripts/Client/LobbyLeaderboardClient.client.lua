--!strict
--[[
	LobbyLeaderboardClient
	Tipo: LocalScript
	Ruta: StarterPlayer > StarterPlayerScripts > Client > LobbyLeaderboardClient

	Tableros de clasificaciones del lobby (Workspace > Leaderboards > Board_<Id>, montados
	con tools/ui/build_leaderboard.luau): cada uno enseña la tabla global de su atributo
	BoardId (Settings > LeaderboardsConfig, StatsRemote "Leaderboards"), la misma que el
	panel LEADERBOARDS.

	GUI en Board_<Id> > Screen > SurfaceGui (editable en Studio):
	  Card > Header (Icon, Title) · List · Empty · Footer
	  Templates > Row (Rank, Avatar, PlayerName, Value)
	Board > Banner > SurfaceGui > Title
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local LeaderboardsConfig = require(ReplicatedStorage:WaitForChild("Settings"):WaitForChild("LeaderboardsConfig")) :: any
local AssetIds = require(Shared:WaitForChild("Modules"):WaitForChild("AssetIds"))
local StatsRemote = Shared:WaitForChild("Remotes"):WaitForChild("StatsRemote") :: RemoteFunction

local player = Players.LocalPlayer

local FETCH_TIME = 60 -- s entre peticiones al servidor
local ROWS = 10
local MEDALS = {
	Color3.fromRGB(255, 205, 50),
	Color3.fromRGB(205, 215, 235),
	Color3.fromRGB(230, 150, 90),
}

local folder = workspace:WaitForChild("Leaderboards", 30)
if not folder or not LeaderboardsConfig.Enabled then
	return
end

local data: any = nil

local function boardInfo(id: unknown): any
	for _, info in LeaderboardsConfig.Boards do
		if info.Id == id then
			return info
		end
	end
	return nil
end

local function formatNumber(value: number): string
	local textValue = tostring(math.floor(value))
	local result = textValue:reverse():gsub("(%d%d%d)", "%1,"):reverse()
	return (result:gsub("^,", ""))
end

local function render(board: Instance)
	local screen = board:FindFirstChild("Screen")
	local gui = screen and screen:FindFirstChild("SurfaceGui")
	local card = gui and gui:FindFirstChild("Card")
	local template = gui and gui:FindFirstChild("Templates") and gui.Templates:FindFirstChild("Row")
	if not card or not template then
		return
	end
	local info = boardInfo(board:GetAttribute("BoardId"))
	if not info then
		return
	end
	local header = card:FindFirstChild("Header") :: Frame?
	if header then
		header.BackgroundColor3 = info.Color
		local title = header:FindFirstChild("Title") :: TextLabel?
		if title then
			title.Text = info.Title
		end
		local icon = header:FindFirstChild("Icon") :: ImageLabel?
		if icon then
			icon.Image = AssetIds.Images[info.Icon] or ""
		end
	end
	-- Color del cartel de arriba
	local accent = board:FindFirstChild("Stand") and board.Stand:FindFirstChild("Board_Accent") :: BasePart?
	if accent then
		accent.Color = info.Color:Lerp(Color3.new(0, 0, 0), 0.15)
	end
	-- Filas
	local list = card:FindFirstChild("List")
	if not list then
		return
	end
	for _, child in list:GetChildren() do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end
	local entries = data and data.Boards and data.Boards[info.Id] or {}
	local empty = card:FindFirstChild("Empty") :: TextLabel?
	if empty then
		empty.Visible = #entries == 0
		empty.Text = if data then "No players yet" else "Loading..."
	end
	for i = 1, math.min(ROWS, #entries) do
		local entry = entries[i]
		local row = template:Clone() :: Frame
		row.LayoutOrder = i
		row.Visible = true
		local rank = row:FindFirstChild("Rank") :: TextLabel?
		if rank then
			rank.Text = tostring(entry.Rank or i)
			rank.TextColor3 = MEDALS[i] or Color3.new(1, 1, 1)
		end
		local avatar = row:FindFirstChild("Avatar") :: ImageLabel?
		if avatar then
			avatar.Image = ("rbxthumb://type=AvatarHeadShot&id=%d&w=48&h=48"):format(entry.UserId)
		end
		local name = row:FindFirstChild("PlayerName") :: TextLabel?
		if name then
			name.Text = tostring(entry.Name)
		end
		local value = row:FindFirstChild("Value") :: TextLabel?
		if value then
			value.Text = formatNumber(entry.Value or 0)
			value.TextColor3 = info.Color
		end
		if entry.UserId == player.UserId then
			row.BackgroundColor3 = Color3.fromRGB(60, 52, 120)
		end
		row.Parent = list
	end
end

local function renderAll()
	for _, board in folder:GetChildren() do
		render(board)
	end
end

local function fetch()
	local ok, result = pcall(function()
		return StatsRemote:InvokeServer("Leaderboards")
	end)
	if ok and type(result) == "table" then
		data = result
	end
end

folder.ChildAdded:Connect(function(board)
	task.defer(render, board)
end)

task.spawn(function()
	renderAll()
	while true do
		fetch()
		renderAll()
		task.wait(FETCH_TIME)
	end
end)
