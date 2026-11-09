--!strict
--[[
	EmotesClient
	Tipo: LocalScript
	Ruta: StarterPlayer > StarterPlayerScripts > Client > EmotesClient

	Emotes (EmotesConfig):
	  · Sección "Emotes" del MENÚ (solo en el lobby): ves los emotes que tienes y los
	    colocas en tu rueda (elige un emote y luego un hueco; clic en un hueco ocupado
	    sin nada elegido lo vacía). Sin pase: 4 huecos; con "Doble capacidad": 8.
	  · G (o cruceta abajo en mando): abre la rueda en cualquier momento. Clic en un
	    emote (o teclas 1-4) para hacerlo. Con el pase, las flechas cambian de rueda.
	  · El emote se corta al moverte, saltar o usar un arma.
	  · Los emotes son KeyframeSequences (Shared > Animations > Emotes): los anima el
	    sistema de movimiento (AnimationController) y EmoteService los enseña a los demás.
	  · Iconos: tu personaje haciendo el baile (EmotePreviewController). Bailan siempre,
	    en la rueda, en las tarjetas y en los huecos.

	GUI en StarterGui > EmotesGui (editable en Studio):
	  Panel
	    Title · Back · Close · Notice (Icon, Text) · WheelBox (Title, Hint, Page1, Page2)
	    Slots > Slot1..Slot8 (Icon, Name, Number, Lock)
	    Grid (tarjetas) · atajos con el atributo OpensPanel (PanelController)
	  Wheel
	    Segment1..Segment4 (Icon, Name, Number) · Center · Prev · Next · Page
	  Templates > EmoteCard (Icon, Name, Tag, RarityBar, Equipped, Selection)
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local SettingsFolder = game:GetService("ReplicatedStorage"):WaitForChild("Settings")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Modules = Shared:WaitForChild("Modules")
local Controllers = Shared:WaitForChild("Controllers")
local EmotesConfig = require(SettingsFolder:WaitForChild("EmotesConfig"))
local AssetIds = require(Modules:WaitForChild("AssetIds"))
local Rarity = require(SettingsFolder:WaitForChild("RarityConfig"))
local DataController = require(Controllers:WaitForChild("DataController"))
local PanelController = require(Controllers:WaitForChild("PanelController"))
local SfxController = require(Controllers:WaitForChild("SfxController"))
local UiVfxController = require(Controllers:WaitForChild("UiVfxController"))
local EmotePreviewController = require(Controllers:WaitForChild("EmotePreviewController"))
local LoadoutRemote = Shared:WaitForChild("Remotes"):WaitForChild("LoadoutRemote") :: RemoteFunction
local EmoteRemote = Shared:WaitForChild("Remotes"):WaitForChild("EmoteRemote") :: RemoteEvent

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
-- El mosaico del menú (Hub) abre el inventario; el de Menu > Row abre la rueda (PlatformControlsClient)
local hub = menuGui:FindFirstChild("Hub")
local emotesButton = (hub and hub:FindFirstChild("EmotesButton", true)) :: GuiButton?

cardTemplate.Visible = false
wheel.Visible = false

local selected: string? = nil
local cards: { [string]: GuiObject } = {}
local page = 1
local busy = false
local emoting = false

-- AnimationController del sistema de movimiento (mismo módulo gracias a la caché de require)
local animationController: any = nil
task.spawn(function()
	local scripts = player:WaitForChild("PlayerScripts")
	local controller = scripts:WaitForChild("CustomMovementController", 30)
	local modules = controller and controller:WaitForChild("Modules", 10)
	local module = modules and modules:WaitForChild("AnimationController", 10)
	if module and module:IsA("ModuleScript") then
		animationController = require(module) :: any
	end
end)

-- Icono de un emote: el personaje bailando (o vacío)
local function setEmoteIcon(icon: ImageLabel?, id: string?)
	if not icon then
		return
	end
	if id then
		EmotePreviewController.Attach(icon, id)
	else
		EmotePreviewController.Detach(icon)
		icon.Image = ""
	end
end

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
	if not emoting then
		return
	end
	emoting = false
	if animationController then
		animationController.StopLocalEmote()
	end
	EmoteRemote:FireServer("Stop")
end

local function playEmote(id: string)
	local emote = EmotesConfig.Emotes[id]
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not emote or not humanoid or humanoid.Health <= 0 then
		return
	end
	if not animationController or character:FindFirstChildOfClass("Tool") then
		SfxController.Play("UIDenied", { Group = "Ui" })
		return
	end
	-- Al momento en tu pantalla; EmoteService lo enseña a los demás
	animationController.PlayLocalEmote(emote.Clip, emote.Speed or 1)
	emoting = true
	EmoteRemote:FireServer("Play", id)
end

-- Se puede bailar caminando; el emote se corta si le pasa algo al personaje: saltar o
-- caer, recibir daño, sacar un arma, quedar aturdido, congelado o en ragdoll, morir
local lastHealth: number? = nil
RunService.Heartbeat:Connect(function()
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not emoting then
		lastHealth = humanoid and humanoid.Health
		return
	end
	if not humanoid or not character or humanoid.Health <= 0 then
		stopEmote()
		return
	end
	local state = humanoid:GetState()
	local airborne = humanoid.Jump
		or state == Enum.HumanoidStateType.Jumping
		or state == Enum.HumanoidStateType.Freefall
		or state == Enum.HumanoidStateType.FallingDown
		or state == Enum.HumanoidStateType.Ragdoll
	local hurt = lastHealth ~= nil and humanoid.Health < lastHealth - 0.01
	lastHealth = humanoid.Health
	local stunnedUntil = character:GetAttribute("StunnedUntil")
	if airborne or hurt
		or character:GetAttribute("Frozen") == true
		or character:GetAttribute("MovementLocked") == true
		or character:GetAttribute("Ragdoll") == true
		or (type(stunnedUntil) == "number" and workspace:GetServerTimeNow() < stunnedUntil)
	then
		stopEmote()
		return
	end
	-- Lo ha cortado otra animación (dash, ataque)
	if animationController and not animationController.IsLocalEmoting() then
		emoting = false
		EmoteRemote:FireServer("Stop")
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
		setEmoteIcon(image(slot, "Icon"), if emote then id else nil)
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
		Rarity.StyleCard(slot, if emote then emote.Rarity else nil)
		if slot:IsA("ImageButton") and slot.Image ~= "" then
			slot.ImageTransparency = if index > count then 0.45 else 0
		elseif slot:IsA("GuiObject") then
			(slot :: GuiObject).BackgroundTransparency = if index > count then 0.45 else 0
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
		setNotice("Pick an emote, then a wheel slot. Use them with G.", false)
	else
		local emote = EmotesConfig.Emotes[selected]
		setNotice(("%s · %s — now pick a slot"):format(emote.Name, Rarity.Get(emote.Rarity).Name), false)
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
		local card = cardTemplate:Clone()
		card.Name = id
		card.LayoutOrder = order
		card.Visible = true
		Rarity.StyleCard(card, emote.Rarity)
		setEmoteIcon(image(card, "Icon"), id)
		local name = text(card, "Name")
		if name then
			name.Text = emote.Name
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
		setNotice("These slots come with the Double emote capacity pass (Shop › Passes)", true)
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
		setNotice(if ok and type(reason) == "string" then reason else "Couldn't place it", true)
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
		setEmoteIcon(image(segment, "Icon"), if emote then id else nil)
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

if emotesButton then
	UiVfxController.BindButton(emotesButton)
	emotesButton.Activated:Connect(function()
		PanelController.Open("Emotes")
	end)
end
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
