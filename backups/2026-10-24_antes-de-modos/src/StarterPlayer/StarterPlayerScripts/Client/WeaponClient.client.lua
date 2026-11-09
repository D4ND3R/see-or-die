--!strict
--[[
	WeaponClient
	Tipo: LocalScript
	Ruta: StarterPlayer > StarterPlayerScripts > Client > WeaponClient

	Respuesta inmediata de las armas para quien ataca: al hacer clic con una Tool de
	arma (atributo "WeaponName") reproduce el golpe del combo, su sonido y su efecto
	(WeaponsConfig: SwingSounds, SwingVfx) sin esperar al servidor. El daño lo decide
	solo el servidor (WeaponService + WeaponModule), que también manda el efecto de
	impacto (EffectsClient).

	También reproduce el sonido y el efecto de los golpes de los demás jugadores: el
	servidor marca "AttackStamp"/"AttackWeapon" en su personaje (la animación remota la
	hace el AnimationController del sistema de movimiento).
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Modules = Shared:WaitForChild("Modules")
local WeaponsConfig = require(Modules:WaitForChild("WeaponsConfig"))
local SfxController = require(Shared:WaitForChild("Controllers"):WaitForChild("SfxController"))
local VfxController = require(Shared:WaitForChild("Controllers"):WaitForChild("VfxController"))

type ToolState = {
	ReadyAt: number,
	LastAttack: number,
	Combo: number,
	Connection: RBXScriptConnection,
}

local player = Players.LocalPlayer
local toolStates: { [Tool]: ToolState } = {}

-- AnimationController del sistema de movimiento (mismo módulo gracias a la caché de require)
local animationController: any = nil
task.spawn(function()
	local playerScripts = player:WaitForChild("PlayerScripts")
	local controller = playerScripts:WaitForChild("CustomMovementController", 30)
	local movementModules = controller and controller:WaitForChild("Modules", 10)
	local module = movementModules and movementModules:WaitForChild("AnimationController", 10)
	if module and module:IsA("ModuleScript") then
		animationController = require(module) :: any
	end
end)

local swingCounters: { [Model]: number } = {}

-- Sonido y efecto de un golpe (los sonidos del arma se alternan golpe a golpe)
local function playSwing(character: Model, settings: WeaponsConfig.WeaponSettings)
	local root = character:FindFirstChild("HumanoidRootPart")
	if not root or not root:IsA("BasePart") then
		return
	end
	local count = (swingCounters[character] or 0) + 1
	swingCounters[character] = count
	local sounds = settings.SwingSounds
	if #sounds > 0 then
		SfxController.PlayAt(sounds[(count - 1) % #sounds + 1], root)
	end
	-- El corte sale delante del personaje, orientado hacia donde mira
	VfxController.Play(settings.SwingVfx, root.CFrame * CFrame.new(0, 0.5, -2.5), { Direction = root.CFrame.LookVector })
end

local function onToolAdded(child: Instance)
	if not child:IsA("Tool") or toolStates[child] then
		return
	end
	local tool = child
	local weaponName = tool:GetAttribute("WeaponName")
	local settings = if type(weaponName) == "string" then WeaponsConfig[weaponName] else nil
	if not settings then
		return
	end
	local state: ToolState
	state = {
		ReadyAt = 0,
		LastAttack = 0,
		Combo = 0,
		Connection = tool.Activated:Connect(function()
			local now = os.clock()
			if now < state.ReadyAt then
				return
			end
			state.ReadyAt = now + settings.Cooldown
			if now - state.LastAttack > settings.ComboResetTime then
				state.Combo = 0
			end
			state.Combo = state.Combo % #settings.Clips + 1
			state.LastAttack = now
			if animationController then
				animationController.PlayLocalAttack(settings.Clips[state.Combo], settings.AnimationSpeed)
			end
			local character = tool.Parent
			if character and character:IsA("Model") then
				playSwing(character, settings)
			end
		end),
	}
	toolStates[tool] = state
	tool.Destroying:Connect(function()
		state.Connection:Disconnect()
		toolStates[tool] = nil
	end)
end

local function watchOwnCharacter(character: Model)
	for _, child in character:GetChildren() do
		onToolAdded(child)
	end
	character.ChildAdded:Connect(onToolAdded)
end

-- Sonido de los golpes de los demás
local function watchOtherCharacter(character: Model)
	character.Destroying:Connect(function()
		swingCounters[character] = nil
	end)
	character:GetAttributeChangedSignal("AttackStamp"):Connect(function()
		local weaponName = character:GetAttribute("AttackWeapon")
		local settings = if type(weaponName) == "string" then WeaponsConfig[weaponName] else nil
		if settings then
			playSwing(character, settings)
		end
	end)
end

local function watchPlayer(other: Player)
	local function onCharacter(character: Model)
		if other == player then
			watchOwnCharacter(character)
		else
			watchOtherCharacter(character)
		end
	end
	if other.Character then
		onCharacter(other.Character)
	end
	other.CharacterAdded:Connect(onCharacter)
end

for _, other in Players:GetPlayers() do
	watchPlayer(other)
end
Players.PlayerAdded:Connect(watchPlayer)
