--!strict
--[[
	AnnouncementClient
	Tipo: LocalScript
	Ruta: StarterPlayer > StarterPlayerScripts > Client > AnnouncementClient

	Anuncios globales (LiveOpsService, comando "globalannounce"): llegan por AnnounceRemote
	{ Text, From, Seconds } y se enseñan en el banner StarterGui > AnnouncementGui > Banner
	(baja desde arriba, la barra Progress se vacía mientras dura y vuelve a subir). Si llegan
	varios seguidos, se enseñan en cola, uno detrás de otro. También salen en el chat.

	GUI: Banner > Title · From · Message · Progress > Fill
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TextChatService = game:GetService("TextChatService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local SfxController = require(Shared:WaitForChild("Controllers"):WaitForChild("SfxController"))
local remote = Shared:WaitForChild("Remotes"):WaitForChild("AnnounceRemote") :: RemoteEvent

local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")
local gui = playerGui:WaitForChild("AnnouncementGui", 30)
if not gui then
	warn("[AnnouncementClient] Falta StarterGui > AnnouncementGui.")
	return
end

local SLIDE_TIME = 0.45
local banner = gui:WaitForChild("Banner") :: GuiObject
local message = banner:WaitForChild("Message") :: TextLabel
local from = banner:WaitForChild("From") :: TextLabel
local fill = banner:WaitForChild("Progress"):WaitForChild("Fill") :: GuiObject

-- Posición en pantalla (la del editor) y la de fuera, por arriba
local shownPosition = banner.Position
local hiddenPosition = UDim2.new(shownPosition.X.Scale, shownPosition.X.Offset, -0.3, 0)
banner.Position = hiddenPosition
banner.Visible = false

type Announcement = { Text: string, From: string, Seconds: number }
local queue: { Announcement } = {}
local showing = false

local function toChat(item: Announcement)
	pcall(function()
		local channels = TextChatService:FindFirstChild("TextChannels")
		local system = channels and channels:FindFirstChild("RBXSystem")
		if system and system:IsA("TextChannel") then
			system:DisplaySystemMessage(('<font color="rgb(255,214,64)">[Announcement] %s: %s</font>'):format(item.From, item.Text))
		end
	end)
end

local function showNext()
	if showing then
		return
	end
	local item = table.remove(queue, 1)
	if not item then
		return
	end
	showing = true
	message.Text = item.Text
	from.Text = "by " .. item.From
	fill.Size = UDim2.fromScale(1, 1)
	banner.Position = hiddenPosition
	banner.Visible = true
	SfxController.Play("UIReady", { Group = "Ui" })
	TweenService:Create(banner, TweenInfo.new(SLIDE_TIME, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Position = shownPosition }):Play()
	TweenService:Create(fill, TweenInfo.new(item.Seconds, Enum.EasingStyle.Linear), { Size = UDim2.fromScale(0, 1) }):Play()
	task.delay(item.Seconds, function()
		local out = TweenService:Create(banner, TweenInfo.new(SLIDE_TIME, Enum.EasingStyle.Back, Enum.EasingDirection.In), { Position = hiddenPosition })
		out.Completed:Once(function()
			banner.Visible = false
			showing = false
			showNext()
		end)
		out:Play()
	end)
end

remote.OnClientEvent:Connect(function(payload: any)
	if type(payload) ~= "table" or type(payload.Text) ~= "string" then
		return
	end
	local item: Announcement = {
		Text = payload.Text,
		From = if type(payload.From) == "string" then payload.From else "SEE OR DIE",
		Seconds = if type(payload.Seconds) == "number" then payload.Seconds else 8,
	}
	toChat(item)
	table.insert(queue, item)
	showNext()
end)
