--!strict
--[[
	WeaponSlotClient
	Tipo: LocalScript
	Ruta: StarterPlayer > StarterPlayerScripts > Client > WeaponSlotClient

	Botón del arma abajo a la izquierda (como los de las habilidades). Sustituye a la
	mochila de Roblox, que queda apagada siempre:
	  · Tecla F (o clic/toque en el botón; con mando, cruceta izquierda) saca o guarda
	    el arma que te dio el modo.
	  · Sale solo si tienes un arma. Icono, nombre y color de la rareza (o de la skin) vienen
	    de los atributos Item* de la Tool (WeaponService).
	  · Con el arma en la mano el botón brilla; al sacarla suena, sale un anillo y aparece
	    su nombre encima.
	  · Enfriamiento: una sombra baja por el botón (atributos CooldownEnds / CooldownTime
	    que pone WeaponClient en la Tool).

	GUI en StarterGui > HudGui > WeaponSlot (editable en Studio; mismo estilo que los
	botones de AbilityBar): Icon, Cooldown, Countdown, Key, Label, Glow (opcional)

	En móvil el botón del HUD se oculta y el arma es un botón táctil de Roblox (como el de
	correr) con su icono y la cuenta atrás; lo coloca PlatformControlsClient. Con mando la
	insignia enseña el botón de la cruceta (InputController.ApplyBadge).
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local StarterGui = game:GetService("StarterGui")
local ContextActionService = game:GetService("ContextActionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SettingsFolder = ReplicatedStorage:WaitForChild("Settings")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Modules = Shared:WaitForChild("Modules")
local Controllers = Shared:WaitForChild("Controllers")
local AssetIds = require(Modules:WaitForChild("AssetIds"))
local Rarity = require(SettingsFolder:WaitForChild("RarityConfig"))
local SfxController = require(Controllers:WaitForChild("SfxController"))
local UiVfxController = require(Controllers:WaitForChild("UiVfxController"))
local PanelController = require(Controllers:WaitForChild("PanelController"))
local InputController = require(Controllers:WaitForChild("InputController"))

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local hud = playerGui:WaitForChild("HudGui", 30)
local slot = hud and hud:WaitForChild("WeaponSlot", 10)
if not slot or not slot:IsA("GuiButton") then
	warn("[WeaponSlotClient] Falta StarterGui > HudGui > WeaponSlot.")
	return
end
local button = slot :: GuiButton

local ACTION = "EquipWeapon"
local KEYS = { Enum.KeyCode.F, Enum.KeyCode.DPadLeft }

local icon = button:FindFirstChild("Icon")
local cooldown = button:FindFirstChild("Cooldown")
local countdown = button:FindFirstChild("Countdown")
local label = button:FindFirstChild("Label")
local key = button:FindFirstChild("Key")
local cooldownSize = if cooldown and cooldown:IsA("GuiObject") then cooldown.Size else UDim2.fromScale(1, 1)
local stroke = button:FindFirstChild("Equipped") or button:FindFirstChildOfClass("UIStroke")
-- Grosor de la plantilla. El borde va en ScaledSize (proporción del botón): un grosor
-- fijo en píxeles (3) lo convertía en un círculo gigante que tapaba media pantalla
local baseThickness = if stroke and stroke:IsA("UIStroke") then stroke.Thickness else 0.04
if baseThickness >= 1 then
	baseThickness = 0.04 -- plantilla ya estropeada: vuelve al grosor normal
end

local character: Model? = nil
local weapon: Tool? = nil
local wasEquipped = false
local touchBound = false
local touchTitle: string? = nil

-- La mochila de Roblox, siempre apagada (puede tardar en dejarse)
task.spawn(function()
	for _ = 1, 30 do
		if pcall(function()
			StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Backpack, false)
		end) then
			break
		end
		task.wait(0.5)
	end
end)

local function rarityColor(tool: Tool): Color3
	local custom = tool:GetAttribute("ItemColor")
	if typeof(custom) == "Color3" then
		return custom
	end
	local id = tool:GetAttribute("ItemSkinRarity") or tool:GetAttribute("ItemRarity")
	return Rarity.Get(if type(id) == "string" then id else nil).Color
end

local function displayName(tool: Tool): string
	local name = tool:GetAttribute("ItemName")
	return if type(name) == "string" and name ~= "" then name else tool.Name
end

local function isEquipped(): boolean
	return weapon ~= nil and character ~= nil and weapon.Parent == character
end

-- El arma que tenga el jugador (en la mochila o en la mano)
local function findWeapon(): Tool?
	local backpack = player:FindFirstChildOfClass("Backpack")
	for _, container in { character, backpack } do
		if container then
			for _, item in container:GetChildren() do
				if item:IsA("Tool") then
					return item
				end
			end
		end
	end
	return nil
end

local onAction: (string, Enum.UserInputState, InputObject) -> Enum.ContextActionResult

-- Táctil: botón de Roblox con el icono del arma (solo si tienes arma)
local function bindAction()
	if not onAction then
		return -- aún cargando el script
	end
	local touch = InputController.GetMode() == "Touch" and weapon ~= nil
	ContextActionService:BindAction(ACTION, onAction, touch, table.unpack(KEYS))
	touchBound = touch
	touchTitle = nil
	if touch and weapon then
		ContextActionService:SetTitle(ACTION, displayName(weapon))
		local iconKey = weapon:GetAttribute("ItemIcon")
		local image = if type(iconKey) == "string" and AssetIds.Images[iconKey] then AssetIds.Images[iconKey] else weapon.TextureId
		if image ~= "" then
			ContextActionService:SetImage(ACTION, image)
		end
	end
end

local function render()
	weapon = findWeapon()
	local touch = InputController.GetMode() == "Touch"
	button.Visible = weapon ~= nil and not touch
	if touchBound ~= (touch and weapon ~= nil) then
		bindAction()
	end
	local tool = weapon
	if not tool then
		wasEquipped = false
		return
	end
	if icon and icon:IsA("ImageLabel") then
		local iconKey = tool:GetAttribute("ItemIcon")
		icon.Image = if type(iconKey) == "string" and AssetIds.Images[iconKey] then AssetIds.Images[iconKey] else tool.TextureId
	end
	if label and label:IsA("TextLabel") then
		label.Text = displayName(tool)
	end
	if key and key:IsA("TextLabel") then
		InputController.ApplyBadge(key, KEYS[1], KEYS[2])
	end
	local equipped = isEquipped()
	if stroke and stroke:IsA("UIStroke") then
		stroke.Color = if equipped then Color3.fromRGB(255, 226, 92) else rarityColor(tool)
		stroke.Thickness = if equipped then baseThickness * 1.35 else baseThickness
	end
	-- Arma guardada/devuelta sola por un dash o slide (DashController): sin sonido ni efecto
	local automatic = character ~= nil and character:GetAttribute("WeaponStashed") == true
	if automatic then
		wasEquipped = equipped
		return
	end
	if equipped and not wasEquipped then
		SfxController.Play("HotbarEquip", { Group = "Ui" })
		UiVfxController.Ring(button, rarityColor(tool))
		UiVfxController.Pop(button, 0.15)
	elseif not equipped and wasEquipped then
		SfxController.Play("HotbarUnequip", { Group = "Ui" })
	end
	wasEquipped = equipped
end

local function toggle()
	local tool = weapon
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not tool or not humanoid or humanoid.Health <= 0 then
		return
	end
	if isEquipped() then
		humanoid:UnequipTools()
	else
		humanoid:EquipTool(tool)
	end
end

local function watch(container: Instance)
	container.ChildAdded:Connect(function(item)
		if item:IsA("Tool") then
			task.defer(render)
		end
	end)
	container.ChildRemoved:Connect(function(item)
		if item:IsA("Tool") then
			task.defer(render)
		end
	end)
end

local function onCharacter(newCharacter: Model)
	character = newCharacter
	wasEquipped = false
	watch(newCharacter)
	local backpack = player:WaitForChild("Backpack", 10)
	if backpack then
		watch(backpack)
	end
	render()
end

if player.Character then
	task.spawn(onCharacter, player.Character)
end
player.CharacterAdded:Connect(onCharacter)

button:SetAttribute("UiFx", false) -- su efecto lo pone este script al sacar el arma
button.Activated:Connect(toggle)

onAction = function(_, state, input)
	if state ~= Enum.UserInputState.Begin or not weapon then
		return Enum.ContextActionResult.Pass
	end
	-- Con un panel abierto el teclado es del panel
	if input.UserInputType == Enum.UserInputType.Keyboard and PanelController.AnyOpen() then
		return Enum.ContextActionResult.Pass
	end
	toggle()
	return Enum.ContextActionResult.Sink
end
bindAction()
InputController.Changed:Connect(function()
	touchBound = not touchBound -- fuerza a volver a enlazar
	render()
end)

-- Sombra de enfriamiento del arma
RunService.RenderStepped:Connect(function()
	local tool = weapon
	if not tool or not button.Visible then
		return
	end
	local ends = tool:GetAttribute("CooldownEnds")
	local total = tool:GetAttribute("CooldownTime")
	local left = if type(ends) == "number" then ends - os.clock() else 0
	local active = left > 0 and type(total) == "number" and total > 0
	if cooldown and cooldown:IsA("GuiObject") then
		cooldown.Visible = active
		if active then
			local ratio = math.clamp(left / (total :: number), 0, 1)
			cooldown.Size = UDim2.new(cooldownSize.X.Scale, cooldownSize.X.Offset, cooldownSize.Y.Scale * ratio, cooldownSize.Y.Offset * ratio)
		end
	end
	if countdown and countdown:IsA("TextLabel") then
		countdown.Text = if active and left >= 1 then tostring(math.ceil(left)) else ""
	end
end)

-- Táctil: la cuenta atrás del arma en el título de su botón
RunService.Heartbeat:Connect(function()
	local tool = weapon
	if not touchBound or not tool then
		return
	end
	local ends = tool:GetAttribute("CooldownEnds")
	local left = if type(ends) == "number" then ends - os.clock() else 0
	local title = if left >= 1 then tostring(math.ceil(left)) else displayName(tool)
	if title ~= touchTitle then
		touchTitle = title
		ContextActionService:SetTitle(ACTION, title)
	end
end)

render()
