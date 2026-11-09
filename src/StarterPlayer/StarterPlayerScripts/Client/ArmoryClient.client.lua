--!strict
--[[
	ArmoryClient
	Tipo: LocalScript
	Ruta: StarterPlayer > StarterPlayerScripts > Client > ArmoryClient

	Inventario de armas (mosaico "Armas" del MENÚ, solo en el lobby). Dos pestañas:
	  · Armas: las que tienes; equipas la que usarás cuando el modo te dé arma.
	  · Skins: las que tienes; la skin se aplica a CUALQUIER arma ("Original" = sin skin).
	Se consiguen en la tienda (tienda diaria y giros de skins).

	PLACEHOLDER: las skins no tienen icono propio: se ve el icono de tu arma teñido.

	GUI en StarterGui > ArmoryGui (editable en Studio):
	  Panel
	    Title · Back · Close · Notice (Icon, Text)
	    Tabs > Weapons / Skins (Label, Dim)
	    Grid (las tarjetas se crean aquí) · GridBack (fondo)
	    Details > Box (Icon, Name, Rarity, Description, Stats) · Equip (Label, Sub)
	    atajos con el atributo OpensPanel (PanelController)
	  Templates > ItemCard (Icon, Name, Tag, RarityBar, Equipped, Selection)
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SettingsFolder = game:GetService("ReplicatedStorage"):WaitForChild("Settings")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Modules = Shared:WaitForChild("Modules")
local Controllers = Shared:WaitForChild("Controllers")
local WeaponsConfig = require(SettingsFolder:WaitForChild("WeaponsConfig"))
local SkinsConfig = require(SettingsFolder:WaitForChild("SkinsConfig"))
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

local armoryGui = playerGui:WaitForChild("ArmoryGui", 30)
local menuGui = playerGui:WaitForChild("MenuGui", 30)
if not armoryGui or not menuGui then
	warn("[ArmoryClient] Faltan StarterGui > ArmoryGui o MenuGui.")
	return
end

local panel = armoryGui:WaitForChild("Panel") :: GuiObject
local templates = armoryGui:WaitForChild("Templates")
local cardTemplate = templates:WaitForChild("ItemCard") :: GuiObject
local tabs = panel:WaitForChild("Tabs")
local grid = panel:WaitForChild("Grid")
local details = panel:WaitForChild("Details")
local notice = panel:FindFirstChild("Notice")
local closeButton = panel:FindFirstChild("Close")
local weaponsButton = menuGui:FindFirstChild("WeaponsButton", true) :: GuiButton?

cardTemplate.Visible = false

local TAB_ORDER = { "Weapons", "Skins" }
local currentTab = "Weapons"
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

local function equippedWeapon(): string
	local weapon = DataController.Get().Weapon
	return if type(weapon) == "string" and WeaponsConfig[weapon] then weapon else "Espada"
end

local function equippedSkin(): string
	local skin = DataController.Get().Skin
	return if type(skin) == "string" and SkinsConfig[skin] then skin else "Default"
end

type ItemInfo = { Name: string, Rarity: string, Icon: string, Tint: Color3?, Description: string, Stats: string }

local function info(id: string): ItemInfo?
	if currentTab == "Weapons" then
		local weapon = WeaponsConfig[id]
		if not weapon then
			return nil
		end
		local stats = if weapon.Kind == "Hitscan"
			then ("Damage: %d × %d · Cooldown: %.1f s"):format(weapon.Damage, weapon.Pellets or 1, weapon.Cooldown)
			elseif weapon.Kind == "Projectile" then ("Damage: up to %d in an area · Cooldown: %.1f s"):format(weapon.Damage, weapon.Cooldown)
			else ("Damage: %d · Cooldown: %.1f s"):format(weapon.Damage, weapon.Cooldown)
		return { Name = weapon.DisplayName, Rarity = weapon.Rarity, Icon = weapon.Icon, Tint = nil, Description = weapon.Description, Stats = stats }
	end
	local skin = SkinsConfig[id]
	if not skin then
		return nil
	end
	local weapon = WeaponsConfig[equippedWeapon()]
	return {
		Name = skin.Name,
		Rarity = skin.Rarity,
		Icon = weapon and weapon.Icon or "IconQuestion" --[[ placeholder (antes IconKatana) ]],
		Tint = if id == "Default" then nil else skin.Swatch,
		Description = skin.Description,
		Stats = if skin.Exclusive == "VIP" then "VIP exclusive · Works on every weapon" else "Works on every weapon",
	}
end

local function ownedIds(): { string }
	local list: { string } = {}
	if currentTab == "Weapons" then
		for id in WeaponsConfig do
			if DataController.Owns("Weapons", id) then
				table.insert(list, id)
			end
		end
	else
		for id in SkinsConfig do
			if id == "Default" or DataController.Owns("Skins", id) then
				table.insert(list, id)
			end
		end
	end
	Rarity.Sort(list, function(id)
		local item = info(id)
		return if item then item.Rarity else nil, if item then item.Name else nil
	end)
	return list
end

local function isEquipped(id: string): boolean
	return if currentTab == "Weapons" then equippedWeapon() == id else equippedSkin() == id
end

--------------------------------------------------------------------------------
-- Render
--------------------------------------------------------------------------------
local function render()
	for id, card in cards do
		local badge = card:FindFirstChild("Equipped")
		if badge and badge:IsA("GuiObject") then
			badge.Visible = isEquipped(id)
		end
		local selection = card:FindFirstChild("Selection")
		if selection and selection:IsA("GuiObject") then
			selection.Visible = id == selected
		end
	end
	for _, tabName in TAB_ORDER do
		local tab = tabs:FindFirstChild(tabName)
		if tab then
			PanelController.SetTabSelected(tab, tabName == currentTab)
		end
	end
	local item = selected and info(selected)
	if details:IsA("GuiObject") then
		details.Visible = item ~= nil
	end
	if item and selected then
		local rarity = Rarity.Get(item.Rarity)
		local icon = image(details, "Icon")
		if icon then
			icon.Image = AssetIds.Images[item.Icon] or ""
			icon.ImageColor3 = item.Tint or Color3.new(1, 1, 1)
		end
		local name = text(details, "Name")
		if name then
			name.Text = item.Name
		end
		local rarityLabel = text(details, "Rarity")
		if rarityLabel then
			rarityLabel.Text = string.upper(rarity.Name)
			rarityLabel.TextColor3 = rarity.Color
		end
		local description = text(details, "Description")
		if description then
			description.Text = item.Description
		end
		local stats = text(details, "Stats")
		if stats then
			stats.Text = item.Stats
		end
		local equipButton = details:FindFirstChild("Equip")
		local label = text(equipButton, "Label")
		if label then
			label.Text = if isEquipped(selected) then "EQUIPPED" else "EQUIP"
		end
		local sub = text(equipButton, "Sub")
		if sub then
			sub.Text = if currentTab == "Weapons" then "Your weapon for the match" else "For all your weapons"
		end
	end
	if currentTab == "Weapons" and not AbilitiesConfig.CanChangeLoadout(player) then
		setNotice("You can only change weapons in the lobby", true)
	elseif currentTab == "Weapons" then
		setNotice("Your weapon only appears in modes that give out weapons.", false)
	else
		setNotice("The skin applies to all your weapons.", false)
	end
end

local function buildCards()
	for _, card in cards do
		card:Destroy()
	end
	table.clear(cards)
	for order, id in ownedIds() do
		local item = info(id)
		if not item then
			continue
		end
		local card = cardTemplate:Clone()
		card.Name = id
		card.LayoutOrder = order
		card.Visible = true
		Rarity.StyleCard(card, item.Rarity)
		local icon = image(card, "Icon")
		if icon then
			icon.Image = AssetIds.Images[item.Icon] or ""
			icon.ImageColor3 = item.Tint or Color3.new(1, 1, 1)
		end
		local name = text(card, "Name")
		if name then
			name.Text = item.Name
		end
		if card:IsA("GuiButton") then
			UiVfxController.BindButton(card, { Hover = true })
			card.Activated:Connect(function()
				selected = id
				render()
			end)
		end
		card.Parent = grid
		cards[id] = card
	end
	selected = if currentTab == "Weapons" then equippedWeapon() else equippedSkin()
	render()
end

local function selectTab(tabName: string)
	if tabName == currentTab then
		return
	end
	currentTab = tabName
	SfxController.Play("UITab", { Group = "Ui" })
	local tab = tabs:FindFirstChild(tabName)
	if tab and tab:IsA("GuiObject") then
		UiVfxController.Burst("TabSwitch", tab, { Scale = 26 })
	end
	buildCards()
end

local function equipSelected()
	local id = selected
	local equipButton = details:FindFirstChild("Equip")
	if busy or not id or isEquipped(id) then
		return
	end
	busy = true
	local action = if currentTab == "Weapons" then "EquipWeapon" else "EquipSkin"
	local ok, success, reason = pcall(function()
		return LoadoutRemote:InvokeServer(action, id)
	end)
	busy = false
	if ok and success then
		SfxController.Play("UIEquip", { Group = "Ui" })
		local card = cards[id]
		if card then
			UiVfxController.Burst("PurchaseSuccess", card, { Scale = 26 })
		end
	else
		SfxController.Play("UIDenied", { Group = "Ui" })
		setNotice(if ok and type(reason) == "string" then reason else "Couldn't equip", true)
		if equipButton and equipButton:IsA("GuiObject") then
			UiVfxController.Shake(equipButton)
		end
	end
end

--------------------------------------------------------------------------------
-- Conexiones
--------------------------------------------------------------------------------
PanelController.Register("Armory", panel, function()
	buildCards()
end)
PanelController.LobbyOnly("Armory")

if weaponsButton then
	UiVfxController.BindButton(weaponsButton)
	weaponsButton.Activated:Connect(function()
		PanelController.Open("Armory")
	end)
end
if closeButton and closeButton:IsA("GuiButton") then
	UiVfxController.BindButton(closeButton, { Sound = false })
	closeButton.Activated:Connect(function()
		PanelController.Close("Armory")
	end)
end
for _, tabName in TAB_ORDER do
	local tab = tabs:FindFirstChild(tabName)
	if tab and tab:IsA("GuiButton") then
		UiVfxController.BindButton(tab, { Sound = false })
		tab.Activated:Connect(function()
			selectTab(tabName)
		end)
	end
end
local equipButton = details:FindFirstChild("Equip")
if equipButton and equipButton:IsA("GuiButton") then
	UiVfxController.BindButton(equipButton, { Sound = false })
	equipButton.Activated:Connect(equipSelected)
end

DataController.Changed:Connect(function()
	if PanelController.IsOpen("Armory") then
		local count = 0
		for _ in cards do
			count += 1
		end
		if count ~= #ownedIds() then
			buildCards()
		else
			render()
		end
	end
end)
