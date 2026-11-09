--!strict
--[[
	InventoryClient
	Tipo: LocalScript
	Ruta: StarterPlayer > StarterPlayerScripts > Client > InventoryClient

	Inventario de habilidades (mosaico "Habilidades" del MENÚ, solo en el lobby). Dos
	pestañas: Superviviente y Ciego. En cada una se ven solo las habilidades que tienes
	y los huecos que llevas a la partida (2, o 3 con el pase): el orden de los huecos es el
	de las teclas Q, R, T.

	  · Clic en una habilidad → detalles; EQUIPAR la pone en el primer hueco libre.
	  · Clic en un hueco ocupado → la quitas.
	El servidor (LoadoutService) valida que la tengas y que estés en el lobby.

	GUI en StarterGui > InventoryGui (editable en Studio):
	  Panel
	    Title · Back · Close · Notice (Icon, Text) · Tabs > Survivor / Blind (Dim)
	    Sections > Survivor / Blind
	      Header (Icon, Title, Count) · Equipped (Slot1..Slot3: Icon, Key, Lock) · List
	    Details > Box (Icon, Name, Rarity, Description, Stats) · Equip (Label, Sub)
	    PassPromo (Label, Price) · atajos con el atributo OpensPanel (PanelController)
	  Templates > AbilityCard (Icon, Name, Tag, RarityBar, Equipped, Selection)
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local SettingsFolder = game:GetService("ReplicatedStorage"):WaitForChild("Settings")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Modules = Shared:WaitForChild("Modules")
local Controllers = Shared:WaitForChild("Controllers")
local AbilitiesConfig = require(SettingsFolder:WaitForChild("AbilitiesConfig"))
local AssetIds = require(Modules:WaitForChild("AssetIds"))
local Rarity = require(SettingsFolder:WaitForChild("RarityConfig"))
local DataController = require(Controllers:WaitForChild("DataController"))
local PanelController = require(Controllers:WaitForChild("PanelController"))
local SfxController = require(Controllers:WaitForChild("SfxController"))
local UiVfxController = require(Controllers:WaitForChild("UiVfxController"))
local LoadoutRemote = Shared:WaitForChild("Remotes"):WaitForChild("LoadoutRemote") :: RemoteFunction

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

local inventoryGui = playerGui:WaitForChild("InventoryGui", 30)
local menuGui = playerGui:WaitForChild("MenuGui", 30)
if not inventoryGui or not menuGui then
	warn("[InventoryClient] Faltan StarterGui > InventoryGui o MenuGui.")
	return
end

local panel = inventoryGui:WaitForChild("Panel") :: GuiObject
local templates = inventoryGui:WaitForChild("Templates")
local cardTemplate = templates:WaitForChild("AbilityCard") :: GuiObject
local sections = panel:WaitForChild("Sections")
local details = panel:WaitForChild("Details")
local notice = panel:FindFirstChild("Notice")
local closeButton = panel:FindFirstChild("Close")
local tabs = panel:FindFirstChild("Tabs")
local promo = panel:FindFirstChild("PassPromo")
local inventoryButton = menuGui:FindFirstChild("InventoryButton", true) :: GuiButton?

cardTemplate.Visible = false

local selected: string? = nil
local currentSlot = "Survivor" -- pestaña visible
local cards: { [string]: GuiObject } = {}
local busy = false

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
	notice.Visible = message ~= ""
	local label = text(notice, "Text")
	if label then
		label.Text = message
	end
	local icon = image(notice, "Icon")
	if icon then
		icon.Image = AssetIds.Images[if isLock then "IconLock" else "IconInfo"] or ""
	end
end

local function loadoutOf(slot: string): { string }
	local profile = DataController.Get()
	return table.clone(profile.Loadout and profile.Loadout[slot] or {})
end

local function maxEquipped(): number
	return AbilitiesConfig.MaxFor(DataController.HasPass("ThreeAbilities"))
end

local function ownedOf(slot: string): { string }
	local list: { string } = {}
	for id, ability in AbilitiesConfig.Abilities do
		if ability.Category == slot and DataController.Owns("Abilities", id) then
			table.insert(list, id)
		end
	end
	Rarity.Sort(list, function(id)
		local ability = AbilitiesConfig.Abilities[id]
		return ability.Rarity, ability.Name
	end)
	return list
end

--------------------------------------------------------------------------------
-- Render
--------------------------------------------------------------------------------
local function renderDetails()
	local abilityId = selected
	local ability = abilityId and AbilitiesConfig.Abilities[abilityId]
	if details:IsA("GuiObject") then
		details.Visible = ability ~= nil
	end
	if not ability or not abilityId then
		return
	end
	local rarity = Rarity.Get(ability.Rarity)
	local icon = image(details, "Icon")
	if icon then
		icon.Image = AssetIds.Images[ability.Icon] or ""
	end
	local name = text(details, "Name")
	if name then
		name.Text = ability.Name
	end
	local rarityLabel = text(details, "Rarity")
	if rarityLabel then
		rarityLabel.Text = string.upper(rarity.Name)
		rarityLabel.TextColor3 = rarity.Color
	end
	local description = text(details, "Description")
	if description then
		description.Text = ability.Description
	end
	local stats = text(details, "Stats")
	if stats then
		stats.Text = ("Recarga: %d s"):format(ability.Cooldown)
	end
	local slotIndex = table.find(loadoutOf(ability.Category), abilityId)
	local canChange = AbilitiesConfig.CanChangeLoadout(player)
	local equipButton = details:FindFirstChild("Equip")
	if equipButton and equipButton:IsA("GuiButton") then
		local label = text(equipButton, "Label")
		if label then
			label.Text = if not canChange then "LOCKED" elseif slotIndex then "REMOVE" else "EQUIP"
		end
		local sub = text(equipButton, "Sub")
		if sub then
			local keys = slotIndex and AbilitiesConfig.SlotKeys[slotIndex]
			sub.Text = if slotIndex and keys
				then ("Slot %d · key %s"):format(slotIndex, UserInputService:GetStringForKeyCode(keys.Key) or keys.Key.Name)
				else "Goes into the first free slot"
		end
		if equipButton:IsA("ImageButton") and equipButton.Image ~= "" then
			equipButton.ImageTransparency = if canChange then 0 else 0.35
		else
			(equipButton :: GuiObject).BackgroundTransparency = if canChange then 0 else 0.45
		end
	end
end

local function renderSection(slot: string)
	local section = sections:FindFirstChild(slot)
	if not section then
		return
	end
	local loadout = loadoutOf(slot)
	local max = maxEquipped()
	-- Solo cuentan los huecos que puedes usar (sin el pase, el 3.º no se lleva a la partida)
	local count = text(section, "Count")
	if count then
		count.Text = ("%d/%d"):format(math.min(#loadout, max), max)
	end
	local equippedFrame = section:FindFirstChild("Equipped")
	for index = 1, AbilitiesConfig.MaxEquippedWithPass do
		local slotFrame = equippedFrame and equippedFrame:FindFirstChild("Slot" .. index)
		if not slotFrame then
			continue
		end
		local abilityId = if index <= max then loadout[index] else nil
		local ability = abilityId and AbilitiesConfig.Abilities[abilityId]
		local icon = image(slotFrame, "Icon")
		if icon then
			icon.Image = if ability then AssetIds.Images[ability.Icon] or "" else ""
		end
		local key = text(slotFrame, "Key")
		local keys = AbilitiesConfig.SlotKeys[index]
		if key and keys then
			key.Text = UserInputService:GetStringForKeyCode(keys.Key) or keys.Key.Name
		end
		local lock = image(slotFrame, "Lock")
		if lock then
			lock.Visible = index > max
		end
		Rarity.StyleCard(slotFrame, if ability then ability.Rarity else nil)
		if slotFrame:IsA("ImageButton") and slotFrame.Image ~= "" then
			slotFrame.ImageTransparency = if index > max then 0.4 else 0
		end
	end
end

local function renderCards()
	for _, slot in AbilitiesConfig.SlotOrder do
		local loadout = loadoutOf(slot)
		for abilityId, card in cards do
			local ability = AbilitiesConfig.Abilities[abilityId]
			if ability.Category ~= slot then
				continue
			end
			local badge = card:FindFirstChild("Equipped")
			if badge and badge:IsA("GuiObject") then
				badge.Visible = table.find(loadout, abilityId) ~= nil
			end
			local selection = card:FindFirstChild("Selection")
			if selection and selection:IsA("GuiObject") then
				selection.Visible = abilityId == selected
			end
		end
	end
end

local function renderTabs()
	for _, slot in AbilitiesConfig.SlotOrder do
		local section = sections:FindFirstChild(slot)
		if section and section:IsA("GuiObject") then
			section.Visible = slot == currentSlot
		end
		local tab = tabs and tabs:FindFirstChild(slot)
		local dim = tab and tab:FindFirstChild("Dim")
		if dim and dim:IsA("GuiObject") then
			dim.Visible = slot ~= currentSlot
		end
	end
	if promo and promo:IsA("GuiObject") then
		local owned = DataController.HasPass("ThreeAbilities")
		local price = text(promo, "Price")
		if price then
			price.Text = if owned then "OWNED!" else "VIEW PASS"
		end
	end
end

local function render()
	renderTabs()
	for _, slot in AbilitiesConfig.SlotOrder do
		renderSection(slot)
	end
	renderCards()
	renderDetails()
	if not AbilitiesConfig.CanChangeLoadout(player) then
		setNotice("You can only change your abilities in the lobby", true)
	elseif selected then
		setNotice("The Q, R and T keys use the slots in this order.", false)
	else
		setNotice("Pick an ability to see what it does and equip it.", false)
	end
end

local function buildCards()
	for _, card in cards do
		card:Destroy()
	end
	table.clear(cards)
	for _, slot in AbilitiesConfig.SlotOrder do
		local section = sections:FindFirstChild(slot)
		local list = section and section:FindFirstChild("List")
		if not list then
			continue
		end
		for order, abilityId in ownedOf(slot) do
			local ability = AbilitiesConfig.Abilities[abilityId]
			local card = cardTemplate:Clone()
			card.Name = abilityId
			card.LayoutOrder = order
			card.Visible = true
			Rarity.StyleCard(card, ability.Rarity)
			local icon = image(card, "Icon")
			if icon then
				icon.Image = AssetIds.Images[ability.Icon] or ""
			end
			local name = text(card, "Name")
			if name then
				name.Text = ability.Name
			end
			if card:IsA("GuiButton") then
				UiVfxController.BindButton(card, { Hover = true })
				card.Activated:Connect(function()
					selected = abilityId
					render()
				end)
			end
			card.Parent = list
			cards[abilityId] = card
		end
	end
	-- Que la columna de detalles no salga vacía: la primera de la pestaña
	if not selected then
		selected = ownedOf(currentSlot)[1]
	end
	render()
end

--------------------------------------------------------------------------------
-- Equipar / quitar
--------------------------------------------------------------------------------
local function send(slot: string, list: { string }, feedback: GuiObject?)
	if busy then
		return
	end
	busy = true
	local ok, success, reason = pcall(function()
		return LoadoutRemote:InvokeServer("SetAbilities", slot, list)
	end)
	busy = false
	if ok and success then
		SfxController.Play("UIEquip", { Group = "Ui" })
		if feedback then
			UiVfxController.Burst("PurchaseSuccess", feedback, { Scale = 24 })
		end
	else
		SfxController.Play("UIDenied", { Group = "Ui" })
		setNotice(if ok and type(reason) == "string" then reason else "Couldn't change it", true)
		if feedback then
			UiVfxController.Shake(feedback)
		end
	end
end

local function toggleSelected()
	local abilityId = selected
	local ability = abilityId and AbilitiesConfig.Abilities[abilityId]
	local equipButton = details:FindFirstChild("Equip")
	local feedback = if equipButton and equipButton:IsA("GuiObject") then equipButton else nil
	if not ability or not abilityId then
		return
	end
	if not AbilitiesConfig.CanChangeLoadout(player) then
		SfxController.Play("UIDenied", { Group = "Ui" })
		if feedback then
			UiVfxController.Shake(feedback)
		end
		return
	end
	local slot = ability.Category
	local list = loadoutOf(slot)
	local index = table.find(list, abilityId)
	if index then
		if #list <= 1 then
			setNotice("Bring at least one ability of each type", true)
			SfxController.Play("UIDenied", { Group = "Ui" })
			return
		end
		table.remove(list, index)
	else
		if #list >= maxEquipped() then
			setNotice(if maxEquipped() < AbilitiesConfig.MaxEquippedWithPass
				then "Slots full: remove one (click its slot) or get the 3 Abilities pass"
				else "Slots full: remove one by clicking its slot", true)
			SfxController.Play("UIDenied", { Group = "Ui" })
			return
		end
		table.insert(list, abilityId)
	end
	send(slot, list, cards[abilityId] or feedback)
end

local function onSlotClicked(slot: string, index: number, slotFrame: GuiObject)
	if index > maxEquipped() then
		setNotice("This slot comes with the 3 Abilities pass (Shop › Passes)", true)
		SfxController.Play("UIDenied", { Group = "Ui" })
		UiVfxController.Shake(slotFrame)
		return
	end
	local list = loadoutOf(slot)
	local abilityId = list[index]
	if not abilityId then
		return
	end
	selected = abilityId
	currentSlot = slot
	if not AbilitiesConfig.CanChangeLoadout(player) then
		render()
		return
	end
	if #list <= 1 then
		setNotice("Bring at least one ability of each type", true)
		return
	end
	table.remove(list, index)
	send(slot, list, slotFrame)
end

--------------------------------------------------------------------------------
-- Conexiones
--------------------------------------------------------------------------------
PanelController.Register("Inventory", panel, function()
	selected = nil
	buildCards()
end)
PanelController.LobbyOnly("Inventory")

if inventoryButton then
	UiVfxController.BindButton(inventoryButton)
	inventoryButton.Activated:Connect(function()
		PanelController.Open("Inventory")
	end)
end
for _, slot in AbilitiesConfig.SlotOrder do
	local tab = tabs and tabs:FindFirstChild(slot)
	if tab and tab:IsA("GuiButton") then
		UiVfxController.BindButton(tab, { Sound = false })
		tab.Activated:Connect(function()
			if currentSlot ~= slot then
				currentSlot = slot
				selected = ownedOf(slot)[1]
				UiVfxController.Burst("TabSwitch", tab, { Scale = 26 })
				render()
			end
		end)
	end
end
if closeButton and closeButton:IsA("GuiButton") then
	UiVfxController.BindButton(closeButton, { Sound = false })
	closeButton.Activated:Connect(function()
		PanelController.Close("Inventory")
	end)
end
local equipButton = details:FindFirstChild("Equip")
if equipButton and equipButton:IsA("GuiButton") then
	UiVfxController.BindButton(equipButton, { Sound = false })
	equipButton.Activated:Connect(toggleSelected)
end
for _, slot in AbilitiesConfig.SlotOrder do
	local section = sections:FindFirstChild(slot)
	local equippedFrame = section and section:FindFirstChild("Equipped")
	for index = 1, AbilitiesConfig.MaxEquippedWithPass do
		local slotFrame = equippedFrame and equippedFrame:FindFirstChild("Slot" .. index)
		if slotFrame and slotFrame:IsA("GuiButton") then
			UiVfxController.BindButton(slotFrame, { Sound = false })
			slotFrame.Activated:Connect(function()
				onSlotClicked(slot, index, slotFrame)
			end)
		end
	end
end

DataController.Changed:Connect(function()
	if PanelController.IsOpen("Inventory") then
		-- Si cambió lo que tienes (compra o giro), se rehacen las tarjetas
		local count = 0
		for _ in cards do
			count += 1
		end
		local owned = #ownedOf("Survivor") + #ownedOf("Blind")
		if owned ~= count then
			buildCards()
		else
			render()
		end
	end
end)
player:GetAttributeChangedSignal("Status"):Connect(function()
	if PanelController.IsOpen("Inventory") then
		render()
	end
end)
