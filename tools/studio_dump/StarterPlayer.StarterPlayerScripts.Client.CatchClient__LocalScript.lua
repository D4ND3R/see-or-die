--!strict
--[[
	CatchClient
	Tipo: LocalScript
	Ruta: StarterPlayer > StarterPlayerScripts > Client > CatchClient

	Atrapar en los modos de atrapar (ModesConfig.Modes.<Id>.Catch: Tag, King), sin arma:
	  · Clic izquierdo al vacío (si el clic cae en un botón o panel de la UI, no cuenta),
	    toque en el mundo (móvil) o RT (mando).
	  · Solo si tienes el rol que atrapa (los que huyen no pueden) y no está en cooldown.
	  · Reproduce la animación AnimationsConfig.Catch (de Roblox: se replica sola) y avisa
	    al servidor (CatchRemote), que comprueba el alcance y aplica la regla del modo.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local SettingsFolder = ReplicatedStorage:WaitForChild("Settings")
local GameplayConfig = require(SettingsFolder:WaitForChild("GameplayConfig")) :: any
local ModesConfig = require(SettingsFolder:WaitForChild("ModesConfig")) :: any
local AnimationsConfig = require(SettingsFolder:WaitForChild("AnimationsConfig")) :: any
local Controllers = ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Controllers")
local SfxController = require(Controllers:WaitForChild("SfxController"))
local CatchRemote = ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Remotes"):WaitForChild("CatchRemote") :: RemoteEvent

local settings = GameplayConfig.Catch
local player = Players.LocalPlayer

local readyAt = 0
local track: AnimationTrack? = nil
local trackAnimator: Animator? = nil

local function catcherRole(): string?
	if workspace:GetAttribute("RoundStatus") ~= "ingame" then
		return nil
	end
	local mode = ModesConfig.Get(workspace:GetAttribute("RoundMode"))
	return mode and mode.Catch and mode.Catch.By or nil
end

local function canCatch(): boolean
	local role = catcherRole()
	if not role or player:GetAttribute("Status") ~= "game" or player:GetAttribute("Role") ~= role then
		return false
	end
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not character or not humanoid or humanoid.Health <= 0 then
		return false
	end
	local stunnedUntil = character:GetAttribute("StunnedUntil")
	if type(stunnedUntil) == "number" and workspace:GetServerTimeNow() < stunnedUntil then
		return false
	end
	return character:GetAttribute("MovementLocked") ~= true and character:GetAttribute("Frozen") ~= true
end

local function playAnimation()
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local animator = humanoid and humanoid:FindFirstChildOfClass("Animator")
	if not animator then
		return
	end
	if trackAnimator ~= animator then
		local animation = Instance.new("Animation")
		animation.AnimationId = AnimationsConfig.Catch
		local ok, loaded = pcall(function()
			return animator:LoadAnimation(animation)
		end)
		track = if ok then loaded else nil
		trackAnimator = animator
		if track then
			track.Priority = Enum.AnimationPriority.Action2
			track.Looped = false
		end
	end
	if track then
		track:Play(0.05, 1, settings.AnimationSpeed or 1)
	end
end

local function tryCatch()
	if os.clock() < readyAt or not canCatch() then
		return
	end
	readyAt = os.clock() + settings.Cooldown
	playAnimation()
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if settings.Sound and root and root:IsA("BasePart") then
		SfxController.PlayAt(settings.Sound, root)
	end
	CatchRemote:FireServer("Catch")
end

-- Clic al vacío: gameProcessed = el clic cayó en un botón o panel de la UI
UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessed: boolean)
	if gameProcessed then
		return
	end
	if input.UserInputType == Enum.UserInputType.MouseButton1 or input.KeyCode == settings.GamepadKey then
		tryCatch()
	end
end)

-- Móvil: toque en el mundo (no en botones, joystick ni al arrastrar la cámara)
UserInputService.TouchTapInWorld:Connect(function(_position: Vector2, processedByUI: boolean)
	if not processedByUI then
		tryCatch()
	end
end)
