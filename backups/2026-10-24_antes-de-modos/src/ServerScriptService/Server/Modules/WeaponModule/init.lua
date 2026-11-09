--!strict
--[[
	WeaponModule
	Tipo: ModuleScript (servidor)
	Ruta: ServerScriptService > Server > Modules > WeaponModule

	Un arma equipada por un jugador. WeaponService crea una por cada Tool que entrega y
	llama a Attack() cuando la Tool se activa. El servidor decide el daño; la animación y
	el sonido inmediatos los pone el cliente (WeaponClient), y los demás jugadores animan
	el golpe gracias a los atributos AttackClip/AttackSpeed/AttackStamp del personaje.

	Al acertar se reproduce el efecto HitEffect del arma para todos (EffectService). Si el
	objetivo tiene el escudo activo (atributo ShieldUntil, habilidad "Escudo"), el golpe
	se bloquea y el escudo se rompe.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local HitboxModule = require(script.HitboxModule)
local EffectService = require(script.Parent:WaitForChild("EffectService"))
local WeaponsConfig = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Modules"):WaitForChild("WeaponsConfig"))

local weapon = {}
weapon.__index = weapon

export type WeaponSettings = WeaponsConfig.WeaponSettings

-- Decide si el atacante puede dañar al objetivo. target es nil para modelos que no son
-- jugadores (p. ej. el muñeco de pruebas).
export type DamageRule = (attacker: Player, target: Player?, targetModel: Model) -> boolean

export type WeaponInstance = typeof(setmetatable(
	{} :: {
		Name: string,
		Settings: WeaponSettings,
		Player: Player,
		Tool: Tool,

		_canDamage: DamageRule,
		_isCooldown: boolean,
		_combo: number,
		_lastAttack: number,
		_destroyed: boolean,
	}, weapon
))

function weapon.new(player: Player, tool: Tool, name: string, settings: WeaponSettings, canDamage: DamageRule): WeaponInstance
	return setmetatable({
		Name = name,
		Settings = settings,
		Player = player,
		Tool = tool,

		_canDamage = canDamage,
		_isCooldown = false,
		_combo = 0,
		_lastAttack = 0,
		_destroyed = false,
	}, weapon)
end

local function effectTarget(targetModel: Model): BasePart?
	local root = targetModel:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root else nil
end

-- true si el golpe lo para el escudo (y entonces el escudo se gasta)
local function consumeShield(targetModel: Model): boolean
	local shieldUntil = targetModel:GetAttribute("ShieldUntil")
	if type(shieldUntil) ~= "number" or workspace:GetServerTimeNow() > shieldUntil then
		return false
	end
	targetModel:SetAttribute("ShieldUntil", nil)
	local root = effectTarget(targetModel)
	if root then
		EffectService.Play("ShieldBreak", root.Position)
	end
	return true
end

function weapon.Attack(self: WeaponInstance): boolean
	if self._destroyed or self._isCooldown then return false end

	local player = self.Player
	local character = player.Character
	if not character or self.Tool.Parent ~= character then return false end

	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local root = character:FindFirstChild("HumanoidRootPart")
	if not humanoid or humanoid.Health <= 0 or not root or not root:IsA("BasePart") then return false end
	local rootPart: BasePart = root

	local settings = self.Settings

	-- El cooldown se programa antes que nada para que un error posterior no bloquee el arma
	self._isCooldown = true
	task.delay(settings.Cooldown, function()
		self._isCooldown = false
	end)

	local now = os.clock()
	if now - self._lastAttack > settings.ComboResetTime then
		self._combo = 0
	end
	self._combo = self._combo % #settings.Clips + 1
	self._lastAttack = now

	-- Los demás clientes reproducen el golpe al cambiar AttackStamp (se pone el último)
	character:SetAttribute("AttackWeapon", self.Name)
	character:SetAttribute("AttackClip", settings.Clips[self._combo])
	character:SetAttribute("AttackSpeed", settings.AnimationSpeed)
	character:SetAttribute("AttackStamp", workspace:GetServerTimeNow())

	task.delay(settings.HitboxDelay, function()
		if self._destroyed or humanoid.Health <= 0 or not rootPart.Parent then return end

		local params = OverlapParams.new()
		params.FilterType = Enum.RaycastFilterType.Exclude
		params.FilterDescendantsInstances = { character }

		local hitbox = HitboxModule.new({
			CFrame = rootPart.CFrame * settings.HitboxOffset,
			Size = settings.HitboxSize,
			OverlapParams = params,
			Duration = settings.HitboxDuration,
			-- La hitbox sigue al personaje mientras dura el golpe
			Follow = function(): CFrame?
				if self._destroyed or not rootPart.Parent or humanoid.Health <= 0 then
					return nil
				end
				return rootPart.CFrame * settings.HitboxOffset
			end,
		})

		hitbox.OnHit.Event:Connect(function(targetModel: Model, targetHumanoid: Humanoid)
			local target = Players:GetPlayerFromCharacter(targetModel)
			if not self._canDamage(player, target, targetModel) then return end
			if consumeShield(targetModel) then return end
			targetHumanoid:TakeDamage(settings.Damage)
			local targetRoot = effectTarget(targetModel)
			if targetRoot then
				EffectService.Play(settings.HitEffect, targetRoot.Position)
			end
		end)

		hitbox:Start()
	end)

	return true
end

function weapon.Destroy(self: WeaponInstance)
	self._destroyed = true
end

return weapon
