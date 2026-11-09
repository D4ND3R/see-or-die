--!strict
--[[
	DamageService
	Tipo: ModuleScript (servidor)
	Ruta: ServerScriptService > Server > Modules > DamageService

	Todo el daño del juego pasa por aquí (armas, minas, explosiones, habilidades):

	  1. Regla del modo de juego (SetRule): "damage" (hace daño), "push" (solo empuja y
	     avisa al modo, p. ej. robar la corona) o "none". Por defecto: daño solo entre
	     jugadores vivos en partida de bandos distintos.
	  2. Escudo (atributo ShieldUntil): ningún daño mientras dure.
	  3. Parry (ParryUntil / ParryFailUntil): un golpe cuerpo a cuerpo (info.Melee: puños,
	     armas, embestidas, atrapar) durante la ventana se bloquea, aunque el modo solo
	     empuje: el atacante sale despedido y aturdido, tú ganas velocidad y la habilidad se
	     recarga casi entera (evento Parried). En la ventana de fallo, además del golpe, te
	     inmoviliza. Va antes que todo lo demás: es la defensa que eliges tú.
	  4. Daño, empujón, efecto de impacto y registro de quién golpeó (para las eliminaciones).
	  Antes del escudo se pregunta a DamageService.MeleeDefense (lo pone MeleeService): el
	  bloqueo y el contraataque del combate cuerpo a cuerpo ("blocked" / "countered").

	Eventos (BindableEvent):
	  DamageService.Hit     (attacker, targetPlayer?, info, result)
	  DamageService.Killed  (killer?, victim, source)
	  DamageService.Parried (defender: Player?, attacker: Player?, defenderModel, attackerModel)
]]

local Players = game:GetService("Players")
local Debris = game:GetService("Debris")
local RunService = game:GetService("RunService")
local SettingsFolder = game:GetService("ReplicatedStorage"):WaitForChild("Settings")

assert(RunService:IsServer(), "DamageService solo funciona en el servidor")

local AbilitiesConfig = require(SettingsFolder:WaitForChild("AbilitiesConfig"))
local EffectService = require(script.Parent:WaitForChild("EffectService"))
local TeamService = require(script.Parent:WaitForChild("TeamService"))

export type HitInfo = {
	Source: string, -- arma o habilidad
	Melee: boolean?,
	Knockback: number?,
	From: Vector3?, -- origen del empujón (por defecto, el atacante)
	Effect: string?, -- efecto de EffectsConfig en el objetivo
	AttackerModel: Model?, -- quien golpea si no es un jugador (muñecos, pruebas)
}

export type Rule = (attacker: Player?, target: Player) -> string

export type Target = {
	Player: Player?,
	Model: Model,
	Humanoid: Humanoid,
	Root: BasePart,
	Distance: number,
}

local KILL_CREDIT_TIME = 10
local tryParry: (Model, BasePart, Model, Player?, Player?) -> string?
local PARRY = AbilitiesConfig.Abilities.Parry

local DamageService = {}
DamageService.Hit = Instance.new("BindableEvent")
DamageService.Killed = Instance.new("BindableEvent")
DamageService.Parried = Instance.new("BindableEvent")

local lastHit: { [Humanoid]: { Attacker: Player?, Time: number, Source: string } } = {}
local watched: { [Humanoid]: boolean } = {}

local function inMatch(player: Player): boolean
	return player:GetAttribute("Status") == "game" and player:GetAttribute("Alive") == true
end

local function defaultRule(attacker: Player?, target: Player): string
	if not inMatch(target) then
		return "none"
	end
	if attacker then
		if attacker == target or not inMatch(attacker) or TeamService.SameSide(attacker, target) then
			return "none"
		end
	end
	return "damage"
end

local rule: Rule = defaultRule

-- Bloqueo / contraataque del combate cuerpo a cuerpo (MeleeService.Defense). nil = nada.
DamageService.MeleeDefense = nil :: ((target: Model, attackerCharacter: Model?, attacker: Player?, info: HitInfo) -> string?)?

function DamageService.SetRule(newRule: Rule?)
	rule = newRule or defaultRule
end

