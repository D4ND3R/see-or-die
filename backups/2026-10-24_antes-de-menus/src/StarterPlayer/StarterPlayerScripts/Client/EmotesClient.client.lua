--!strict
--[[
	EmotesClient
	Tipo: LocalScript
	Ruta: StarterPlayer > StarterPlayerScripts > Client > EmotesClient

	Emotes (EmotesConfig):
	  · Sección "Emotes" del menú (solo en el lobby): ves los emotes que tienes y los
	    colocas en tu rueda (elige un emote y luego un hueco; clic en un hueco ocupado
	    sin nada elegido lo vacía). Sin pase: 4 huecos; con "Doble capacidad": 8.
	  · G (o cruceta abajo en mando): abre la rueda en cualquier momento. Clic en un
	    emote (o teclas 1-4) para hacerlo. Con el pase, las flechas cambian de rueda.
	  · El emote se corta al moverte, saltar o usar un arma.

	GUI en StarterGui > EmotesGui (editable en Studio):
	  Panel
	    Title · Close · Notice (Icon, Text)
	    Slots > Slot1..Slot8 (Icon, Name, Number, Lock)
	    Grid (tarjetas)
	  Wheel
	    Segment1..Segment4 (Icon, Name, Number) · Center · Prev · Next · Page
	  Templates > EmoteCard (Icon, Name, RarityBar, Equipped, Selection)
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Modules = Shared:WaitForChild("Modules")
local Controllers = Shared:WaitForChild("Controllers")
local EmotesConfig = require(Modules:WaitForChild("EmotesConfig"))
local AssetIds = require(Modules:WaitForChild("AssetIds"))
local Rarity = require(Modules:WaitForChild("Rarity"))
local DataController = require(Controllers:WaitForChild("DataController"))
local PanelController = require(Controllers:WaitForChild("PanelController"))
local SfxController = require(Controllers:WaitForChild("SfxController"))
local UiVfxController = require(Controllers:WaitForChild("UiVfxController"))
local LoadoutRemote = Shared:WaitForChild("Remotes"):WaitForChild("LoadoutRemote") :: RemoteFunction

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

local emotesGui = playerGui:WaitForChild("EmotesGui", 30)
local menuGui = playerGui:WaitForChild("MenuGui", 30)
if not emotesGui or not menuGui then
	warn("[EmotesClient] Faltan StarterGui > EmotesGui o MenuGui.")
	return
end

local panel = emotesGui:WaitForChild("Panel") :: GuiObject
local wheel = emotesGui:WaitForChild("Wheel") :: GuiObject
local templates = emotesGui:WaitForChild("Templates")
local cardTemplate = templates:WaitForChild("EmoteCard") :: GuiObject
local slotsFrame = panel:WaitForChild("Slots")
local grid = panel:WaitForChild("Grid")
local notice = panel:FindFirstChild("Notice")
local closeButton = panel:FindFirstChild("Close")
local emotesButton = menuGui:WaitForChild("Menu"):WaitForChild("EmotesButton") :: GuiButton

cardTemplate.Visible = false
wheel.Visible = false

local selected: string? = nil
local cards: { [string]: GuiObject } = {}
local page = 1
local busy = false
local currentTrack: AnimationTrack? = nil

local function text(parent: Instance?, name: string): TextLabel?
	local found = parent and parent:FindFirstChild(name, true)
	return if found and found:IsA("TextLabel") then found else nil
end

local function image(parent: Instance?, name: string): ImageLabel?
	local found = parent and parent:FindFirstChild(name, true)
	return if found and (found:IsA("ImageLabel") or found:IsA("ImageButton")) then found :: any else nil
end

local function setNotice(message: string, isLock: boolean)
	if not notice or not notice:IsA("GuiObject") then
		return
	end
	local label = text(notice, "Text")
	if label then
		label.Text = message
	end
	local icon = image(notice, "Icon")
	if icon then
		icon.Image = AssetIds.Images[if isLock then "IconLock" else "IconInfo"] or ""
	end
end

local function slotCount(): number
	return EmotesConfig.SlotsFor(DataController.HasPass("DoubleEmotes"))
end

local function slotEmote(index: number): string?
	local slots = DataController.Get().EmoteSlots
	local id = slots and slots[index]
	return if type(id) == "string" and EmotesConfig.Emotes[id] then id else nil
end

--------------------------------------------------------------------------------
-- Reproducir
--------------------------------------------------------------------------------
local function stopEmote()
	if currentTrack then
		currentTrack:Stop(0.2)
		currentTrack = nil
	end
end

local function playEmote(id: string)
	local emote = EmotesConfig.Emotes[id]
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not emote or not humanoid or humanoid.Health <= 0 then
		return
	end
	if emote.Animation == "" then
		SfxController.Play("UIDenied", { Group = "Ui" })
		return
	end
	stopEmote()
	local animator = humanoid:FindFirstChildOfClass("Animator")
	if not animator then
		return
	end
	local animation = Instance.new("Animation")
	animation.AnimationId = emote.Animation
	local ok, track = pcall(function()
		return animator:LoadAnimation(animation)
	end)
	if not ok or not track then
		return
	end
	track.Priority = Enum.AnimationPriority.Action
	track.Looped = emote.Looped
	track:Play(0.2, 1, emote.Speed or 1)
	currentTrack = track
end

-- El emote se corta al moverse, saltar o sacar un arma
RunService.Heartbeat:Connect(function()
	if not currentTrack then
		return
	end
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not humanoid or humanoid.Health <= 0 or humanoid.MoveDirection.Magnitude > 0.1 or humanoid.Jump then
		stopEmote()
		return
	end
	if not currentTrack.IsPlaying then
		currentTrack = nil
	end
end)
player.CharacterAdded:Connect(function(character)
	stopEmote()
	character.ChildAdded:Connect(function(child)
		if child:IsA("Tool") then
			stopEmote()
		end
	end)
end)

--------------------------------------------------------------------------------
-- Panel
--------------------------------------------------------------------------------
local function renderSlots()
	local count = slotCount()
	for index = 1, EmotesConfig.SlotsFor(true) do
		local slot = slotsFrame:FindFirstChild("Slot" .. index)
		if not slot then
			continue
		end
		local id = slotEmote(index)
		local emote = id and EmotesConfig.Emotes[id]
		local icon = image(slot, "Icon")
		if icon then
			icon.Image = if emote then AssetIds.Images[emote.Icon] or "" else ""
		end
		local name = text(slot, "Name")
		if name then
			name.Text = if emote then emote.Name else ""
		end
		local number = text(slot, "Number")
		if number then
			number.Text = tostring((index - 1) % EmotesConfig.WheelSize + 1)
		end
		local lock = image(slot, "Lock")
		if lock then
			lock.Visible = index > count
		end
		if slot:IsA("ImageButton") then
			slot.ImageTransparency = if index > count then 0.45 else 0
		end
	end
end

local function render()
	renderSlots()
	local equipped: { [string]: boolean } = {}
	for index = 1, slotCount() do
		local id = slotEmote(index)
		if id then
			equipped[id] = true
		end
	end
	for id, card in cards do
		local badge = card:FindFirstChild("Equipped")
		if badge and badge:IsA("GuiObject") then
			badge.Visible = equipped[id] == true
		end
		local selection = card:FindFirstChild("Selection")
		if selection and selection:IsA("GuiObject") then
			selection.Visible = id == selected
		end
	end
	if not selected then
		setNotice("Elige un emote y después un hueco de la rueda. Úsalos con G.", false)
	else
		local emote = EmotesConfig.Emotes[selected]
		setNotice(("%s · %s — ahora elige un hueco"):format(emote.Name, Rarity.Get(emote.Rarity).Name), false)
	end
end

local function ownedEmotes(): { string }
	local list: { string } = {}
	for id in EmotesConfig.Emotes do
		if DataController.Owns("Emotes", id) then
			table.insert(list, id)
		end
	end
	Rarity.Sort(list, function(id)
		local emote = EmotesConfig.Emotes[id]
		return emote.Rarity, emote.Name
	end)
	return list
end

local function buildCards()
	for _, card in cards do
		card:Destroy()
	end
	table.clear(cards)
	for order, id in ownedEmotes() do
		local emote = EmotesConfig.Emotes[id]
		local rarity = Rarity.Get(emote.Rarity)
		local card = cardTemplate:Clone()
		card.Name = id
		card.LayoutOrder = order
		card.Visible = true
		if card:IsA("ImageButton") then
			card.Image = AssetIds.Images[rarity.Card] or card.Image
		end
		local icon = image(card, "Icon")
		if icon then
			icon.Image = AssetIds.Images[emote.Icon] or ""
		end
		local name = text(card, "Name")
		if name then
			name.Text = emote.Name
		end
		local bar = card:FindFirstChild("RarityBar")
		if bar and bar:IsA("GuiObject") then
			bar.BackgroundColor3 = rarity.Color
		end
		if card:IsA("GuiButton") then
			UiVfxController.BindButton(card, { Hover = true })
			card.Activated:Connect(function()
				selected = if selected == id then nil else id
				render()
				-- Vista previa del emote
				if selected then
					playEmote(id)
				end
			end)
		end
		card.Parent = grid
		cards[id] = card
	end
	render()
end

local function assignSlot(index: number, slot: GuiObject)
	if busy then
		return
	end
	if index > slotCount() then
		setNotice("Estos huecos son del pase Doble capacidad de emotes (Tienda › Pases)", true)
		SfxController.Play("UIDenied", { Group = "Ui" })
		UiVfxController.Shake(slot)
		return
	end
	local value: string | boolean = selected or false
	if value == false and not slotEmote(index) then
		return
	end
	busy = true
	local ok, success, reason = pcall(function()
		return LoadoutRemote:InvokeServer("SetEmoteSlot", index, value)
	end)
	busy = false
	if ok and success then
		SfxController.Play("UIEquip", { Group = "Ui" })
		UiVfxController.Burst("PurchaseSuccess", slot, { Scale = 22 })
		selected = nil
	else
		SfxController.Play("UIDenied", { Group = "Ui" })
		setNotice(if ok and type(reason) == "string" then reason else "No se pudo colocar", true)
	end
	render()
end

--------------------------------------------------------------------------------
-- Rueda
--------------------------------------------------------------------------------
local function pages(): number
	return if DataController.HasPass("DoubleEmotes") then EmotesConfig.WheelsWithPass else EmotesConfig.Wheels
end

local function renderWheel()
	page = math.clamp(page, 1, pages())
	for index = 1, EmotesConfig.WheelSize do
		local segment = wheel:FindFirstChild("Segment" .. index)
		if not segment then
			continue
		end
		local id = slotEmote((page - 1) * EmotesConfig.WheelSize + index)
		local emote = id and EmotesConfig.Emotes[id]
		local icon = image(segment, "Icon")
		if icon then
			icon.Image = if emote then AssetIds.Images[emote.Icon] or "" else ""
		end
		local name = text(segment, "Name")
		if name then
			name.Text = if emote then emote.Name else "—"
		end
		local number = text(segment, "Number")
		if number then
			number.Text = tostring(index)
		end
	end
	local multi = pages() > 1
	for _, name in { "Prev", "Next", "Page" } do
		local item = wheel:FindFirstChild(name)
		if item and item:IsA("GuiObject") then
			item.Visible = multi
		end
	end
	local pageLabel = text(wheel, "Page")
	if pageLabel then
		pageLabel.Text = ("%d/%d"):format(page, pages())
	end
end

local function useSegment(index: number)
	local id = slotEmote((page - 1) * EmotesConfig.WheelSize + index)
	PanelController.Close("EmoteWheel")
	if id then
		playEmote(id)
	end
end

local function changePage(delta: number)
	local total = pages()
	page = (page - 1 + delta) % total + 1
	SfxController.Play("UITab", { Group = "Ui" })
	UiVfxController.Burst("TabSwitch", wheel, { Scale = 30 })
	renderWheel()
end

--------------------------------------------------------------------------------
-- Conexiones
--------------------------------------------------------------------------------
PanelController.Register("Emotes", panel, function()
	selected = nil
	buildCards()
end)
PanelController.LobbyOnly("Emotes")
PanelController.Register("EmoteWheel", wheel, renderWheel)

UiVfxController.BindButton(emotesButton)
emotesButton.Activated:Connect(function()
	PanelController.Toggle("Emotes")
end)
if closeButton and closeButton:IsA("GuiButton") then
	UiVfxController.BindButton(closeButton, { Sound = false })
	closeButton.Activated:Connect(function()
		PanelController.Close("Emotes")
	end)
end
for index = 1, EmotesConfig.SlotsFor(true) do
	local slot = slotsFrame:FindFirstChild("Slot" .. index)
	if slot and slot:IsA("GuiButton") then
		UiVfxController.BindButton(slot, { Sound = false })
		slot.Activated:Connect(function()
			assignSlot(index, slot)
		end)
	end
end
for index = 1, EmotesConfig.WheelSize do
	local segment = wheel:FindFirstChild("Segment" .. index)
	if segment and segment:IsA("GuiButton") then
		UiVfxController.BindButton(segment, { Hover = true })
		segment.Activated:Connect(function()
			useSegment(index)
		end)
	end
end
local prev = wheel:FindFirstChild("Prev")
if prev and prev:IsA("GuiButton") then
	UiVfxController.BindButton(prev, { Sound = false })
	prev.Activated:Connect(function()
		changePage(-1)
	end)
end
local nextButton = wheel:FindFirstChild("Next")
if nextButton and nextButton:IsA("GuiButton") then
	UiVfxController.BindButton(nextButton, { Sound = false })
	nextButton.Activated:Connect(function()
		changePage(1)
	end)
end

local NUMBER_KEYS = { Enum.KeyCode.One, Enum.KeyCode.Two, Enum.KeyCode.Three, Enum.KeyCode.Four }
UserInputService.InputBegan:Connect(function(input, gameProcessed)
	if gameProcessed then
		return
	end
	if input.KeyCode == EmotesConfig.ToggleKey or input.KeyCode == EmotesConfig.GamepadKey then
		PanelController.Toggle("EmoteWheel")
		return
	end
	if PanelController.IsOpen("EmoteWheel") then
		local index = table.find(NUMBER_KEYS, input.KeyCode)
		if index then
			useSegment(index)
		end
	end
end)

DataController.Changed:Connect(function()
	if PanelController.IsOpen("Emotes") then
		local count = 0
		for _ in cards do
			count += 1
		end
		if count ~= #ownedEmotes() then
			buildCards()
		else
			render()
		end
	end
	if PanelController.IsOpen("EmoteWheel") then
		renderWheel()
	end
end)
