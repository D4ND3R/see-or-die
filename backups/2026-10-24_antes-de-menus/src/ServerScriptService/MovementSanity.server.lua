--[[
	MovementSanity (OPCIONAL)
	Tipo: Script
	Ruta: ServerScriptService > MovementSanity

	El cliente tiene la propiedad de red de su personaje, así que su velocidad real llega
	al servidor a través de la física replicada (el WalkSpeed escrito en el cliente no se
	replica). Este script mide el desplazamiento horizontal de cada jugador y lo compara
	con la velocidad máxima de MovementConfig. No confía en ningún dato enviado por el cliente.

	Por defecto solo registra avisos (Server.Action = "Log"). "Rubberband" devuelve al
	jugador a su última posición válida. Ojo con falsos positivos: empujones físicos,
	explosiones o cintas transportadoras.

	No se cuentan avisos durante las ventanas que marca el propio servidor:
	  · "DashStamp" en el personaje (AbilityService, tras validar el cooldown del dash).
	  · "TeleportedAt" en el personaje (PlayerManager:Teleport / MoveCharacter).
	Un teletransporte que no venga del servidor SÍ cuenta como aviso.

	Si el servidor cambia la velocidad de un jugador, usa los atributos del personaje de
	MovementConfig.SpeedAttributes: los leen tanto el cliente como esta comprobación.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local MovementConfig = require(ReplicatedStorage:WaitForChild("MovementShared"):WaitForChild("MovementConfig"))
local settings = MovementConfig.Server

if not settings.SanityCheckEnabled then
	return
end

local records = {}
local accumulator = 0

local function maxAllowedSpeed(character: Model): number
	local movement = MovementConfig.Movement
	local base = math.max(
		movement.WalkSpeed,
		movement.RunSpeed,
		if movement.SprintEnabled then movement.SprintSpeed else 0,
		movement.SwimSpeed
	)
	-- Solo cuentan los multiplicadores que suben la velocidad (rol del ciego, adrenalina...)
	local multiplier = 1
	for _, attribute in MovementConfig.SpeedAttributes or { "MovementSpeedMultiplier" } do
		local value = character:GetAttribute(attribute)
		if type(value) == "number" and value > 1 then
			multiplier *= value
		end
	end
	return base * multiplier * settings.Tolerance + settings.Slack
end

-- true si el servidor autorizó hace poco un movimiento rápido (dash o teletransporte)
local function inGraceWindow(character: Model): boolean
	local now = workspace:GetServerTimeNow()
	local dashStamp = character:GetAttribute("DashStamp")
	if type(dashStamp) == "number" and now - dashStamp < settings.DashGraceTime then
		return true
	end
	local teleportedAt = character:GetAttribute("TeleportedAt")
	if type(teleportedAt) == "number" and now - teleportedAt < settings.TeleportGraceTime then
		return true
	end
	return false
end

RunService.Heartbeat:Connect(function(dt: number)
	accumulator += dt
	if accumulator < settings.Interval then
		return
	end
	local elapsed = accumulator
	accumulator = 0

	for _, player in Players:GetPlayers() do
		local character = player.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if not (humanoid and root and root:IsA("BasePart")) or humanoid.Health <= 0 or humanoid.Sit or root.Anchored then
			records[player] = nil
			continue
		end

		local record = records[player]
		local position = root.Position
		if not record or record.Character ~= character then
			records[player] = { Character = character, Position = position, Strikes = 0, SafeCFrame = root.CFrame }
			continue
		end

		if inGraceWindow(character) then
			record.Strikes = 0
		else
			local delta = position - record.Position
			local speed = Vector3.new(delta.X, 0, delta.Z).Magnitude / elapsed
			if speed > maxAllowedSpeed(character) then
				record.Strikes += 1
			else
				record.Strikes = math.max(0, record.Strikes - settings.StrikeDecay)
			end
			if record.Strikes >= settings.StrikesToFlag then
				record.Strikes = 0
				warn(("[MovementSanity] %s superó la velocidad permitida (%.1f studs/s)."):format(player.Name, speed))
				if settings.Action == "Rubberband" then
					root.CFrame = record.SafeCFrame
					root.AssemblyLinearVelocity = Vector3.zero
					position = record.SafeCFrame.Position
				end
			end
		end
		if record.Strikes == 0 then
			record.SafeCFrame = root.CFrame
		end
		record.Position = position
	end
end)

Players.PlayerRemoving:Connect(function(player)
	records[player] = nil
end)