function DamageService.DefaultRule(attacker: Player?, target: Player): string
	return defaultRule(attacker, target)
end

local function now(): number
	return workspace:GetServerTimeNow()
end

local function rootOf(model: Model): BasePart?
	local root = model:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root else nil
end

-- Atributo temporal (se quita al acabar salvo que lo renueve otra llamada)
local tokens: { [Instance]: { [string]: number } } = {}
function DamageService.SetTimed(instance: Instance, attribute: string, value: any, duration: number, onEnd: (() -> ())?)
	local instanceTokens = tokens[instance]
	if not instanceTokens then
		instanceTokens = {}
		tokens[instance] = instanceTokens
		instance.Destroying:Connect(function()
			tokens[instance] = nil
		end)
	end
	local token = (instanceTokens[attribute] or 0) + 1
	instanceTokens[attribute] = token
	instance:SetAttribute(attribute, value)
	task.delay(duration, function()
		local current = tokens[instance]
		if current and current[attribute] == token and instance.Parent then
			instance:SetAttribute(attribute, nil)
			if onEnd then
				onEnd()
			end
		end
	end)
end

-- Inmoviliza un personaje (StunnedUntil lo leen el movimiento, las habilidades y las armas)
function DamageService.Stun(character: Model, seconds: number)
	local current = character:GetAttribute("StunnedUntil")
	local untilTime = math.max(type(current) == "number" and current or 0, now() + seconds)
	character:SetAttribute("StunnedUntil", untilTime)
	local root = rootOf(character)
	if root then
		EffectService.Play("Stunned", root)
	end
end

function DamageService.IsStunned(character: Model): boolean
	local stunnedUntil = character:GetAttribute("StunnedUntil")
	return type(stunnedUntil) == "number" and now() < stunnedUntil
end

-- Empujón: el cliente dueño del personaje simula la física, así que se usa una
-- restricción de corta duración (se replica) en lugar de cambiar la velocidad.
function DamageService.Knockback(model: Model, from: Vector3, strength: number, upward: number?)
	local root = rootOf(model)
	if not root or strength <= 0 then
		return
	end
	local offset = root.Position - from
	local flat = Vector3.new(offset.X, 0, offset.Z)
	local direction = if flat.Magnitude > 0.05 then flat.Unit else root.CFrame.LookVector * -1
	local velocity = direction * strength + Vector3.new(0, upward or strength * 0.35, 0)
	local attachment = Instance.new("Attachment")
	attachment.Name = "KnockbackAttachment"
	attachment.Parent = root
	local constraint = Instance.new("LinearVelocity")
	constraint.Name = "Knockback"
	constraint.Attachment0 = attachment
	constraint.VectorVelocity = velocity
	constraint.MaxForce = root.AssemblyMass * 4000
	constraint.RelativeTo = Enum.ActuatorRelativeTo.World
	constraint.Parent = root
	-- HitStamp antes que DashStamp: los clientes ven el mismo valor y reproducen la
	-- animación de golpe en vez de la del dash
	local stamp = now()
	model:SetAttribute("HitStamp", stamp)
	model:SetAttribute("DashStamp", stamp) -- AntiCheatService no lo cuenta como velocidad ilegal
	Debris:AddItem(constraint, 0.16)
	Debris:AddItem(attachment, 0.16)
end

local function watchHumanoid(humanoid: Humanoid, victimModel: Model)
	if watched[humanoid] then
		return
	end
	watched[humanoid] = true
	humanoid.Died:Connect(function()
		local entry = lastHit[humanoid]
		local victim = Players:GetPlayerFromCharacter(victimModel)
		local killer: Player? = nil
		local source = "?"
		if entry and now() - entry.Time <= KILL_CREDIT_TIME then
			killer = entry.Attacker
			source = entry.Source
		end
		if victim then
			DamageService.Killed:Fire(killer, victim, source)
		end
	end)
	humanoid.Destroying:Connect(function()
		watched[humanoid] = nil
		lastHit[humanoid] = nil
	end)
end

