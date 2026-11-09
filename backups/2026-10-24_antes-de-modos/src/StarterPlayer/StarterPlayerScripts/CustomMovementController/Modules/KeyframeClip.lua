--[[
	KeyframeClip
	Tipo: ModuleScript
	Ruta: StarterPlayer > StarterPlayerScripts > CustomMovementController > Modules > KeyframeClip

	Reproduce un KeyframeSequence (lo que guarda el Animation Editor) SIN publicarlo.
	Una animación publicada solo se reproduce si pertenece al dueño de la experiencia;
	un KeyframeSequence guardado en ReplicatedStorage, en cambio, lo puede leer cualquier
	cliente. Este módulo lo compila una vez a pistas por articulación y lo muestrea:

	  KeyframeSequence
	    Keyframe (Time)
	      Pose "HumanoidRootPart"
	        Pose "Torso"  (CFrame = Motor6D.Transform del RootJoint)
	          Pose "Head", "Right Arm", "Left Arm", "Right Leg", "Left Leg"

	Sample() devuelve Transform en el espacio de cada Motor6D. ProceduralAnimator los pasa
	a su convención de poses con R6Rig:TransformToPose y los mezcla con el resto de capas.
]]

local TweenService = game:GetService("TweenService")

local KeyframeClip = {}
KeyframeClip.__index = KeyframeClip

-- Nombre de la Pose (Part1 del Motor6D) → nombre de la articulación en R6Rig
local JOINT_BY_PART = {
	Torso = "Root",
	Head = "Neck",
	["Right Arm"] = "RightShoulder",
	["Left Arm"] = "LeftShoulder",
	["Right Leg"] = "RightHip",
	["Left Leg"] = "LeftHip",
}

local TWEEN_STYLE = {
	[Enum.PoseEasingStyle.Cubic] = Enum.EasingStyle.Cubic,
	[Enum.PoseEasingStyle.CubicV2] = Enum.EasingStyle.Cubic,
	[Enum.PoseEasingStyle.Elastic] = Enum.EasingStyle.Elastic,
	[Enum.PoseEasingStyle.Bounce] = Enum.EasingStyle.Bounce,
}

-- En los estilos antiguos (Cubic, Elastic, Bounce) In y Out están invertidos respecto a
-- TweenService. CubicV2 corrige eso.
local LEGACY_STYLE = {
	[Enum.PoseEasingStyle.Cubic] = true,
	[Enum.PoseEasingStyle.Elastic] = true,
	[Enum.PoseEasingStyle.Bounce] = true,
}

local function tweenDirection(direction: Enum.PoseEasingDirection, legacy: boolean): Enum.EasingDirection
	if direction == Enum.PoseEasingDirection.InOut then
		return Enum.EasingDirection.InOut
	end
	local isIn = direction == Enum.PoseEasingDirection.In
	if legacy then
		isIn = not isIn
	end
	return if isIn then Enum.EasingDirection.In else Enum.EasingDirection.Out
end

local function ease(alpha: number, style: Enum.PoseEasingStyle, direction: Enum.PoseEasingDirection): number
	if style == Enum.PoseEasingStyle.Linear then
		return alpha
	elseif style == Enum.PoseEasingStyle.Constant then
		return 0
	end
	local tweenStyle = TWEEN_STYLE[style]
	if not tweenStyle then
		return alpha
	end
	return TweenService:GetValue(alpha, tweenStyle, tweenDirection(direction, LEGACY_STYLE[style] == true))
end

-- Compila un KeyframeSequence. Devuelve nil si no contiene ninguna pose de R6.
function KeyframeClip.fromKeyframeSequence(sequence: KeyframeSequence)
	local keyframes: { Keyframe } = {}
	for _, instance in sequence:GetKeyframes() do
		if instance:IsA("Keyframe") then
			table.insert(keyframes, instance)
		end
	end
	table.sort(keyframes, function(a, b)
		return a.Time < b.Time
	end)

	local tracks = {}
	local length = 0
	for _, keyframe in keyframes do
		local time = keyframe.Time
		length = math.max(length, time)
		for _, descendant in keyframe:GetDescendants() do
			if not descendant:IsA("Pose") then
				continue
			end
			local jointName = JOINT_BY_PART[descendant.Name]
			if not jointName or descendant.Weight <= 0 then
				continue
			end
			local track = tracks[jointName]
			if not track then
				track = { Times = {}, CFrames = {}, Styles = {}, Directions = {} }
				tracks[jointName] = track
			end
			local count = #track.Times
			if count > 0 and math.abs(track.Times[count] - time) < 1e-4 then
				-- Dos poses en el mismo instante: gana la última
				track.CFrames[count] = descendant.CFrame
				track.Styles[count] = descendant.EasingStyle
				track.Directions[count] = descendant.EasingDirection
			else
				table.insert(track.Times, time)
				table.insert(track.CFrames, descendant.CFrame)
				table.insert(track.Styles, descendant.EasingStyle)
				table.insert(track.Directions, descendant.EasingDirection)
			end
		end
	end

	if next(tracks) == nil then
		return nil
	end
	return setmetatable({
		Name = sequence.Name,
		Length = length,
		Looped = sequence.Loop,
		Tracks = tracks,
		FootPhase = 0, -- lo calcula ClipLibrary para los clips de locomoción
	}, KeyframeClip)
end

local function sampleTrack(track, time: number): CFrame
	local times = track.Times
	local count = #times
	if count == 1 or time <= times[1] then
		return track.CFrames[1]
	elseif time >= times[count] then
		return track.CFrames[count]
	end
	-- Búsqueda binaria del último keyframe con Time <= time
	local low, high = 1, count
	while high - low > 1 do
		local middle = (low + high) // 2
		if times[middle] <= time then
			low = middle
		else
			high = middle
		end
	end
	local span = times[high] - times[low]
	local alpha = if span > 1e-6 then (time - times[low]) / span else 0
	alpha = ease(alpha, track.Styles[low], track.Directions[low])
	return track.CFrames[low]:Lerp(track.CFrames[high], alpha)
end

-- Escribe en `out` el Transform de cada articulación con pistas en el instante `time`.
-- Las articulaciones sin pistas no se tocan, así que conviene limpiar `out` antes.
function KeyframeClip:Sample(time: number, looped: boolean, out: { [string]: CFrame })
	local length = self.Length
	local t = time
	if length <= 0 then
		t = 0
	elseif looped then
		t = time % length
	else
		t = math.clamp(time, 0, length)
	end
	for jointName, track in self.Tracks do
		out[jointName] = sampleTrack(track, t)
	end
	return out
end

return KeyframeClip
