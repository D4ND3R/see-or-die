--[[
	ClipLibrary
	Tipo: ModuleScript
	Ruta: StarterPlayer > StarterPlayerScripts > CustomMovementController > Modules > ClipLibrary

	Carga y cachea los KeyframeSequences de ReplicatedStorage (Animation.Clips.FolderPath)
	como KeyframeClip. Compartido por el personaje local y por los jugadores remotos, así
	que cada clip se compila una sola vez por cliente.

	Para los clips de locomoción calcula FootPhase: la fracción del ciclo en la que el pie
	derecho está más adelantado. Así caminar y correr se mezclan con los pies en la misma
	fase aunque cada animación empiece en un momento distinto del paso.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Modules = script.Parent
local Util = require(Modules:WaitForChild("Util"))
local KeyframeClip = require(Modules:WaitForChild("KeyframeClip"))
local AnimationSpec = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Modules"):WaitForChild("AnimationSpec"))

local ClipLibrary = {}

-- C0/C1 estándar de "Right Hip" en R6 (para medir la fase del pie derecho)
local RIGHT_HIP_C0 = CFrame.new(1, -1, 0, 0, 0, 1, 0, 1, 0, -1, 0, 0)
local RIGHT_HIP_C1_INVERSE = CFrame.new(0.5, 1, 0, 0, 0, 1, 0, 1, 0, -1, 0, 0):Inverse()
local FOOT_PHASE_SAMPLES = 64

local folderPath: { string } = { "Shared", "Animations" }
local cache: { [string]: any } = {}
local failed: { [string]: boolean } = {}
local footPhaseComputed: { [any]: boolean } = {}

function ClipLibrary.Init(config)
	local clips = config.Animation.Clips
	if clips and clips.FolderPath then
		folderPath = clips.FolderPath
	end
end

local function getFolder(): Instance?
	local current: Instance? = ReplicatedStorage
	for _, name in folderPath do
		current = current and current:FindFirstChild(name)
	end
	return current
end

-- Devuelve el clip compilado o nil. Si la carpeta aún no ha llegado al cliente no se
-- marca como fallido, para volver a intentarlo más tarde.
-- value: ruta del clip o cualquier valor de AnimationSpec. Las animaciones de Roblox no
-- son clips: devuelven nil (las reproduce el Animator, ver AnimationController).
function ClipLibrary.Get(value: any)
	local spec = AnimationSpec.Resolve(value)
	if not spec or spec.FromRoblox then
		return nil
	end
	local name = spec.Path :: string
	local cached = cache[name]
	if cached then
		return cached
	end
	if failed[name] then
		return nil
	end
	local folder = getFolder()
	if not folder then
		return nil
	end
	-- "Carpeta/Nombre" busca dentro de subcarpetas (p. ej. "Emotes/Griddy")
	local sequence: Instance? = folder
	for part in string.gmatch(name, "[^/]+") do
		sequence = sequence and sequence:FindFirstChild(part)
	end
	if not sequence or not sequence:IsA("KeyframeSequence") then
		failed[name] = true
		Util.WarnOnce(
			"MissingClip" .. name,
			("No se encontró el KeyframeSequence %q en ReplicatedStorage.%s; se usa la animación procedural."):format(
				name,
				table.concat(folderPath, ".")
			)
		)
		return nil
	end
	local clip = KeyframeClip.fromKeyframeSequence(sequence)
	if not clip or clip.Length <= 0 then
		failed[name] = true
		Util.WarnOnce("EmptyClip" .. name, ("El KeyframeSequence %q no tiene poses de R6."):format(name))
		return nil
	end
	cache[name] = clip
	return clip
end

-- Fracción 0–1 del ciclo en la que el pie derecho va más adelantado (se calcula una vez).
function ClipLibrary.GetFootPhase(clip): number
	if footPhaseComputed[clip] then
		return clip.FootPhase
	end
	footPhaseComputed[clip] = true
	local sample: { [string]: CFrame } = {}
	local bestPhase, bestForward = 0, -math.huge
	for index = 0, FOOT_PHASE_SAMPLES - 1 do
		local phase = index / FOOT_PHASE_SAMPLES
		table.clear(sample)
		clip:Sample(phase * clip.Length, true, sample)
		local transform = sample.RightHip
		if not transform then
			return 0
		end
		local leg = RIGHT_HIP_C0 * transform * RIGHT_HIP_C1_INVERSE
		-- El pie va hacia -Z (delante del torso) cuando el eje Y de la pierna apunta a +Z
		local forward = leg.UpVector.Z
		if forward > bestForward then
			bestForward = forward
			bestPhase = phase
		end
	end
	clip.FootPhase = bestPhase
	return bestPhase
end

return ClipLibrary
