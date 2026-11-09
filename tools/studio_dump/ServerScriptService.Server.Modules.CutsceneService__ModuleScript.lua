--!strict
--[[
	CutsceneService
	Tipo: ModuleScript (servidor)
	Ruta: ServerScriptService > Server > Modules > CutsceneService

	Escenario de los ganadores para la cinemática de fin de ronda.

	  · Snapshot(players): al empezar la ronda guarda una copia del personaje de cada
	    participante (así se pueden mostrar aunque hayan muerto o salido del mapa).
	  · Show(winners): coloca las copias de los ganadores sobre los podios del escenario
	    (Workspace > WinnerStage > Pads > Pad1..Pad8) y las pone a celebrar.
	  · Clear(): quita las copias.

	WinnerStage es editable en Studio (lo crea tools/world/build_world.luau). Sus partes
	CameraStart y CameraEnd marcan el recorrido de la cámara (CutsceneClient).
]]

local Players = game:GetService("Players")
local ServerStorage = game:GetService("ServerStorage")
local RunService = game:GetService("RunService")

assert(RunService:IsServer(), "CutsceneService solo funciona en el servidor")

-- Celebraciones de los ganadores: se cambian en Settings > AnimationsConfig.Victory
local CELEBRATIONS: { string } = require(game:GetService("ReplicatedStorage"):WaitForChild("Settings"):WaitForChild("AnimationsConfig")).Victory
local MAX_SHOWN = 8
local AnimationSpec = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Modules"):WaitForChild("AnimationSpec"))

local CutsceneService = {}

local snapshots: { [Player]: Model } = {}
local shown: { Model } = {}

local function storage(): Folder
	local existing = ServerStorage:FindFirstChild("RoundSnapshots")
	if existing and existing:IsA("Folder") then
		return existing
	end
	local folder = Instance.new("Folder")
	folder.Name = "RoundSnapshots"
	folder.Parent = ServerStorage
	return folder
end

local function strip(model: Model)
	for _, item in model:GetDescendants() do
		if item:IsA("LuaSourceContainer") or item:IsA("Tool") or item:IsA("ForceField") or item:IsA("Highlight") then
			item:Destroy()
		elseif item:IsA("BillboardGui") then
			item:Destroy()
		end
	end
	for _, item in model:GetDescendants() do
		if item:IsA("BasePart") then
			item.Anchored = false
			item.CanCollide = false
			item.CanTouch = false
			item.CanQuery = false
		end
	end
end

local function takeSnapshot(player: Player)
	local character = player.Character
	if not character then
		return
	end
	local previous = character.Archivable
	character.Archivable = true
	local ok, clone = pcall(function()
		return character:Clone()
	end)
	character.Archivable = previous
	if ok and clone then
		local copy = clone :: Model
		strip(copy)
		copy.Name = "Winner_" .. player.UserId
		copy:SetAttribute("UserId", player.UserId)
		copy:SetAttribute("DisplayName", player.DisplayName)
		copy.Parent = storage()
		local old = snapshots[player]
		if old then
			old:Destroy()
		end
		snapshots[player] = copy
	end
end

function CutsceneService.Snapshot(players: { Player })
	CutsceneService.ClearSnapshots()
	for _, player in players do
		takeSnapshot(player)
	end
end

function CutsceneService.ClearSnapshots()
	for _, model in snapshots do
		model:Destroy()
	end
	table.clear(snapshots)
end

local function getStage(): Model?
	local stage = workspace:FindFirstChild("WinnerStage")
	return if stage and stage:IsA("Model") then stage else nil
end

-- Coloca a los ganadores en el escenario. Devuelve los UserIds mostrados.
function CutsceneService.Show(winners: { Player }): { number }
	CutsceneService.Clear()
	local stage = getStage()
	local pads = stage and stage:FindFirstChild("Pads")
	if not stage or not pads then
		warn("[CutsceneService] Falta Workspace > WinnerStage > Pads: la cinemática no muestra personajes.")
		return {}
	end
	local ids: { number } = {}
	local index = 0
	for _, player in winners do
		local snapshot = snapshots[player]
		if not snapshot then
			-- Sin copia (entró a mitad): se usa su personaje actual si lo tiene
			takeSnapshot(player)
			snapshot = snapshots[player]
		end
		if not snapshot or index >= MAX_SHOWN then
			continue
		end
		index += 1
		local pad = pads:FindFirstChild("Pad" .. index)
		if not pad or not pad:IsA("BasePart") then
			break
		end
		local model = snapshot:Clone()
		local root = model:FindFirstChild("HumanoidRootPart")
		local humanoid = model:FindFirstChildOfClass("Humanoid")
		if not root or not root:IsA("BasePart") or not humanoid then
			model:Destroy()
			continue
		end
		humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
		humanoid.PlatformStand = false
		humanoid.Health = humanoid.MaxHealth
		model:PivotTo(pad.CFrame * CFrame.new(0, pad.Size.Y / 2 + 3, 0))
		root.Anchored = true
		model.Parent = stage
		table.insert(shown, model)
		table.insert(ids, player.UserId)
		local animator = humanoid:FindFirstChildOfClass("Animator") or Instance.new("Animator")
		animator.Parent = humanoid
		task.spawn(function()
			-- Solo animaciones de Roblox: el servidor no tiene animador procedural
			local spec = AnimationSpec.Resolve(CELEBRATIONS[(index - 1) % #CELEBRATIONS + 1])
			if not spec or not spec.FromRoblox then
				return
			end
			local animation = Instance.new("Animation")
			animation.AnimationId = spec.Id :: string
			local ok, track = pcall(function()
				return (animator :: Animator):LoadAnimation(animation)
			end)
			if ok and track then
				track.Looped = true
				track.Priority = Enum.AnimationPriority.Action
				track:Play()
			end
		end)
	end
	return ids
end

function CutsceneService.Clear()
	for _, model in shown do
		model:Destroy()
	end
	table.clear(shown)
end

Players.PlayerRemoving:Connect(function(player)
	local snapshot = snapshots[player]
	if snapshot then
		-- Se conserva hasta el final de la ronda por si ganó; se borra con ClearSnapshots
		snapshot:SetAttribute("Left", true)
	end
end)

return CutsceneService
