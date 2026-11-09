--!strict
--[[
	AbilitiesClient
	Tipo: LocalScript
	Ruta: StarterPlayer > StarterPlayerScripts > Client > AbilitiesClient

	Teclas de la partida:
	  · E / B (mando) → dash (parte del movimiento: gasta energía y tiene cooldown).
	  · Q, R, T / X, R1, L1 → habilidades de tu rol en el orden en que las equipaste
	    (2, o 3 con el pase). Las del juggernaut las impone el modo.
	  · Silbido: automático cada 30 s para los supervivientes (GameplayConfig.Whistle;
	    lo hace el servidor, AbilityService). Sin tecla: aquí solo se muestra la cuenta
	    atrás (HudGui > ForcedWhistle).
	  · Autodestrucción: se pulsa una vez y carga 5 s (no se puede cancelar).

	Cada habilidad se aplica al instante en local (impulsos, gancho, parpadeo, eco) y se
	avisa al servidor (AbilityService), que valida el cooldown y hace lo que le toca.
	Aturdido o inmovilizado no puedes usar nada.

	En móvil el dash, las habilidades y el silbido son botones táctiles de Roblox (como el
	de correr), colocados a la derecha por PlatformControlsClient, con el icono de la
	habilidad y la cuenta atrás del enfriamiento; la barra del HUD se oculta. Las de mantener
	(autodestrucción) se mantienen pulsadas con el dedo. Con mando, las insignias de las
	ranuras enseñan el botón del mando que estás usando (InputController.ApplyBadge).

	HUD: StarterGui > HudGui > AbilityBar (DashSlot, Slot1, Slot2, Slot3) y ForcedWhistle
	(cuenta atrás del silbido automático). Slide: tecla C / Y, sin ranura (en táctil, botón
	de ContextActionService). Cada ranura: Icon, Key, Label, Cooldown (se encoge), Countdown, Hold
	(se llena al mantener). Editable en Studio: el script solo cambia textos, imágenes,
	visibilidad y tamaños.
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ContextActionService = game:GetService("ContextActionService")
local UserInputService = game:GetService("UserInputService")
local SettingsFolder = game:GetService("ReplicatedStorage"):WaitForChild("Settings")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Modules = Shared:WaitForChild("Modules")
local Controllers = Shared:WaitForChild("Controllers")
local GameplayConfig = require(SettingsFolder:WaitForChild("GameplayConfig"))
local AbilitiesConfig = require(SettingsFolder:WaitForChild("AbilitiesConfig"))
local AssetIds = require(Modules:WaitForChild("AssetIds"))
local BlindVision = require(Modules:WaitForChild("BlindVision"))
local MovementConfig = require(SettingsFolder:WaitForChild("MovementConfig"))
local DataController = require(Controllers:WaitForChild("DataController"))
local SfxController = require(Controllers:WaitForChild("SfxController"))
local VfxController = require(Controllers:WaitForChild("VfxController"))
local UiVfxController = require(Controllers:WaitForChild("UiVfxController"))
local PanelController = require(Controllers:WaitForChild("PanelController"))
local InputController = require(Controllers:WaitForChild("InputController"))
local GroundFx = require(Controllers:WaitForChild("GroundFx"))
local CameraShake = require(Controllers:WaitForChild("CameraShake"))
local AbilityRemote = Shared:WaitForChild("Remotes"):WaitForChild("AbilityRemote") :: RemoteEvent

local player = Players.LocalPlayer
local whistle = GameplayConfig.Whistle
local dashSettings = MovementConfig.Dash
local slideSettings = MovementConfig.Slide

local SLOT_ACTIONS = { "AbilitySlot1", "AbilitySlot2", "AbilitySlot3" }
local DASH_ACTION = "MovementDash"
local WHISTLE_ACTION = "GameWhistle"
local SLIDE_ACTION = "MovementSlide"
-- Acción de cada ranura (para el título de su botón táctil)
local SLOT_ACTION_OF = {
	DashSlot = DASH_ACTION,
	WhistleSlot = WHISTLE_ACTION,
	Slot1 = SLOT_ACTIONS[1],
	Slot2 = SLOT_ACTIONS[2],
	Slot3 = SLOT_ACTIONS[3],
}
local READY_FLASH_MIN_COOLDOWN = 3

-- Módulos del sistema de movimiento (mismo módulo gracias a la caché de require)
local dashController: any = nil
local animationController: any = nil
task.spawn(function()
	local playerScripts = player:WaitForChild("PlayerScripts")
	local controller = playerScripts:WaitForChild("CustomMovementController", 30)
	local movementModules = controller and controller:WaitForChild("Modules", 10)
	if not movementModules then
		return
	end
	local dash = movementModules:WaitForChild("DashController", 10)
	if dash and dash:IsA("ModuleScript") then
		dashController = require(dash) :: any
	end
	local animation = movementModules:WaitForChild("AnimatorModule", 10)
	if animation and animation:IsA("ModuleScript") then
		animationController = require(animation) :: any
	end
end)

--------------------------------------------------------------------------------
-- Estado
--------------------------------------------------------------------------------
local readyAt: { [string]: number } = {}
local active: { string } = {} -- habilidades de Slot1..Slot3 ahora mismo
local holding: { Ability: string, Started: number }? = nil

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

local function isImmobilized(character: Model): boolean
	if character:GetAttribute("MovementLocked") == true or character:GetAttribute("Frozen") == true then
		return true
	end
	local stunnedUntil = character:GetAttribute("StunnedUntil")
	return type(stunnedUntil) == "number" and workspace:GetServerTimeNow() < stunnedUntil
end

--------------------------------------------------------------------------------
-- Apuntar
--------------------------------------------------------------------------------
local function aimRay(root: BasePart, range: number): (Vector3, Vector3, RaycastResult?)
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
	return origin, direction, hit
end

local function aimPoint(root: BasePart, range: number): Vector3
	local origin, direction, hit = aimRay(root, range)
	local point = if hit then hit.Position else origin + direction
	local offset = point - root.Position
	if offset.Magnitude > range then
		point = root.Position + offset.Unit * range
	end
	return point
end

--------------------------------------------------------------------------------
-- Efectos de cada habilidad en el cliente. Devuelven (ok, argumento para el servidor).
--------------------------------------------------------------------------------
type ClientHandler = (ability: any, root: BasePart, character: Model) -> (boolean, any)

local grappleConnection: RBXScriptConnection? = nil

local function stopGrapple()
	if grappleConnection then
		grappleConnection:Disconnect()
		grappleConnection = nil
	end
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if root then
		local constraint = root:FindFirstChild("GrapplePull")
		if constraint then
			constraint:Destroy()
		end
		local attachment = root:FindFirstChild("GrapplePullAttachment")
		if attachment then
			attachment:Destroy()
		end
	end
end

local HANDLERS: { [string]: ClientHandler } = {
	Decoy = function(ability, root)
		local point = aimPoint(root, ability.Range)
		VfxController.Play("WhistlePing", point)
		return true, point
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
	Grapple = function(ability, root, character)
		local _, _, hit = aimRay(root, ability.Range)
		if not hit or (hit.Position - root.Position).Magnitude > ability.Range then
			return false, nil
		end
		local target = hit.Position
		stopGrapple()
		local attachment = Instance.new("Attachment")
		attachment.Name = "GrapplePullAttachment"
		attachment.Parent = root
		local constraint = Instance.new("LinearVelocity")
		constraint.Name = "GrapplePull"
		constraint.Attachment0 = attachment
		constraint.MaxForce = root.AssemblyMass * 3000
		constraint.RelativeTo = Enum.ActuatorRelativeTo.World
		constraint.Parent = root
		local started = os.clock()
		grappleConnection = RunService.Heartbeat:Connect(function()
			local offset = target - root.Position
			if not character.Parent or offset.Magnitude < 4 or os.clock() - started > ability.MaxTime then
				stopGrapple()
				return
			end
			constraint.VectorVelocity = offset.Unit * ability.PullSpeed
		end)
		return true, target
	end,
	Blink = function(ability, root, character)
		local humanoid = character:FindFirstChildOfClass("Humanoid")
		local direction = if humanoid and humanoid.MoveDirection.Magnitude > 0.1 then humanoid.MoveDirection.Unit else root.CFrame.LookVector
		direction = Vector3.new(direction.X, 0, direction.Z)
		if direction.Magnitude < 0.1 then
			return false, nil
		end
		direction = direction.Unit
		local params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Exclude
		params.FilterDescendantsInstances = { character }
		params.RespectCanCollide = true
		local distance = ability.Distance
		local hit = workspace:Raycast(root.Position, direction * distance, params)
		if hit then
			distance = math.max(0, (hit.Position - root.Position).Magnitude - 2)
		end
		if distance < 3 then
			return false, nil
		end
		local target = root.Position + direction * distance
		VfxController.Play("PortalTravel", root.Position)
		root.CFrame = CFrame.new(target) * (root.CFrame - root.Position)
		VfxController.Play("PortalTravel", target)
		return true, target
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
	Reveal = function(ability)
		return BlindVision.RevealAll(ability.Range, ability.Duration), nil
	end,
	Parry = function()
		-- Hora del servidor al pulsar: la ventana del parry cuenta desde aquí
		return true, workspace:GetServerTimeNow()
	end,
	Heal = function(_ability, _root, character)
		local humanoid = character:FindFirstChildOfClass("Humanoid")
		return humanoid ~= nil and humanoid.Health < humanoid.MaxHealth, nil
	end,
}

local function defaultHandler(_ability: any, _root: BasePart, _character: Model): (boolean, any)
	return true, nil
end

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
	Hold: GuiObject?,
	HoldSize: UDim2,
	Shown: string?, -- habilidad (o "Dash"/"Whistle") que muestra ahora
	Total: number,
	WasCooling: boolean,
}

local playerGui = player:WaitForChild("PlayerGui")
local hud = playerGui:WaitForChild("HudGui", 30)
local abilityBar = hud and hud:WaitForChild("AbilityBar", 5)
-- Aviso del silbido: texto pequeño debajo del tiempo (RoundGui > Top > Status)
local roundGui = playerGui:WaitForChild("RoundGui", 10)
local forcedWhistle = (hud and hud:FindFirstChild("ForcedWhistle"))
	or (roundGui and roundGui:FindFirstChild("ForcedWhistle", true))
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
	local hold = frame:FindFirstChild("Hold")
	return {
		Frame = frame,
		Icon = if icon and icon:IsA("ImageLabel") then icon else nil,
		Key = findText(frame, "Key"),
		Label = findText(frame, "Label"),
		Cooldown = if cooldown and cooldown:IsA("GuiObject") then cooldown else nil,
		CooldownSize = if cooldown and cooldown:IsA("GuiObject") then cooldown.Size else UDim2.fromScale(1, 1),
		Countdown = findText(frame, "Countdown"),
		Hold = if hold and hold:IsA("GuiObject") then hold else nil,
		HoldSize = if hold and hold:IsA("GuiObject") then hold.Size else UDim2.fromScale(1, 1),
		Shown = nil,
		Total = 1,
		WasCooling = false,
	}
end

if abilityBar then
	for _, name in { "DashSlot", "Slot1", "Slot2", "Slot3", "WhistleSlot" } do -- WhistleSlot solo si vuelve el silbido manual
		local slot = makeSlot(name)
		if slot then
			slots[name] = slot
			if slot.Hold then
				slot.Hold.Visible = false
			end
		end
	end
else
	warn("[AbilitiesClient] Falta StarterGui > HudGui > AbilityBar: las habilidades funcionan pero sin HUD.")
end

-- Texto de la tecla según el dispositivo ("" en táctil: la ranura se toca)
local function keyText(key: Enum.KeyCode?, gamepadKey: Enum.KeyCode?): string
	return InputController.KeyLabel(key, gamepadKey)
end

-- key = { tecla, botón del mando } o nil
local function setSlot(slotName: string, shown: string?, iconKey: string?, label: string, key: { any }?, total: number)
	local slot = slots[slotName]
	if not slot then
		return
	end
	slot.Shown = shown
	slot.TitleText = label
	slot.TouchTitle = nil
	slot.Total = math.max(total, 0.01)
	slot.Frame.Visible = shown ~= nil
	if slot.Icon then
		slot.Icon.Image = if iconKey then (AssetIds.Images :: any)[iconKey] or "" else ""
	end
	if slot.Label then
		slot.Label.Text = label
	end
	if slot.Key then
		if key then
			InputController.ApplyBadge(slot.Key, key[1], key[2])
		else
			slot.Key.Text = ""
			slot.Key.Visible = false
		end
	end
end

local function denied(slotName: string?)
	SfxController.Play("UIDenied", { Group = "Ui" })
	local slot = slotName and slots[slotName]
	if slot then
		UiVfxController.Shake(slot.Frame)
	end
end

--------------------------------------------------------------------------------
-- Uso
--------------------------------------------------------------------------------
local function playUseEffects(ability: any, root: BasePart, slotName: string)
	if ability.Sound then
		SfxController.PlayAt(ability.Sound, root)
	end
	if ability.Vfx then
		local direction = if ability.VfxDirection == "Back" then -root.CFrame.LookVector else nil
		VfxController.Play(ability.Vfx, root, { Follow = true, Direction = direction })
	end
	-- Rocas del suelo (los demás las ven por EffectService)
	if ability.GroundFx then
		if ability.GroundFx == "LeapGround" then
			GroundFx.FromEffect(ability.GroundFx, root.Position - Vector3.new(0, 2.5, 0))
		else
			GroundFx.FromEffect(ability.GroundFx, root)
		end
	end
	local slot = slots[slotName]
	if slot then
		UiVfxController.Pop(slot.Frame)
	end
end

local function useSlot(index: number)
	local abilityId = active[index]
	local slotName = "Slot" .. index
	local ability = abilityId and AbilitiesConfig.Abilities[abilityId]
	local character, _, root = getCharacterParts()
	if not abilityId or not ability or not character or not root then
		return
	end
	if remaining(abilityId) > 0 or isImmobilized(character) then
		denied(slotName)
		return
	end
	if ability.Hold then
		holding = { Ability = abilityId, Started = os.clock() }
		AbilityRemote:FireServer("Use", abilityId, nil)
		playUseEffects(ability, root, slotName)
		return
	end
	local handler: ClientHandler = HANDLERS[AbilitiesConfig.HandlerOf(abilityId)] or defaultHandler
	local ok, argument = handler(ability, root, character)
	if not ok then
		denied(slotName)
		return
	end
	readyAt[abilityId] = os.clock() + ability.Cooldown
	AbilityRemote:FireServer("Use", abilityId, argument)
	playUseEffects(ability, root, slotName)
end

local function releaseSlot(index: number)
	local current = holding
	if not current or active[index] ~= current.Ability then
		return
	end
	holding = nil
	local ability = AbilitiesConfig.Abilities[current.Ability]
	if not ability then
		return
	end
	if os.clock() - current.Started < ability.HoldTime - 0.1 then
		AbilityRemote:FireServer("Cancel", current.Ability)
		readyAt[current.Ability] = os.clock() + ability.Cooldown / 3
	else
		readyAt[current.Ability] = os.clock() + ability.Cooldown
	end
end

local function useDash()
	local character, _, root = getCharacterParts()
	if not dashSettings.Enabled or not character or not root or not dashController then
		return
	end
	if remaining("Dash") > 0 or isImmobilized(character) then
		denied("DashSlot")
		return
	end
	local ok, directionName = dashController.TryDash()
	if not ok then
		return
	end
	readyAt.Dash = os.clock() + dashSettings.Cooldown
	AbilityRemote:FireServer("Dash", directionName)
	SfxController.PlayAt(dashSettings.Sound, root)
	VfxController.Play(dashSettings.Vfx, root, { Follow = true, Direction = -root.CFrame.LookVector })
	local slot = slots.DashSlot
	if slot then
		UiVfxController.Pop(slot.Frame)
	end
end

-- Slide: impulso por el suelo con la física del dash y su propia animación
local function useSlide()
	local character, humanoid, root = getCharacterParts()
	if not slideSettings or not slideSettings.Enabled or not character or not humanoid or not root or not dashController then
		return
	end
	if remaining("Slide") > 0 or isImmobilized(character) then
		return
	end
	if slideSettings.RequiresGround and humanoid.FloorMaterial == Enum.Material.Air then
		return
	end
	local ok = dashController.TryDash({
		Speed = slideSettings.Speed,
		Duration = slideSettings.Duration,
		EndSpeedFraction = slideSettings.EndSpeedFraction,
		Animation = false,
		FieldOfViewKick = slideSettings.FieldOfViewKick,
	})
	if not ok then
		return
	end
	readyAt.Slide = os.clock() + slideSettings.Cooldown
	AbilityRemote:FireServer("Slide")
	if animationController then
		animationController.PlayLocalSlide()
	end
end

local function useWhistle()
	local character, _, root = getCharacterParts()
	if not whistle.Enabled or not character or not root then
		return
	end
	if remaining("Whistle") > 0 then
		denied("WhistleSlot")
		return
	end
	readyAt.Whistle = os.clock() + whistle.Cooldown
	AbilityRemote:FireServer("Whistle")
	SfxController.PlayAt(whistle.Sound, root)
	local head = character:FindFirstChild("Head")
	VfxController.Play(whistle.Vfx, if head and head:IsA("BasePart") then head else root, { Follow = true })
	local slot = slots.WhistleSlot
	if slot then
		UiVfxController.Pop(slot.Frame)
	end
end

local function onAction(actionName: string, state: Enum.UserInputState, input: InputObject)
	local slotIndex = table.find(SLOT_ACTIONS, actionName)
	-- Con un panel del menú abierto, el teclado y el mando son del panel (Q/E y LB/RB
	-- cambian de pestaña, B cierra)
	if state == Enum.UserInputState.Begin and input.UserInputType ~= Enum.UserInputType.Touch and PanelController.AnyOpen() then
		return Enum.ContextActionResult.Pass
	end
	if state == Enum.UserInputState.Begin then
		if actionName == DASH_ACTION then
			useDash()
		elseif actionName == SLIDE_ACTION then
			useSlide()
		elseif actionName == WHISTLE_ACTION then
			useWhistle()
		elseif slotIndex then
			useSlot(slotIndex)
		end
		return Enum.ContextActionResult.Sink
	elseif state == Enum.UserInputState.End or state == Enum.UserInputState.Cancel then
		if slotIndex then
			releaseSlot(slotIndex)
		end
	end
	return Enum.ContextActionResult.Pass
end

-- En táctil, botón de Roblox (como el de correr) con el icono; con teclado o mando, sin botón
local function bind(actionName: string, keys: { Enum.KeyCode }, title: string, iconKey: string?)
	local touch = InputController.GetMode() == "Touch"
	ContextActionService:BindAction(actionName, onAction, touch, table.unpack(keys))
	ContextActionService:SetTitle(actionName, title)
	if touch and iconKey then
		local image = (AssetIds.Images :: any)[iconKey]
		if image then
			ContextActionService:SetImage(actionName, image)
		end
	end
end

-- Vuelve a enlazar teclas y a rellenar el HUD cuando cambia el rol, el estado o el loadout
local function refresh()
	local profile = DataController.Get()
	active = AbilitiesConfig.GetActive(player, profile.Loadout, DataController.HasPass("ThreeAbilities"))
	for index, actionName in SLOT_ACTIONS do
		local abilityId = active[index]
		local ability = abilityId and AbilitiesConfig.Abilities[abilityId]
		local keys = AbilitiesConfig.SlotKeys[index]
		if ability and keys then
			bind(actionName, { keys.Key, keys.Gamepad }, ability.Name, ability.Icon)
			setSlot("Slot" .. index, abilityId, ability.Icon, ability.Name, { keys.Key, keys.Gamepad }, ability.Cooldown)
		else
			ContextActionService:UnbindAction(actionName)
			setSlot("Slot" .. index, nil, nil, "", nil, 1)
		end
	end

	local dashKeys = table.clone(MovementConfig.Keys.Dash)
	for _, key in MovementConfig.Keys.DashGamepad do
		table.insert(dashKeys, key)
	end
	bind(DASH_ACTION, dashKeys, "Dash", "IconDash")
	setSlot("DashSlot", "Dash", "IconDash", "Dash", { MovementConfig.Keys.Dash[1], MovementConfig.Keys.DashGamepad[1] }, dashSettings.Cooldown)

	if slideSettings and slideSettings.Enabled then
		local slideKeys = table.clone(MovementConfig.Keys.Slide)
		for _, key in MovementConfig.Keys.SlideGamepad do
			table.insert(slideKeys, key)
		end
		-- Sin ranura en el HUD: en táctil, botón de ContextActionService
		local touch = InputController.GetMode() == "Touch"
		ContextActionService:BindAction(SLIDE_ACTION, onAction, touch, table.unpack(slideKeys))
		ContextActionService:SetTitle(SLIDE_ACTION, "Slide")
		-- La posición la pone PlatformControlsClient (todos los botones táctiles juntos)
	end

	local inMatch = player:GetAttribute("Status") == "game"
	local canWhistle = whistle.Enabled and whistle.Manual and inMatch and player:GetAttribute("Role") == "survivor"
	if canWhistle then
		local keys = table.clone(whistle.Keys)
		for _, key in whistle.GamepadKeys do
			table.insert(keys, key)
		end
		bind(WHISTLE_ACTION, keys, "Whistle")
		setSlot("WhistleSlot", "Whistle", "IconQuestion" --[[ placeholder (antes IconWhistle) ]], "Whistle", { whistle.Keys[1], whistle.GamepadKeys[1] }, whistle.Cooldown)
	else
		ContextActionService:UnbindAction(WHISTLE_ACTION)
		setSlot("WhistleSlot", nil, nil, "", nil, 1)
	end
	if holding and not table.find(active, holding.Ability) then
		holding = nil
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

-- Cada partida empieza con todo listo (el servidor también borra los cooldowns al acabar la ronda)
player:GetAttributeChangedSignal("Status"):Connect(function()
	if player:GetAttribute("Status") == "game" then
		table.clear(readyAt)
	end
end)
for _, attribute in { "Role", "Status", "Alive", "Blind", "Team" } do
	player:GetAttributeChangedSignal(attribute):Connect(queueRefresh)
end
workspace:GetAttributeChangedSignal("RoundMode"):Connect(queueRefresh)
DataController.Changed:Connect(queueRefresh)
InputController.Changed:Connect(queueRefresh)
player:GetAttributeChangedSignal("InTutorial"):Connect(queueRefresh)
--------------------------------------------------------------------------------
-- Parry: acertar recarga la habilidad casi entera; que te lo hagan, sacude la cámara
--------------------------------------------------------------------------------
local parryAbility = AbilitiesConfig.Abilities.Parry
local function watchParry(character: Model)
	character:GetAttributeChangedSignal("ParrySuccessStamp"):Connect(function()
		if parryAbility then
			readyAt.Parry = math.min(readyAt.Parry or 0, os.clock() + (parryAbility.SuccessCooldown or parryAbility.Cooldown))
		end
		CameraShake.Shake(0.35, 0.25)
		for index, abilityId in active do
			if abilityId == "Parry" then
				local slot = slots["Slot" .. index]
				if slot then
					UiVfxController.Pop(slot.Frame)
				end
			end
		end
	end)
	character:GetAttributeChangedSignal("ParriedStamp"):Connect(function()
		CameraShake.Shake(0.6, 0.35)
	end)
end
if player.Character then
	watchParry(player.Character)
end

player.CharacterAdded:Connect(function(character)
	holding = nil
	stopGrapple()
	queueRefresh()
	watchParry(character)
end)
refresh()

-- Clic o toque en una ranura del HUD también la activa
for name, slot in slots do
	if slot.Frame:IsA("GuiButton") then
		slot.Frame:SetAttribute("UiFx", false) -- ya tiene sus propios efectos
		slot.Frame.Activated:Connect(function()
			if name == "WhistleSlot" then
				useWhistle()
			elseif name == "DashSlot" then
				useDash()
			else
				local index = tonumber(string.sub(name, 5))
				local abilityId = index and active[index]
				local ability = abilityId and AbilitiesConfig.Abilities[abilityId]
				if index and ability and not ability.Hold then
					useSlot(index)
				end
			end
		end)
		-- Las de mantener (autodestrucción): se mantiene pulsada la ranura (dedo o ratón)
		local index = if string.sub(name, 1, 4) == "Slot" then tonumber(string.sub(name, 5)) else nil
		if index then
			local slotIndex = index
			local function isPress(input: InputObject): boolean
				return input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseButton1
			end
			slot.Frame.InputBegan:Connect(function(input)
				local abilityId = active[slotIndex]
				local ability = abilityId and AbilitiesConfig.Abilities[abilityId]
				if isPress(input) and ability and ability.Hold then
					useSlot(slotIndex)
				end
			end)
			slot.Frame.InputEnded:Connect(function(input)
				if isPress(input) then
					releaseSlot(slotIndex)
				end
			end)
		end
	end
end

--------------------------------------------------------------------------------
-- Cooldowns, carga y silbido obligatorio en el HUD
--------------------------------------------------------------------------------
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
		forcedText.Text = ("WHISTLE IN %ds"):format(math.ceil(left))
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
	local character = player.Character
	local channelEnds = character and character:GetAttribute("ChannelEnds")
	for name, slot in slots do
		local key = slot.Shown
		if not key then
			continue
		end
		local left = remaining(key)
		local cooling = left > 0
		if slot.Cooldown then
			local ratio = math.clamp(left / slot.Total, 0, 1)
			local base = slot.CooldownSize
			slot.Cooldown.Visible = cooling
			slot.Cooldown.Size = UDim2.new(base.X.Scale, base.X.Offset, base.Y.Scale * ratio, base.Y.Offset * ratio)
		end
		if slot.Countdown then
			slot.Countdown.Text = if cooling then tostring(math.ceil(left)) else ""
		end
		-- Botón táctil: la cuenta atrás va en su título
		local touchAction = SLOT_ACTION_OF[name]
		if touchAction and InputController.GetMode() == "Touch" then
			local title = if cooling then tostring(math.ceil(left)) else (slot.TitleText or "")
			if slot.TouchTitle ~= title then
				slot.TouchTitle = title
				ContextActionService:SetTitle(touchAction, title)
			end
		end
		-- Carga de las habilidades que se mantienen (autodestrucción)
		if slot.Hold then
			local ability = AbilitiesConfig.Abilities[key]
			-- Hold: mientras se mantiene la tecla · Channel: toda la carga (no se puede soltar)
			local charging = ability ~= nil and type(channelEnds) == "number" and workspace:GetServerTimeNow() < channelEnds
				and (ability.Channel == true or (ability.Hold == true and holding ~= nil and holding.Ability == key))
			slot.Hold.Visible = charging
			if charging then
				local progress = 1 - math.clamp(((channelEnds :: number) - workspace:GetServerTimeNow()) / ability.HoldTime, 0, 1)
				local base = slot.HoldSize
				slot.Hold.Size = UDim2.new(base.X.Scale, base.X.Offset, base.Y.Scale * progress, base.Y.Offset * progress)
			end
		end
		if slot.WasCooling and not cooling and slot.Total >= READY_FLASH_MIN_COOLDOWN and name ~= "DashSlot" then
			UiVfxController.Burst("AbilityReady", slot.Frame, { Scale = 20 })
			SfxController.Play("UIReady", { Group = "Ui" })
		end
		slot.WasCooling = cooling
	end
	updateForcedWhistle()
end)