-- Último golpe que recibió un humanoide (si fue hace poco): quién y con qué (arma o
-- habilidad). Lo usa la pantalla de muerte para decir por qué moriste.
function DamageService.GetLastHit(humanoid: Humanoid): { Attacker: Player?, Source: string }?
	local entry = lastHit[humanoid]
	if entry and now() - entry.Time <= KILL_CREDIT_TIME then
		return { Attacker = entry.Attacker, Source = entry.Source }
	end
	return nil
end

-- Quién golpeó por última vez a un humanoide (si fue hace poco): el responsable de su muerte
function DamageService.GetKiller(humanoid: Humanoid): Player?
	local entry = lastHit[humanoid]
	if entry and now() - entry.Time <= KILL_CREDIT_TIME then
		return entry.Attacker
	end
	return nil
end

-- Parry del objetivo contra este golpe: "parried" (bloqueado), "failed" (pulsó tarde:
-- se queda inmóvil y el golpe sigue) o nil (no tenía parry)
tryParry = function(targetModel: Model, root: BasePart, attackerCharacter: Model, attacker: Player?, targetPlayer: Player?): string?
	local current = now()
	local parryUntil = targetModel:GetAttribute("ParryUntil")
	if type(parryUntil) == "number" and current < parryUntil then
		targetModel:SetAttribute("ParryUntil", nil)
		targetModel:SetAttribute("ParryFailUntil", nil)
		local stance = targetModel:FindFirstChild("ParryStance")
		if stance then
			stance:Destroy()
		end
		-- El atacante sale despedido hacia atrás y se queda aturdido
		DamageService.Stun(attackerCharacter, PARRY.AttackerStun)
		DamageService.Knockback(attackerCharacter, root.Position, PARRY.AttackerKnockback or 50, 18)
		DamageService.SetTimed(targetModel, "MovementSpeedMultiplier", PARRY.SpeedBoost, PARRY.SpeedBoostTime)
		-- Los clientes reaccionan a estas marcas (destello, cooldown, avisos)
		targetModel:SetAttribute("ParrySuccessStamp", current)
		attackerCharacter:SetAttribute("ParriedStamp", current)
		local attackerRoot = rootOf(attackerCharacter)
		local between = if attackerRoot then root.Position:Lerp(attackerRoot.Position, 0.5) else root.Position
		EffectService.Play("ParrySuccess", between)
		DamageService.Parried:Fire(targetPlayer, attacker, targetModel, attackerCharacter)
		return "parried"
	end
	local failUntil = targetModel:GetAttribute("ParryFailUntil")
	if type(failUntil) == "number" and current < failUntil then
		targetModel:SetAttribute("ParryFailUntil", nil)
		DamageService.Stun(targetModel, PARRY.FailStun)
		EffectService.Play("ParryFail", root)
		return "failed"
	end
	return nil
end

