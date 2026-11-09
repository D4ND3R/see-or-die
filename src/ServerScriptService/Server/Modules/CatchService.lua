--!strict
--[[
	CatchService
	Tipo: ModuleScript (servidor)
	Ruta: ServerScriptService > Server > Modules > CatchService

	Atrapar en los modos de atrapar (ModesConfig.Modes.<Id>.Catch: Tag, King). No hay
	armas: el cliente (CatchClient) manda "Catch" por CatchRemote al hacer clic al vacío y
	reproduce la animación (AnimationsConfig.Catch, se replica sola).

	El servidor comprueba:
	  · que el modo actual sea de atrapar y que el jugador tenga el rol que atrapa (By);
	    los que huyen no pueden;
	  · cooldown (GameplayConfig.Catch.Cooldown), vivo, sin aturdir/congelar;
	  · alcance con la hitbox con lag compensation: el objetivo se mira donde estaba cuando
	    el atacante lo vio (LagCompensation), dentro de Range por delante (cono MinDot) o
	    de CloseRange en cualquier dirección. Se queda con el más cercano.
	Si acierta, aplica DamageService.Apply con 0 de daño: la regla del modo decide
	("push") y su OnHit hace el cambio (pasarla / robar la corona).
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local SettingsFolder = ReplicatedStorage:WaitForChild("Settings")
local GameplayConfig = require(SettingsFolder:WaitForChild("GameplayConfig")) :: any
local ModesConfig = require(SettingsFolder:WaitForChild("ModesConfig")) :: any
local DamageService = require(script.Parent:WaitForChild("DamageService")) :: any
local LagCompensation = require(script.Parent:WaitForChild("LagCompensation")) :: any
local NoiseMeterService = require(script.Parent:WaitForChild("NoiseMeterService")) :: any

local settings = GameplayConfig.Catch

local CatchService = {}

local lastCatch: { [Player]: number } = {}
local started = false

local function rootOf(model: Model?): BasePart?
	local root = model and model:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root else nil
end

-- Rol que atrapa en el modo actual (nil = no es un modo de atrapar)
function CatchService.CatcherRole(): string?
	if workspace:GetAttribute("RoundStatus") ~= "ingame" then
		return nil
	end
	local mode = ModesConfig.Get(workspace:GetAttribute("RoundMode"))
	return mode and mode.Catch and mode.Catch.By or nil
end

function CatchService.CanCatch(player: Player): boolean
	local role = CatchService.CatcherRole()
	if not role or player:GetAttribute("Status") ~= "game" or player:GetAttribute("Role") ~= role then
		return false
	end
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not character or not humanoid or humanoid.Health <= 0 then
		return false
	end
	if DamageService.IsStunned(character) or character:GetAttribute("MovementLocked") == true or character:GetAttribute("Frozen") == true then
		return false
	end
	return true
end

-- El objetivo más cercano dentro del alcance (posiciones rebobinadas)
local function findTarget(player: Player, root: BasePart): Model?
	local look = root.CFrame.LookVector
	local flatLook = Vector3.new(look.X, 0, look.Z)
	flatLook = if flatLook.Magnitude > 0.01 then flatLook.Unit else Vector3.new(0, 0, -1)
	-- El atacante va algo por delante de su copia en el servidor
	local velocity = root.AssemblyLinearVelocity
	local lead = math.min(Vector3.new(velocity.X, 0, velocity.Z).Magnitude * 0.15, 4)
	local best: Model? = nil
	local bestDistance = math.huge
	for _, other in Players:GetPlayers() do
		-- Solo los que huyen (otro rol): en King el rey, en Tag los supervivientes
		if other == player or other:GetAttribute("Status") ~= "game" or other:GetAttribute("Role") == player:GetAttribute("Role") then
			continue
		end
		local character = other.Character
		local otherRoot = rootOf(character)
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		if not character or not otherRoot or not humanoid or humanoid.Health <= 0 then
			continue
		end
		local past = LagCompensation.RootAt(character, LagCompensation.RewindTime(player, character))
		local position = if past then past.Position else otherRoot.Position
		for _, candidate in { position, otherRoot.Position } do
			local offset = candidate - root.Position
			local flat = Vector3.new(offset.X, 0, offset.Z)
			local distance = flat.Magnitude
			if math.abs(offset.Y) > 6 then
				continue
			end
			local inFront = distance > 0.01 and flat.Unit:Dot(flatLook) >= settings.MinDot
			local ok = distance <= settings.CloseRange + lead or (inFront and distance <= settings.Range + lead)
			if ok and distance < bestDistance then
				bestDistance = distance
				best = character
			end
		end
	end
	return best
end

local function onCatch(player: Player)
	local now = os.clock()
	if now - (lastCatch[player] or 0) < settings.Cooldown * 0.85 then
		return -- un poco de margen por la latencia
	end
	if not CatchService.CanCatch(player) then
		return
	end
	lastCatch[player] = now
	local character = player.Character :: Model
	local root = rootOf(character)
	if not root then
		return
	end
	character:SetAttribute("CatchStamp", workspace:GetServerTimeNow())
	NoiseMeterService.Add(player, "Attack")
	local target = findTarget(player, root)
	if target then
		DamageService.Apply(player, target, 0, {
			Source = "Catch",
			Melee = true, -- el parry también para un intento de atrapar
			Knockback = settings.Knockback,
			From = root.Position,
		})
	end
end

function CatchService.Start()
	if started then
		return
	end
	started = true
	local remotes = ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Remotes")
	local remote = remotes:FindFirstChild("CatchRemote")
	if not remote then
		remote = Instance.new("RemoteEvent")
		remote.Name = "CatchRemote"
		remote.Parent = remotes
	end
	(remote :: RemoteEvent).OnServerEvent:Connect(function(player: Player, action: unknown)
		if action == "Catch" then
			onCatch(player)
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		lastCatch[player] = nil
	end)
end

return CatchService
