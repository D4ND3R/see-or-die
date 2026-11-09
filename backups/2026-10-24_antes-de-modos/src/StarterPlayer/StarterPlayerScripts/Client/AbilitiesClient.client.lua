--!strict
--[[
	AbilitiesClient
	Tipo: LocalScript
	Ruta: StarterPlayer > StarterPlayerScripts > Client > AbilitiesClient

	Habilidades equipadas (AbilitiesConfig) y silbido:
	  · E / B (mando) / botón táctil → habilidad general equipada.
	  · Q / X (mando) / botón táctil → habilidad de tu rol (superviviente o ciego), solo
	    durante la partida.
	  · F / Y (mando) / botón táctil → silbar. Los supervivientes están obligados a silbar
	    cada GameplayConfig.Whistle.ForcedInterval segundos: si no lo hacen, el servidor
	    silba por ellos (aquí solo se muestra la cuenta atrás).

	Cada habilidad se aplica al instante en local (impulso, eco, efectos) y se avisa al
	servidor (AbilityService), que valida el cooldown y hace lo que le toca.

	HUD: StarterGui > HudGui > AbilityBar (GeneralSlot, RoleSlot, WhistleSlot) y
	ForcedWhistle. Cada ranura tiene Icon, Key, Label, Cooldown (se encoge de arriba
	abajo) y Countdown. Se puede editar en Studio; el script solo cambia imágenes, textos,
	visibilidad y el tamaño de Cooldown.
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ContextActionService = game:GetService("ContextActionService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Modules = Shared:WaitForChild("Modules")
local Controllers = Shared:WaitForChild("Controllers")
local GameplayConfig = require(Modules:WaitForChild("GameplayConfig"))
local AbilitiesConfig = require(Modules:WaitForChild("AbilitiesConfig"))
local AssetIds = require(Modules:WaitForChild("AssetIds"))
local BlindVision = require(Modules:WaitForChild("BlindVision"))
local SfxController = require(Controllers:WaitForChild("SfxController"))
local VfxController = require(Controllers:WaitForChild("VfxController"))
local UiVfxController = require(Controllers:WaitForChild("UiVfxController"))
local AbilityRemote = Shared:WaitForChild("Remotes"):WaitForChild("AbilityRemote") :: RemoteEvent

local player = Players.LocalPlayer
local whistle = GameplayConfig.Whistle

local ACTIONS: { [string]: string } = {
	General = "AbilityGeneral",
	Role = "AbilityRole",
	Whistle = "GameWhistle",
}
local READY_FLASH_MIN_COOLDOWN = 3 -- solo se avisa de "lista" si el cooldown era largo

-- DashController del sistema de movimiento (mismo módulo gracias a la caché de require)
local dashController: any = nil
task.spawn(function()
	local playerScripts = player:WaitForChild("PlayerScripts")
	local controller = playerScripts:WaitForChild("CustomMovementController", 30)
	local movementModules = controller and controller:WaitForChild("Modules", 10)
	local module = movementModules and movementModules:WaitForChild("DashController", 10)
	if module and module:IsA("ModuleScript") then
		dashController = require(module) :: any
	end
end)

--------------------------------------------------------------------------------
-- Estado
--------------------------------------------------------------------------------
local readyAt: { [string]: number } = {} -- abilityId (o "Whistle") -> os.clock() en que vuelve a estar lista

local function getCharacterParts(): (Model?, Humanoid?, BasePart?)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if character and humanoid and humanoid.Health > 0 and root and root:IsA("BasePart") then
		return character, humanoid, root
	end
	return nil, nil, nil
end

local function remaining(key: string): number
	return math.max(0, (readyAt[key] or 0) - os.clock())
end

-- Habilidad de cada ranura del HUD ("General" / "Role") en este momento.
local function abilityFor(slotName: string): string?
	if slotName == "General" then
		return AbilitiesConfig.GetEquipped(player, "General")
	end
	local roleSlot = AbilitiesConfig.GetRoleSlot(player)
	return if roleSlot then AbilitiesConfig.GetEquipped(player, roleSlot) else nil
end

--------------------------------------------------------------------------------
-- Efectos de cada habilidad en el cliente. Devuelven (ok, argumento para el servidor).
--------------------------------------------------------------------------------
local function aimPoint(root: BasePart, range: number): Vector3
	local camera = workspace.CurrentCamera
	local origin = root.Position
	local direction = root.CFrame.LookVector * range
	if camera then
		local screenPoint = if UserInputService.MouseBehavior == Enum.MouseBehavior.LockCenter
			then camera.ViewportSize / 2
			else UserInputService:GetMouseLocation()
		local ray = camera:ViewportPointToRay(screenPoint.X, screenPoint.Y)
		origin = ray.Origin
		direction = ray.Direction * (range + (camera.CFrame.Position - root.Position).Magnitude)
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { player.Character :: Instance }
	local hit = workspace:Raycast(origin, direction, params)
	local point = if hit then hit.Position else origin + direction
	local offset = point - root.Position
	if offset.Magnitude > range then
		point = root.Position + offset.Unit * range
	end
	return point
end

type ClientHandler = (ability: any, root: BasePart) -> (boolean, any)

local HANDLERS: { [string]: ClientHandler } = {
	Dash = function()
		if not dashController then
			return false, nil
		end
		return dashController.TryDash()
	end,
	Leap = function(ability)
		if not dashController then
			return false, nil
		end
		local ok = dashController.TryDash({
			Speed = ability.Forward,
			Duration = ability.Duration,
			EndSpeedFraction = 0.8,
			Vertical = ability.Vertical,
			Animation = false,
			FieldOfViewKick = 6,
		})
		return ok, nil
	end,
	Adrenaline = function()
		return true, nil
	end,
	Decoy = function(ability, root)
		local point = aimPoint(root, ability.Range)
		VfxController.Play("WhistlePing", point)
		return true, point
	end,
	Stealth = function()
		return true, nil
	end,
	Shield = function()
		return true, nil
	end,
	Echo = function(ability)
		return BlindVision.Pulse(ability.Range), nil
	end,
	Reveal = function(ability)
		return BlindVision.RevealAll(ability.Range, ability.Duration), nil
	end,
	Lunge = function(ability)
		if not dashController then
			return false, nil
		end
		return dashController.TryDash({
			Speed = ability.Speed,
			Duration = ability.Duration,
			ForwardOnly = true,
			FieldOfViewKick = 16,
		})
	end,
}

--------------------------------------------------------------------------------
-- HUD
--------------------------------------------------------------------------------
type Slot = {
	Frame: GuiObject,
	Icon: ImageLabel?,
	Key: TextLabel?,
	Label: TextLabel?,
	Cooldown: GuiObject?,
	CooldownSize: UDim2,
	Countdown: TextLabel?,
	Shown: string?, -- habilidad que muestra ahora
	WasCooling: boolean,
}

local playerGui = player:WaitForChild("PlayerGui")
local hud = playerGui:WaitForChild("HudGui", 30)
local abilityBar = hud and hud:WaitForChild("AbilityBar", 5)
local forcedWhistle = hud and hud:FindFirstChild("ForcedWhistle")
local forcedText = forcedWhistle and forcedWhistle:FindFirstChild("Text", true)
local slots: { [string]: Slot } = {}
local stopForcedPulse: (() -> ())? = nil
local warnedThisCycle = false

local function findText(parent: Instance, name: string): TextLabel?
	local found = parent:FindFirstChild(name)
	return if found and found:IsA("TextLabel") then found else nil
end

local function makeSlot(name: string): Slot?
	local frame = abilityBar and abilityBar:FindFirstChild(name)
	if not frame or not frame:IsA("GuiObject") then
		return nil
	end
	local icon = frame:FindFirstChild("Icon")
	local cooldown = frame:FindFirstChild("Cooldown")
	return {
		Frame = frame,
		Icon = if icon and icon:IsA("ImageLabel") then icon else nil,
		Key = findText(frame, "Key"),
		Label = findText(frame, "Label"),
		Cooldown = if cooldown and cooldown:IsA("GuiObject") then cooldown else nil,
		CooldownSize = if cooldown and cooldown:IsA("GuiObject") then cooldown.Size else UDim2.fromScale(1, 1),
		Countdown = findText(frame, "Countdown"),
		Shown = nil,
		WasCooling = false,
	}
end

if abilityBar then
	slots.General = makeSlot("GeneralSlot") :: Slot
	slots.Role = makeSlot("RoleSlot") :: Slot
	slots.Whistle = makeSlot("WhistleSlot") :: Slot
else
	warn("[AbilitiesClient] Falta StarterGui > HudGui > AbilityBar: las habilidades funcionan pero sin HUD.")
end

local function keyText(keys: { Enum.KeyCode }): string
	local first = keys[1]
	return if first then UserInputService:GetStringForKeyCode(first) or first.Name else ""
end

local function setSlotContent(slot: Slot?, iconKey: string?, label: string, key: string)
	if not slot then
		return
	end
	if slot.Icon then
		slot.Icon.Image = if iconKey then (AssetIds.Images :: any)[iconKey] or "" else ""
	end
	if slot.Label then
		slot.Label.Text = label
	end
	if slot.Key then
		slot.Key.Text = key
	end
end

local function slotNameForAction(actionName: string): string
	for name, action in ACTIONS do
		if action == actionName then
			return name
		end
	end
	return ""
end

local function denied(slotName: string)
	SfxController.Play("UIDenied", { Group = "Ui" })
	local slot = slots[slotName]
	if slot then
		UiVfxController.Shake(slot.Frame)
	end
end

--------------------------------------------------------------------------------
-- Uso
--------------------------------------------------------------------------------
local function useAbility(slotName: string)
	local abilityId = abilityFor(slotName)
	local ability = abilityId and AbilitiesConfig.Abilities[abilityId]
	local handler = abilityId and HANDLERS[abilityId]
	local _, _, root = getCharacterParts()
	if not abilityId or not ability or not handler or not root then
		return
	end
	if remaining(abilityId) > 0 then
		denied(slotName)
		return
	end
	local ok, argument = handler(ability, root)
	if not ok then
		return
	end
	readyAt[abilityId] = os.clock() + ability.Cooldown
	AbilityRemote:FireServer("Use", abilityId, argument)
	if ability.Sound then
		SfxController.PlayAt(ability.Sound, root)
	end
	if ability.Vfx then
		-- "Back": la estela sale hacia atrás del impulso
		local direction = if ability.VfxDirection == "Back" then -root.CFrame.LookVector else nil
		VfxController.Play(ability.Vfx, root, { Follow = true, Direction = direction })
	end
	local slot = slots[slotName]
	if slot then
		UiVfxController.Pop(slot.Frame)
	end
end

local function useWhistle()
	local character, _, root = getCharacterParts()
	if not whistle.Enabled or not character or not root then
		return
	end
	if remaining("Whistle") > 0 then
		denied("Whistle")
		return
	end
	readyAt.Whistle = os.clock() + whistle.Cooldown
	AbilityRemote:FireServer("Whistle")
	SfxController.PlayAt(whistle.Sound, root)
	local head = character:FindFirstChild("Head")
	VfxController.Play(whistle.Vfx, if head and head:IsA("BasePart") then head else root, { Follow = true })
	local slot = slots.Whistle
	if slot then
		UiVfxController.Pop(slot.Frame)
	end
end

local function onAction(actionName: string, state: Enum.UserInputState, _input: InputObject)
	if state ~= Enum.UserInputState.Begin then
		return Enum.ContextActionResult.Pass
	end
	if actionName == ACTIONS.Whistle then
		useWhistle()
	else
		useAbility(slotNameForAction(actionName))
	end
	return Enum.ContextActionResult.Sink
end

local function bind(actionName: string, keys: { Enum.KeyCode }, gamepadKeys: { Enum.KeyCode }, title: string)
	local all = table.clone(keys)
	for _, keyCode in gamepadKeys do
		table.insert(all, keyCode)
	end
	ContextActionService:BindAction(actionName, onAction, true, table.unpack(all))
	ContextActionService:SetTitle(actionName, title)
end

-- Vuelve a enlazar teclas, títulos táctiles y el contenido del HUD cuando cambia el
-- inventario equipado, el rol o el estado del jugador.
local function refresh()
	local generalSlot = AbilitiesConfig.Slots.General
	local generalId = abilityFor("General") :: string
	local general = AbilitiesConfig.Abilities[generalId]
	bind(ACTIONS.General, generalSlot.Keys, generalSlot.GamepadKeys, general.Name)
	setSlotContent(slots.General, general.Icon, general.Name, keyText(generalSlot.Keys))

	local roleSlotName = AbilitiesConfig.GetRoleSlot(player)
	local roleId = abilityFor("Role")
	local role = roleId and AbilitiesConfig.Abilities[roleId]
	if roleSlotName and role then
		local roleSlot = AbilitiesConfig.Slots[roleSlotName]
		bind(ACTIONS.Role, roleSlot.Keys, roleSlot.GamepadKeys, role.Name)
		setSlotContent(slots.Role, role.Icon, role.Name, keyText(roleSlot.Keys))
	else
		ContextActionService:UnbindAction(ACTIONS.Role)
	end

	local canWhistle = whistle.Enabled and player:GetAttribute("Blind") ~= true
	if canWhistle then
		bind(ACTIONS.Whistle, whistle.Keys, whistle.GamepadKeys, "Silbar")
		setSlotContent(slots.Whistle, "IconWhistle", "Silbar", keyText(whistle.Keys))
	else
		ContextActionService:UnbindAction(ACTIONS.Whistle)
	end

	if slots.General then
		slots.General.Shown = generalId
	end
	if slots.Role then
		slots.Role.Shown = if roleSlotName then roleId else nil
		slots.Role.Frame.Visible = roleSlotName ~= nil
	end
	if slots.Whistle then
		slots.Whistle.Shown = if canWhistle then "Whistle" else nil
		slots.Whistle.Frame.Visible = canWhistle
	end
end

local refreshQueued = false
local function queueRefresh()
	if refreshQueued then
		return
	end
	refreshQueued = true
	task.defer(function()
		refreshQueued = false
		refresh()
	end)
end

for slot in AbilitiesConfig.Slots do
	player:GetAttributeChangedSignal(AbilitiesConfig.AttributeFor(slot)):Connect(queueRefresh)
end
for _, attribute in { "Role", "Status", "Alive", "Blind" } do
	player:GetAttributeChangedSignal(attribute):Connect(queueRefresh)
end
refresh()

-- Clic o toque en una ranura del HUD también la activa
for name, slot in slots do
	if slot.Frame:IsA("GuiButton") then
		slot.Frame.Activated:Connect(function()
			if name == "Whistle" then
				useWhistle()
			else
				useAbility(name)
			end
		end)
	end
end

--------------------------------------------------------------------------------
-- Cooldowns y silbido obligatorio en el HUD
--------------------------------------------------------------------------------
local function totalCooldown(key: string): number
	if key == "Whistle" then
		return whistle.Cooldown
	end
	local ability = AbilitiesConfig.Abilities[key]
	return if ability then ability.Cooldown else 1
end

local function updateForcedWhistle()
	if not forcedWhistle or not forcedWhistle:IsA("GuiObject") then
		return
	end
	local deadline = player:GetAttribute(whistle.DeadlineAttribute)
	if type(deadline) ~= "number" then
		forcedWhistle.Visible = false
		if stopForcedPulse then
			stopForcedPulse()
			stopForcedPulse = nil
		end
		return
	end
	local left = math.max(0, deadline - workspace:GetServerTimeNow())
	forcedWhistle.Visible = true
	if forcedText and forcedText:IsA("TextLabel") then
		forcedText.Text = ("SILBIDO EN %ds"):format(math.ceil(left))
	end
	local warning = left <= whistle.WarningTime
	if warning and not stopForcedPulse then
		stopForcedPulse = UiVfxController.Pulse(forcedWhistle)
	elseif not warning and stopForcedPulse then
		stopForcedPulse()
		stopForcedPulse = nil
	end
	if warning and not warnedThisCycle then
		warnedThisCycle = true
		SfxController.Play("WhistleWarning", { Group = "Ui" })
	elseif not warning then
		warnedThisCycle = false
	end
end

RunService.RenderStepped:Connect(function()
	for _, slot in slots do
		local key = slot.Shown
		if not key then
			continue
		end
		local left = remaining(key)
		local cooling = left > 0
		if slot.Cooldown then
			-- Se encoge en vertical desde el tamaño que tenga en Studio
			local ratio = math.clamp(left / math.max(totalCooldown(key), 0.01), 0, 1)
			local base = slot.CooldownSize
			slot.Cooldown.Visible = cooling
			slot.Cooldown.Size = UDim2.new(base.X.Scale, base.X.Offset, base.Y.Scale * ratio, base.Y.Offset * ratio)
		end
		if slot.Countdown then
			slot.Countdown.Text = if cooling then tostring(math.ceil(left)) else ""
		end
		if slot.WasCooling and not cooling and totalCooldown(key) >= READY_FLASH_MIN_COOLDOWN then
			UiVfxController.Burst("AbilityReady", slot.Frame, { Scale = 20 })
			SfxController.Play("UIReady", { Group = "Ui" })
		end
		slot.WasCooling = cooling
	end
	updateForcedWhistle()
end)