-- Aplica un golpe. Devuelve "damage", "push", "blocked", "parried", "countered" o "none".
function DamageService.Apply(attacker: Player?, targetModel: Model, amount: number, info: HitInfo): string
	local humanoid = targetModel:FindFirstChildOfClass("Humanoid")
	local root = rootOf(targetModel)
	if not humanoid or humanoid.Health <= 0 or not root then
		return "none"
	end
	local targetPlayer = Players:GetPlayerFromCharacter(targetModel)
	local result: string
	if targetPlayer then
		result = rule(attacker, targetPlayer)
	else
		-- Modelos que no son jugadores: solo el muñeco de pruebas
		result = if targetModel:GetAttribute("WeaponTarget") == true then "damage" else "none"
	end
	if result == "none" then
		return "none"
	end
	local attackerCharacter: Model? = info.AttackerModel or (attacker and attacker.Character)
	local from: Vector3 = root.Position
	if info.From then
		from = info.From
	else
		local attackerRoot = attackerCharacter and rootOf(attackerCharacter)
		if attackerRoot then
			from = attackerRoot.Position
		end
	end

	-- Parry: golpes cuerpo a cuerpo de un enemigo, tanto si hacen daño como si solo empujan
	if info.Melee and attackerCharacter and attackerCharacter ~= targetModel then
		local parry = tryParry(targetModel, root, attackerCharacter, attacker, targetPlayer)
		if parry == "parried" then
			DamageService.Hit:Fire(attacker, targetPlayer, info, "parried")
			return "parried"
		end
	end

	if result == "damage" then
		-- Cargando la autodestrucción (atributo ChannelEnds): invulnerable a todo
		local channelEnds = targetModel:GetAttribute("ChannelEnds")
		if type(channelEnds) == "number" and now() < channelEnds then
			DamageService.Hit:Fire(attacker, targetPlayer, info, "blocked")
			return "blocked"
		end
		-- Bloqueo o contraataque del combate cuerpo a cuerpo
		local defense = DamageService.MeleeDefense
		if defense then
			local defended = defense(targetModel, attackerCharacter, attacker, info)
			if defended then
				DamageService.Hit:Fire(attacker, targetPlayer, info, defended)
				return defended
			end
		end
		-- Escudo: inmune a todo
		local shieldUntil = targetModel:GetAttribute("ShieldUntil")
		if type(shieldUntil) == "number" and now() < shieldUntil then
			EffectService.Play("ShieldBlock", root)
			DamageService.Hit:Fire(attacker, targetPlayer, info, "blocked")
			return "blocked"
		end
		watchHumanoid(humanoid, targetModel)
		lastHit[humanoid] = { Attacker = attacker, Time = now(), Source = info.Source }
		humanoid:TakeDamage(amount)
	end

	if info.Knockback and info.Knockback > 0 then
		DamageService.Knockback(targetModel, from, info.Knockback)
	end
	if info.Effect then
		EffectService.Play(info.Effect, root.Position)
	end
	DamageService.Hit:Fire(attacker, targetPlayer, info, result)
	return result
end

-- Personajes vivos (y el muñeco de pruebas) dentro de un radio, del más cercano al más lejano
function DamageService.CharactersInRadius(position: Vector3, radius: number): { Target }
	local result: { Target } = {}
	local function consider(model: Model, player: Player?)
		local humanoid = model:FindFirstChildOfClass("Humanoid")
		local root = rootOf(model)
		if humanoid and humanoid.Health > 0 and root then
			local distance = (root.Position - position).Magnitude
			if distance <= radius then
				table.insert(result, { Player = player, Model = model, Humanoid = humanoid, Root = root, Distance = distance })
			end
		end
	end
	for _, player in Players:GetPlayers() do
		if player.Character then
			consider(player.Character, player)
		end
	end
	for _, model in workspace:GetChildren() do
		if model:IsA("Model") and model:GetAttribute("WeaponTarget") == true then
			consider(model, nil)
		end
	end
	table.sort(result, function(a, b)
		return a.Distance < b.Distance
	end)
	return result
end

local function lineOfSight(from: Vector3, to: Vector3, ignore: { Instance }): boolean
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = ignore
	params.RespectCanCollide = true
	local hit = workspace:Raycast(from, to - from, params)
	return hit == nil
end

-- Explosión: daño que baja con la distancia (100 % en el centro, 40 % en el borde) a los
-- que no estén tras una pared. Devuelve a cuántos alcanzó.
function DamageService.Explode(attacker: Player?, position: Vector3, radius: number, damage: number, knockback: number, info: HitInfo): number
	local ignore: { Instance } = {}
	for _, player in Players:GetPlayers() do
		if player.Character then
			table.insert(ignore, player.Character)
		end
	end
	local count = 0
	for _, target in DamageService.CharactersInRadius(position, radius) do
		if attacker and target.Player == attacker then
			continue
		end
		-- El cuerpo del propio objetivo nunca cuenta como pared
		local exclude = table.clone(ignore)
		table.insert(exclude, target.Model)
		if not lineOfSight(position + Vector3.new(0, 1, 0), target.Root.Position, exclude) then
			continue
		end
		local falloff = 1 - 0.6 * math.clamp(target.Distance / radius, 0, 1)
		local hitInfo: HitInfo = {
			Source = info.Source,
			Knockback = knockback * falloff,
			From = position,
		}
		local result = DamageService.Apply(attacker, target.Model, damage * falloff, hitInfo)
		if result ~= "none" then
			count += 1
		end
	end
	return count
end

return DamageService
