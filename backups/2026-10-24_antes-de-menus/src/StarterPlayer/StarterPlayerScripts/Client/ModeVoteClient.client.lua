--!strict
--[[
	ModeVoteClient
	Tipo: LocalScript
	Ruta: StarterPlayer > StarterPlayerScripts > Client > ModeVoteClient

	Votación del modo de juego: tras votar el mapa sale un panel con 3 modos al azar
	(ModeVoteService). Clic en una tarjeta para votar (puedes cambiar el voto). El voto
	de un VIP vale doble. Al terminar se marca el ganador.

	GUI en StarterGui > ModeVoteGui (editable en Studio):
	  Panel
	    Title · Timer · Hint
	    Options (las tarjetas se crean aquí)
	  Templates > ModeCard (Icon, Name, Description, Votes, Selected, Winner)
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Modules = Shared:WaitForChild("Modules")
local Controllers = Shared:WaitForChild("Controllers")
local ModesConfig = require(Modules:WaitForChild("ModesConfig"))
local AssetIds = require(Modules:WaitForChild("AssetIds"))
local SfxController = require(Controllers:WaitForChild("SfxController"))
local UiVfxController = require(Controllers:WaitForChild("UiVfxController"))
local RoundRemote = Shared:WaitForChild("Remotes"):WaitForChild("RoundRemote") :: RemoteEvent

local player = Players.LocalPlayer
local gui = player:WaitForChild("PlayerGui"):WaitForChild("ModeVoteGui", 30)
if not gui then
	warn("[ModeVoteClient] Falta StarterGui > ModeVoteGui.")
	return
end

local panel = gui:WaitForChild("Panel") :: GuiObject
local options = panel:WaitForChild("Options")
local timer = panel:FindFirstChild("Timer", true)
local hint = panel:FindFirstChild("Hint", true)
local template = gui:WaitForChild("Templates"):WaitForChild("ModeCard") :: GuiObject
template.Visible = false
panel.Visible = false

local cards: { [string]: GuiObject } = {}
local myVote: string? = nil
local endsAt = 0
local current: { string } = {}

local function text(parent: Instance?, name: string): TextLabel?
	local found = parent and parent:FindFirstChild(name, true)
	return if found and found:IsA("TextLabel") then found else nil
end

local function canVote(): boolean
	return player:GetAttribute("Status") ~= "noplay"
end

local function build(list: { string })
	for _, card in cards do
		card:Destroy()
	end
	table.clear(cards)
	myVote = nil
	current = list
	for index, modeId in list do
		local info = ModesConfig.Get(modeId)
		if not info then
			continue
		end
		local card = template:Clone()
		card.Name = modeId
		card.LayoutOrder = index
		card.Visible = true
		local icon = card:FindFirstChild("Icon", true)
		if icon and icon:IsA("ImageLabel") then
			icon.Image = AssetIds.Images[info.Icon] or ""
		end
		local name = text(card, "Name")
		if name then
			name.Text = string.upper(info.Name)
			name.TextColor3 = info.Color
		end
		local description = text(card, "Description")
		if description then
			description.Text = info.Description
		end
		for _, flag in { "Selected", "Winner" } do
			local item = card:FindFirstChild(flag)
			if item and item:IsA("GuiObject") then
				item.Visible = false
			end
		end
		if card:IsA("GuiButton") then
			UiVfxController.BindButton(card, { Hover = true, Sound = false })
			card.Activated:Connect(function()
				if not canVote() then
					SfxController.Play("UIDenied", { Group = "Ui" })
					return
				end
				myVote = modeId
				RoundRemote:FireServer("Vote", modeId)
				SfxController.Play("UIEquip", { Group = "Ui" })
				UiVfxController.Burst("PurchaseSuccess", card, { Scale = 26 })
				for id, other in cards do
					local selected = other:FindFirstChild("Selected")
					if selected and selected:IsA("GuiObject") then
						selected.Visible = id == myVote
					end
				end
			end)
		end
		card.Parent = options
		cards[modeId] = card
	end
	if hint and hint:IsA("TextLabel") then
		hint.Text = if canVote() then "Elige un modo (el voto VIP vale doble)" else "No estás jugando: no puedes votar"
	end
end

local function updateVotes(votes: { [string]: number })
	for modeId, card in cards do
		local label = text(card, "Votes")
		if label then
			local count = votes[modeId] or 0
			label.Text = ("%d %s"):format(count, if count == 1 then "voto" else "votos")
		end
	end
end

RoundRemote.OnClientEvent:Connect(function(kind: string, payload: any)
	if kind == "ModeVote" and type(payload) == "table" then
		local list = payload.Options or {}
		local same = #list == #current
		for index, id in list do
			if current[index] ~= id then
				same = false
			end
		end
		if not same or not panel.Visible then
			build(list)
			UiVfxController.OpenPanel(panel)
			SfxController.Play("MapVote", { Group = "Ui" })
		end
		endsAt = payload.EndsAt or 0
		updateVotes(payload.Votes or {})
	elseif kind == "ModeVoteEnd" then
		local winner = payload
		local card = if type(winner) == "string" then cards[winner] else nil
		if card then
			local mark = card:FindFirstChild("Winner")
			if mark and mark:IsA("GuiObject") then
				mark.Visible = true
			end
			UiVfxController.Burst("RewardReveal", card, { Scale = 34 })
			UiVfxController.Pop(card, 0.2)
			SfxController.Play("UIRound", { Group = "Ui" })
		end
		task.delay(1.6, function()
			if panel.Visible then
				UiVfxController.ClosePanel(panel)
			end
		end)
	end
end)

RunService.Heartbeat:Connect(function()
	if panel.Visible and timer and timer:IsA("TextLabel") then
		timer.Text = tostring(math.max(0, math.ceil(endsAt - workspace:GetServerTimeNow())))
	end
end)

-- Si entra a mitad de la votación, la pide
RoundRemote:FireServer("RequestVote")
