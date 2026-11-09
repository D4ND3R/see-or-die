--!strict
--[[
	InventoryClient
	Tipo: LocalScript
	Ruta: StarterPlayer > StarterPlayerScripts > Client > InventoryClient

	Inventario de habilidades: tres pestañas (Generales, Supervivientes, Ciego) con las
	habilidades de AbilitiesConfig. Se puede abrir siempre para verlas, pero solo se
	equipan en el lobby (LoadoutService lo comprueba en el servidor).

	GUI en StarterGui (editable en Studio):
	  MenuGui > Menu > InventoryButton (con Lock, que se ve fuera del lobby)
	  InventoryGui > Panel
	    Title · Close · Tabs (General, Survivor, Blind → cada una con Label)
	    Grid (las tarjetas se crean aquí) · Details (Icon, Name, Description, Stats,
	    Equip > Label) · Notice (Icon, Text)
	  InventoryGui > Templates > AbilityCard (Icon, Name, Equipped, Selection)

	Tecla: G abre y cierra el inventario.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Modules = Shared:WaitForChild("Modules")
local Controllers = Shared:WaitForChild("Controllers")
local AbilitiesConfig = require(Modules:WaitForChild("AbilitiesConfig"))
local AssetIds = require(Modules:WaitForChild("AssetIds"))
local SfxController = require(Controllers:WaitForChild("SfxController"))
local UiVfxController = require(Controllers:WaitForChild("UiVfxController"))
local LoadoutRemote = Shared:WaitForChild("Remotes"):WaitForChild("LoadoutRemote") :: RemoteFunction

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local TOGGLE_KEY = Enum.KeyCode.G

local inventoryGui = playerGui:WaitForChild("InventoryGui", 30)
local menuGui = playerGui:WaitForChild("MenuGui", 30)
if not inventoryGui or not menuGui then
	warn("[InventoryClient] Faltan StarterGui > InventoryGui o MenuGui.")
	return
end

local panel = inventoryGui:WaitForChild("Panel") :: GuiObject
local templates = inventoryGui:WaitForChild("Templates")
local cardTemplate = templates:WaitForChild("AbilityCard") :: GuiObject
local tabs = panel:WaitForChild("Tabs")
local grid = panel:WaitForChild("Grid")
local details = panel:WaitForChild("Details")
local notice = panel:FindFirstChild("Notice")
local closeButton = panel:FindFirstChild("Close")
local menu = menuGui:WaitForChild("Menu")
local inventoryButton = menu:WaitForChild("InventoryButton") :: GuiButton
local lockIcon = inventoryButton:FindFirstChild("Lock")

cardTemplate.Visible = false

-- Con el panel abierto el Shift Lock suelta el ratón (ShiftLockController del movimiento)
local shiftLock: any = nil
task.spawn(function()
	local playerScripts = player:WaitForChild("PlayerScripts")
	local controller = playerScripts:WaitForChild("CustomMovementController", 30)
	local movementModules = controller and controller:WaitForChild("Modules", 10)
	local module = movementModules and movementModules:WaitForChild("ShiftLockController", 10)
	if module and module:IsA("ModuleScript") then
		shiftLock = require(module) :: any
	end
end)

local currentSlot = "General"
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
		icon.Image = AssetIds.Images[if isLock then "IconLock" else "IconCheck"]
	end
end

local function slotHint(): string
	local slotConfig = AbilitiesConfig.Slots[currentSlot]
	local key = slotConfig.Keys[1]
	local keyName = if key then UserInputService:GetStringForKeyCode(key) or key.Name else ""
	return ("Tecla %s · %s"):format(keyName, slotConfig.Description)
end

local function renderDetails()
	local abilityId = selected
	local ability = abilityId and AbilitiesConfig.Abilities[abilityId]
	local equipButton = details:FindFirstChild("Equip")
	if not ability or not abilityId then
		return
	end
	local icon = image(details, "Icon")
	if icon then
		icon.Image = AssetIds.Images[ability.Icon] or ""
	end
	local name = text(details, "Name")
	if name then
		name.Text = ability.Name
	end
	local description = text(details, "Description")
	if description then
		description.Text = ability.Description
	end
	local stats = text(details, "Stats")
	if stats then
		stats.Text = ("Recarga: %d s"):format(ability.Cooldown)
	end

	local equipped = AbilitiesConfig.GetEquipped(player, currentSlot) == abilityId
	local canChange = AbilitiesConfig.CanChangeLoadout(player)
	if equipButton and equipButton:IsA("GuiButton") then
		local label = text(equipButton, "Label")
		if label then
			label.Text = if equipped then "EQUIPADA" elseif canChange then "EQUIPAR" else "BLOQUEADA"
		end
		equipButton.AutoButtonColor = not equipped and canChange
		if equipButton:IsA("ImageButton") then
			equipButton.ImageTransparency = if equipped or not canChange then 0.35 else 0
		end
	end
	if canChange then
		setNotice(slotHint(), false)
	else
		setNotice("Solo puedes cambiar tus habilidades en el lobby", true)
	end
end

local function renderCards()
	local equippedId = AbilitiesConfig.GetEquipped(player, currentSlot)
	for abilityId, card in cards do
		local equippedBadge = card:FindFirstChild("Equipped")
		if equippedBadge and equippedBadge:IsA("GuiObject") then
			equippedBadge.Visible = abilityId == equippedId
		end
		local selection = card:FindFirstChild("Selection")
		if selection and selection:IsA("GuiObject") then
			selection.Visible = abilityId == selected
		end
	end
end

local function render()
	renderCards()
	renderDetails()
	-- Pestaña activa: las demás se atenúan
	for _, slot in AbilitiesConfig.SlotOrder do
		local tab = tabs:FindFirstChild(slot)
		if tab and tab:IsA("ImageButton") then
			tab.ImageTransparency = if slot == currentSlot then 0 else 0.45
			local label = text(tab, "Label")
			if label then
				label.TextTransparency = if slot == currentSlot then 0 else 0.35
			end
		end
	end
end

local function buildCards()
	for _, card in cards do
		card:Destroy()
	end
	table.clear(cards)
	local slotConfig = AbilitiesConfig.Slots[currentSlot]
	for order, abilityId in slotConfig.Order do
		local ability = AbilitiesConfig.Abilities[abilityId]
		local card = cardTemplate:Clone()
		card.Name = abilityId
		card.LayoutOrder = order
		card.Visible = true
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
		card.Parent = grid
		cards[abilityId] = card
	end
	selected = AbilitiesConfig.GetEquipped(player, currentSlot)
	render()
end

local function selectTab(slot: string)
	if slot == currentSlot then
		return
	end
	currentSlot = slot
	SfxController.Play("UITab", { Group = "Ui" })
	local tab = tabs:FindFirstChild(slot)
	if tab and tab:IsA("GuiObject") then
		UiVfxController.Burst("TabSwitch", tab, { Scale = 26 })
	end
	buildCards()
end

local function equipSelected()
	local abilityId = selected
	local equipButton = details:FindFirstChild("Equip")
	if busy or not abilityId or AbilitiesConfig.GetEquipped(player, currentSlot) == abilityId then
		return
	end
	if not AbilitiesConfig.CanChangeLoadout(player) then
		SfxController.Play("UIDenied", { Group = "Ui" })
		if equipButton and equipButton:IsA("GuiObject") then
			UiVfxController.Shake(equipButton)
			UiVfxController.Burst("PurchaseDenied", equipButton, { Scale = 24 })
		end
		return
	end
	busy = true
	local ok, success, reason = pcall(function()
		return LoadoutRemote:InvokeServer("Equip", currentSlot, abilityId)
	end)
	busy = false
	if ok and success then
		SfxController.Play("UIEquip", { Group = "Ui" })
		local card = cards[abilityId]
		if card then
			UiVfxController.Burst("PurchaseSuccess", card, { Scale = 26 })
		end
	else
		SfxController.Play("UIDenied", { Group = "Ui" })
		setNotice(if ok and type(reason) == "string" then reason else "No se pudo equipar", true)
	end
	render()
end

local function setOpen(open: boolean)
	if open == panel.Visible then
		return
	end
	if open then
		buildCards()
		UiVfxController.OpenPanel(panel)
	else
		UiVfxController.ClosePanel(panel)
	end
	if shiftLock then
		shiftLock.RequestMouseRelease("Inventario", open)
	end
end

local function updateLock()
	if lockIcon and lockIcon:IsA("GuiObject") then
		lockIcon.Visible = not AbilitiesConfig.CanChangeLoadout(player)
	end
	if panel.Visible then
		render()
	end
end

--------------------------------------------------------------------------------
-- Conexiones
--------------------------------------------------------------------------------
panel.Visible = false
UiVfxController.BindButton(inventoryButton)
inventoryButton.Activated:Connect(function()
	setOpen(not panel.Visible)
end)
if closeButton and closeButton:IsA("GuiButton") then
	UiVfxController.BindButton(closeButton, { Sound = false })
	closeButton.Activated:Connect(function()
		setOpen(false)
	end)
end
for _, slot in AbilitiesConfig.SlotOrder do
	local tab = tabs:FindFirstChild(slot)
	if tab and tab:IsA("GuiButton") then
		UiVfxController.BindButton(tab, { Sound = false })
		tab.Activated:Connect(function()
			selectTab(slot)
		end)
	end
end
local equipButton = details:FindFirstChild("Equip")
if equipButton and equipButton:IsA("GuiButton") then
	UiVfxController.BindButton(equipButton, { Sound = false })
	equipButton.Activated:Connect(equipSelected)
end

for slot in AbilitiesConfig.Slots do
	player:GetAttributeChangedSignal(AbilitiesConfig.AttributeFor(slot)):Connect(function()
		if panel.Visible then
			render()
		end
	end)
end
player:GetAttributeChangedSignal("Status"):Connect(updateLock)
updateLock()

UserInputService.InputBegan:Connect(function(input, gameProcessed)
	if not gameProcessed and input.KeyCode == TOGGLE_KEY then
		setOpen(not panel.Visible)
	end
end)
