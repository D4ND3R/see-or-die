--!strict
--[[
	EffectsClient
	Tipo: LocalScript
	Ruta: StarterPlayer > StarterPlayerScripts > Client > EffectsClient

	Efectos del mundo que no dependen de una tecla propia:
	  · EffectRemote: efectos que manda el servidor (EffectService / EffectsConfig):
	    golpes, escudo, adrenalina, sigilo...
	  · Eliminaciones: efecto y sonido cuando muere un jugador en partida.
	  · Llegada al mapa: efecto al teletransportarse (atributo TeleportedAt).
	  · Salto y aterrizaje del personaje propio.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SettingsFolder = game:GetService("ReplicatedStorage"):WaitForChild("Settings")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Controllers = Shared:WaitForChild("Controllers")
local EffectsConfig = require(SettingsFolder:WaitForChild("EffectsConfig"))
local SfxController = require(Controllers:WaitForChild("SfxController"))
local VfxController = require(Controllers:WaitForChild("VfxController"))
local GroundFx = require(Controllers:WaitForChild("GroundFx"))
local CameraShake = require(Controllers:WaitForChild("CameraShake"))
local EffectRemote = Shared:WaitForChild("Remotes"):WaitForChild("EffectRemote") :: RemoteEvent

local player = Players.LocalPlayer
local HARD_LANDING = 0.45 -- intensidad (0–1) a partir de la que suena el aterrizaje fuerte

--------------------------------------------------------------------------------
-- Efectos del servidor
--------------------------------------------------------------------------------
EffectRemote.OnClientEvent:Connect(function(name: string, target: Vector3 | BasePart)
	local effect = (EffectsConfig :: any)[name]
	if not effect then
		return
	end
	local valid = typeof(target) == "Vector3" or (typeof(target) == "Instance" and (target :: Instance):IsA("BasePart"))
	if not valid then
		return
	end
	if effect.Vfx then
		VfxController.Play(effect.Vfx, target, { Follow = effect.Follow == true, Scale = effect.Scale })
	end
	if effect.Sound then
		SfxController.PlayAt(effect.Sound, target)
	end
	-- Rocas del suelo y sacudida de cámara (EffectsConfig > Ground / Shake)
	if effect.Ground then
		GroundFx.Play(effect.Ground, target)
	end
	if effect.Shake then
		local position = if typeof(target) == "Vector3" then target else (target :: BasePart).Position
		CameraShake.ShakeAt(position, effect.Shake.Radius or 40, effect.Shake.Power or 0.4, effect.Shake.Time)
	end
end)

--------------------------------------------------------------------------------
-- Eliminaciones y llegadas
--------------------------------------------------------------------------------
local function rootOf(character: Model): BasePart?
	local root = character:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root else nil
end

local function watchCharacter(owner: Player, character: Model)
	local humanoid = character:WaitForChild("Humanoid", 10)
	if humanoid and humanoid:IsA("Humanoid") then
		humanoid.Died:Connect(function()
			if owner:GetAttribute("Status") ~= "game" and owner:GetAttribute("Playing") ~= true then
				return
			end
			local root = rootOf(character)
			if root then
				VfxController.Play("Elimination", root.Position)
				SfxController.PlayAt("Elimination", root.Position)
			end
		end)
	end
	character:GetAttributeChangedSignal("TeleportedAt"):Connect(function()
		-- El atributo se pone justo antes de mover el personaje
		task.delay(0.15, function()
			local root = rootOf(character)
			if root and owner:GetAttribute("Status") == "game" then
				VfxController.Play("SpawnArrival", root.Position - Vector3.new(0, 2.5, 0))
				SfxController.PlayAt("SpawnArrival", root.Position, { Volume = if owner == player then 1 else 0.6 })
			end
		end)
	end)
end

local function watchPlayer(other: Player)
	if other.Character then
		task.spawn(watchCharacter, other, other.Character)
	end
	other.CharacterAdded:Connect(function(character)
		watchCharacter(other, character)
	end)
end

for _, other in Players:GetPlayers() do
	watchPlayer(other)
end
Players.PlayerAdded:Connect(watchPlayer)

--------------------------------------------------------------------------------
-- Salto y aterrizaje propios (MovementController del sistema de movimiento)
--------------------------------------------------------------------------------
task.spawn(function()
	local playerScripts = player:WaitForChild("PlayerScripts")
	local controller = playerScripts:WaitForChild("CustomMovementController", 30)
	local movementModules = controller and controller:WaitForChild("Modules", 10)
	local module = movementModules and movementModules:WaitForChild("MovementController", 10)
	if not module or not module:IsA("ModuleScript") then
		return
	end
	local movementController = require(module) :: any
	movementController.Landed:Connect(function(intensity: number)
		local character = player.Character
		local root = character and rootOf(character)
		if not root then
			return
		end
		if intensity >= HARD_LANDING then
			SfxController.PlayAt("LandHard", root)
			VfxController.Play("LandingDust", root.Position - Vector3.new(0, 2.8, 0))
		else
			SfxController.PlayAt("LandSoft", root)
		end
	end)
end)

local function watchJumps(character: Model)
	local humanoid = character:WaitForChild("Humanoid", 10)
	if not humanoid or not humanoid:IsA("Humanoid") then
		return
	end
	humanoid.StateChanged:Connect(function(_old, new)
		if new == Enum.HumanoidStateType.Jumping then
			local root = rootOf(character)
			if root then
				SfxController.PlayAt("Jump", root)
			end
		end
	end)
end
if player.Character then
	task.spawn(watchJumps, player.Character)
end
player.CharacterAdded:Connect(watchJumps)
