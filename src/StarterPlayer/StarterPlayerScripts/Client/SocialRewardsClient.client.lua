--!strict
--[[
	SocialRewardsClient
	Tipo: LocalScript
	Ruta: StarterPlayer > StarterPlayerScripts > Client > SocialRewardsClient

	Recompensas de grupo e invitaciones a amigos (RewardsConfig.Group / Invites):
	  · Workspace > RewardBooths: un modelo por panel (atributo OpensPanel). Al pisar su
	    anillo (parte "Trigger") se abre el panel; para volver a abrirlo hay que salir del
	    anillo y volver a entrar.
	  · GroupRewardsGui: nombre del grupo, premio y CLAIM (RewardService comprueba que
	    estás en el grupo; una vez por cuenta).
	  · InviteGui: premio por amigo, amigos que ya entraron, metas (3, 5, 10...) e INVITE
	    (ventana de invitación de Roblox; el amigo cuenta cuando entra por ella o
	    siguiéndote, una vez por amigo).
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SocialService = game:GetService("SocialService")
local GroupService = game:GetService("GroupService")
local TweenService = game:GetService("TweenService")
local SettingsFolder = ReplicatedStorage:WaitForChild("Settings")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Controllers = Shared:WaitForChild("Controllers")
local RewardsConfig = require(SettingsFolder:WaitForChild("RewardsConfig"))
local ShopConfig = require(SettingsFolder:WaitForChild("ShopConfig"))
local DataController = require(Controllers:WaitForChild("DataController"))
local PanelController = require(Controllers:WaitForChild("PanelController"))
local SfxController = require(Controllers:WaitForChild("SfxController"))
local UiVfxController = require(Controllers:WaitForChild("UiVfxController"))
local RewardsRemote = Shared:WaitForChild("Remotes"):WaitForChild("RewardsRemote") :: RemoteFunction

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

local LEAVE_MARGIN = 2 -- studs fuera del anillo para poder volver a abrirlo
local spinNames: { [string]: string } = {}
for key, spin in ShopConfig.Spins do
	spinNames[key] = spin.Name
end

local function text(parent: Instance?, name: string): TextLabel?
	local found = parent and parent:FindFirstChild(name, true)
	return if found and found:IsA("TextLabel") then found else nil
end

local function bindClose(name: string, panel: GuiObject)
	local closeButton = panel:FindFirstChild("Close")
	if closeButton and closeButton:IsA("GuiButton") then
		UiVfxController.BindButton(closeButton, { Sound = false })
		closeButton.Activated:Connect(function()
			PanelController.Close(name)
		end)
	end
end

local function denied(at: GuiObject, message: string?)
	SfxController.Play("UIDenied", { Group = "Ui" })
	UiVfxController.Shake(at)
	if message then
		DataController.Notify("Toast", { Text = message, Icon = "IconWarning" })
	end
end

--------------------------------------------------------------------------------
-- Grupo
--------------------------------------------------------------------------------
local groupGui = playerGui:WaitForChild("GroupRewardsGui", 30)
local groupPanel = groupGui and groupGui:FindFirstChild("Panel")
local groupName: string? = nil

local function renderGroup()
	if not groupPanel then
		return
	end
	local claimed = DataController.Get().Rewards and DataController.Get().Rewards.Group == true
	local reward = text(groupPanel, "Reward")
	if reward then
		reward.Text = RewardsConfig.Describe(RewardsConfig.Group.Reward, spinNames)
	end
	local nameLabel = text(groupPanel, "GroupName")
	if nameLabel then
		nameLabel.Text = if groupName then string.upper(groupName) else "OUR GROUP"
	end
	local status = text(groupPanel, "Status")
	if status then
		status.Text = if claimed then "Already claimed. Thanks for joining!" else ""
	end
	local claim = groupPanel:FindFirstChild("Claim")
	if claim and claim:IsA("GuiObject") then
		claim.Visible = not claimed
	end
end

if groupPanel and groupPanel:IsA("GuiObject") then
	PanelController.Register("GroupRewards", groupPanel, renderGroup)
	PanelController.LobbyOnly("GroupRewards")
	bindClose("GroupRewards", groupPanel)
	task.spawn(function()
		local ok, info = pcall(function()
			return GroupService:GetGroupInfoAsync(RewardsConfig.Group.GroupId)
		end)
		if ok and type(info) == "table" and type(info.Name) == "string" then
			groupName = info.Name
			renderGroup()
		end
	end)
	local claim = groupPanel:FindFirstChild("Claim")
	local busy = false
	if claim and claim:IsA("GuiButton") then
		UiVfxController.BindButton(claim, { Sound = false })
		claim.Activated:Connect(function()
			if busy then
				return
			end
			busy = true
			local ok, success, message = pcall(function()
				return RewardsRemote:InvokeServer("ClaimGroup")
			end)
			busy = false
			if ok and success then
				SfxController.Play("Purchase", { Group = "Ui" })
				UiVfxController.Burst("PurchaseSuccess", claim, { Scale = 28 })
			else
				denied(claim, if ok and type(message) == "string" then message else "Couldn't check the group, try again")
			end
			renderGroup()
		end)
	end
end

--------------------------------------------------------------------------------
-- Invitaciones
--------------------------------------------------------------------------------
local inviteGui = playerGui:WaitForChild("InviteGui", 30)
local invitePanel = inviteGui and inviteGui:FindFirstChild("Panel")
local milestoneTemplate = inviteGui and inviteGui:FindFirstChild("Milestone", true)
local milestoneCards: { [number]: GuiObject } = {}

local function buildMilestones()
	if not invitePanel or not milestoneTemplate or not milestoneTemplate:IsA("GuiObject") or next(milestoneCards) then
		return
	end
	local holder = invitePanel:FindFirstChild("Milestones")
	local goals: { number } = {}
	for goal in RewardsConfig.Invites.Milestones do
		table.insert(goals, goal)
	end
	table.sort(goals)
	for order, goal in goals do
		local card = milestoneTemplate:Clone()
		card.Visible = true
		card.LayoutOrder = order
		local goalLabel = text(card, "Goal")
		if goalLabel then
			goalLabel.Text = ("%d FRIENDS"):format(goal)
		end
		local rewardLabel = text(card, "Reward")
		if rewardLabel then
			rewardLabel.Text = RewardsConfig.Describe(RewardsConfig.Invites.Milestones[goal], spinNames)
		end
		card.Parent = holder
		milestoneCards[goal] = card
	end
end

local function renderInvite()
	if not invitePanel then
		return
	end
	buildMilestones()
	local rewards = DataController.Get().Rewards
	local count = rewards and rewards.Invites and rewards.Invites.Count or 0
	local reward = text(invitePanel, "Reward")
	if reward then
		reward.Text = ("%s for every friend who joins!"):format(RewardsConfig.Describe(RewardsConfig.Invites.PerFriend, spinNames))
	end
	local countLabel = text(invitePanel, "Count")
	if countLabel then
		countLabel.Text = ("Friends joined: %d"):format(count)
	end
	for goal, card in milestoneCards do
		local check = card:FindFirstChild("Check")
		if check and check:IsA("GuiObject") then
			check.Visible = count >= goal
		end
	end
end

if invitePanel and invitePanel:IsA("GuiObject") then
	PanelController.Register("Invite", invitePanel, function()
		local status = text(invitePanel, "Status")
		if status then
			status.Text = "They must be your Roblox friends"
		end
		renderInvite()
	end)
	PanelController.LobbyOnly("Invite")
	bindClose("Invite", invitePanel)
	local inviteButton = invitePanel:FindFirstChild("Invite")
	if inviteButton and inviteButton:IsA("GuiButton") then
		UiVfxController.BindButton(inviteButton)
		inviteButton.Activated:Connect(function()
			local okCan, canInvite = pcall(function()
				return SocialService:CanSendGameInviteAsync(player)
			end)
			if not okCan or not canInvite then
				denied(inviteButton, if RunService:IsStudio() then "Invites only work in the published game" else "You can't send invites right now")
				return
			end
			local options = Instance.new("ExperienceInviteOptions")
			options.PromptMessage = RewardsConfig.Invites.PromptText
			options.LaunchData = "invite:" .. player.UserId
			local ok, err = pcall(function()
				SocialService:PromptGameInvite(player, options)
			end)
			if not ok then
				denied(inviteButton, "Couldn't open the invite window")
				warn("[SocialRewardsClient] " .. tostring(err))
			end
		end)
	end
end

DataController.Changed:Connect(function()
	if PanelController.IsOpen("GroupRewards") then
		renderGroup()
	elseif PanelController.IsOpen("Invite") then
		renderInvite()
	end
end)

--------------------------------------------------------------------------------
-- Modelos del lobby: pisar el anillo abre el panel
--------------------------------------------------------------------------------
type Booth = { Model: Model, Trigger: BasePart, Panel: string, Inside: boolean }
local booths: { Booth } = {}

local function canOpen(): boolean
	local status = player:GetAttribute("Status")
	return player:GetAttribute("InMenu") == false and (status == "lobby" or status == "noplay" or status == "spectator")
end

local function watchBooth(model: Instance)
	local panelName = model:GetAttribute("OpensPanel")
	local trigger = model:FindFirstChild("Trigger")
	if not model:IsA("Model") or type(panelName) ~= "string" or not trigger or not trigger:IsA("BasePart") then
		return
	end
	local booth: Booth = { Model = model, Trigger = trigger, Panel = panelName, Inside = false }
	table.insert(booths, booth)
	trigger.Touched:Connect(function(hit: BasePart)
		local character = player.Character
		if booth.Inside or not character or not hit:IsDescendantOf(character) or not canOpen() then
			return
		end
		booth.Inside = true
		if not PanelController.IsOpen(panelName) then
			SfxController.Play("UIPress", { Group = "Ui" })
			PanelController.Open(panelName)
		end
	end)
	-- El icono flota arriba y abajo
	local float = trigger:FindFirstChild("Float")
	if float and float:IsA("BillboardGui") then
		local base = float.StudsOffset
		TweenService:Create(float, TweenInfo.new(1.4, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true), {
			StudsOffset = base + Vector3.new(0, 0.8, 0),
		}):Play()
	end
end

local boothFolder = workspace:WaitForChild("RewardBooths", 20)
if boothFolder then
	for _, model in boothFolder:GetChildren() do
		watchBooth(model)
	end
	boothFolder.ChildAdded:Connect(watchBooth)
end

-- Al salir del anillo se puede volver a abrir
RunService.Heartbeat:Connect(function()
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not root or not root:IsA("BasePart") then
		return
	end
	for _, booth in booths do
		if booth.Inside then
			local offset = root.Position - booth.Trigger.Position
			local radius = booth.Trigger.Size.Y / 2 + LEAVE_MARGIN
			if Vector2.new(offset.X, offset.Z).Magnitude > radius then
				booth.Inside = false
			end
		end
	end
end)
