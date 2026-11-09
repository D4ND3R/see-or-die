--!strict
--[[
	InventoryClient
	Tipo: LocalScript
	Ruta: StarterPlayer > StarterPlayerScripts > Client > InventoryClient

	Inventario de habilidades (botón "Habilidades" del menú, solo en el lobby). Dos
	secciones: Superviviente y Ciego. En cada una se ven solo las habilidades que tienes
	y los huecos que llevas a la partida (2, o 3 con el pase): el orden de los huecos es el
	de las teclas Q, R, T.

	  · Clic en una habilidad → detalles; EQUIPAR la pone en el primer hueco libre.
	  · Clic en un hueco ocupado → la quitas.
	El servidor (LoadoutService) valida que la tengas y que estés en el lobby.

	GUI en StarterGui > InventoryGui (editable en Studio):
	  Panel
	    Title · Close · Notice (Icon, Text)
	    Sections > Survivor / Blind
	      Header (Icon, Title, Count) · Equipped (Slot1..Slot3: Icon, Key, Lock) · List
	    Details (Icon, Name, Rarity, Description, Stats, Equip > Label)
	  Templates > AbilityCard (Icon, Name, RarityBar, Equipped, Selection)
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Modules = Shared:WaitForChild("Modules")
local Controllers = Shared:WaitForChild("Controllers")
local AbilitiesConfig = require(Modules:WaitForChild("AbilitiesConfig"))
local AssetIds = require(Modules:WaitForChild("AssetIds"))
local Rarity = require(Modules:WaitForChild("Rarity"))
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
local inventoryButton = menuGui:WaitForChild("Menu"):WaitForChild("InventoryButton") :: GuiButton

cardTemplate.Visible = false

local selected: string? = nil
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
	local equipped = table.find(loadoutOf(ability.Category), abilityId) ~= nil
	local canChange = AbilitiesConfig.CanChangeLoadout(player)
	local equipButton = details:FindFirstChild("Equip")
	if equipButton and equipButton:IsA("GuiButton") then
		local label = text(equipButton, "Label")
		if label then
			label.Text = if not canChange then "BLOQUEADA" elseif equipped then "QUITAR" else "EQUIPAR"
		end
		if equipButton:IsA("ImageButton") then
			equipButton.ImageTransparency = if canChange then 0 else 0.35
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
	local count = text(section, "Count")
	if count then
		count.Text = ("%d/%d"):format(#loadout, max)
	end
	local equippedFrame = section:FindFirstChild("Equipped")
	for index = 1, AbilitiesConfig.MaxEquippedWithPass do
		local slotFrame = equippedFrame and equippedFrame:FindFirstChild("Slot" .. index)
		if not slotFrame then
			continue
		end
		local abilityId = loadout[index]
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
		if slotFrame:IsA("ImageButton") then
			slotFrame.Image = AssetIds.Images[if ability then Rarity.Get(ability.Rarity).Card else "CardCream"] or ""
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

local function render()
	for _, slot in AbilitiesConfig.SlotOrder do
		renderSection(slot)
	end
	renderCards()
	renderDetails()
	if not AbilitiesConfig.CanChangeLoadout(player) then
		setNotice("Solo puedes cambiar tus habilidades en el lobby", true)
	elseif selected then
		setNotice("Las teclas Q, R y T usan los huecos en este orden.", false)
	else
		setNotice("Elige una habilidad para ver qué hace y equiparla.", false)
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
			local rarity = Rarity.Get(ability.Rarity)
			local card = cardTemplate:Clone()
			card.Name = abilityId
			card.LayoutOrder = order
			card.Visible = true
			if card:IsA("ImageButton") then
				card.Image = AssetIds.Images[rarity.Card] or card.Image
			end
			local icon = image(card, "Icon")
			if icon then
				icon.Image = AssetIds.Images[ability.Icon] or ""
			end
			local name = text(card, "Name")
			if name then
				name.Text = ability.Name
			end
			local bar = card:FindFirstChild("RarityBar")
			if bar and bar:IsA("GuiObject") then
				bar.BackgroundColor3 = rarity.Color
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
		setNotice(if ok and type(reason) == "string" then reason else "No se pudo cambiar", true)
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
			setNotice("Lleva al menos una habilidad de cada tipo", true)
			SfxController.Play("UIDenied", { Group = "Ui" })
			return
		end
		table.remove(list, index)
	else
		if #list >= maxEquipped() then
			setNotice(if maxEquipped() < AbilitiesConfig.MaxEquippedWithPass
				then "Huecos llenos: quita una (clic en su hueco) o consigue el pase 3 Habilidades"
				else "Huecos llenos: quita una haciendo clic en su hueco", true)
			SfxController.Play("UIDenied", { Group = "Ui" })
			return
		end
		table.insert(list, abilityId)
	end
	send(slot, list, cards[abilityId] or feedback)
end

local function onSlotClicked(slot: string, index: number, slotFrame: GuiObject)
	if index > maxEquipped() then
		setNotice("Este hueco es del pase 3 Habilidades (Tienda › Pases)", true)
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
	if not AbilitiesConfig.CanChangeLoadout(player) then
		render()
		return
	end
	if #list <= 1 then
		setNotice("Lleva al menos una habilidad de cada tipo", true)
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

UiVfxController.BindButton(inventoryButton)
inventoryButton.Activated:Connect(function()
	PanelController.Toggle("Inventory")
end)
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
