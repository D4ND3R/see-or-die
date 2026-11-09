--[[
	R6Rig
	Tipo: ModuleScript
	Ruta: StarterPlayer > StarterPlayerScripts > CustomMovementController > Modules > R6Rig

	Valida y envuelve la estructura real de un personaje R6 clásico:

	  HumanoidRootPart ── RootJoint ──────── Torso
	  Torso ──────────── Neck ────────────── Head
	  Torso ──────────── Right Shoulder ──── Right Arm
	  Torso ──────────── Left Shoulder ───── Left Arm
	  Torso ──────────── Right Hip ───────── Right Leg
	  Torso ──────────── Left Hip ────────── Left Leg

	Los Motor6D se localizan por las partes que unen (Part0/Part1), no solo por su nombre,
	para tolerar rigs R6 con articulaciones renombradas. No usa ninguna parte de R15.

	Convención de poses: cada pose es un CFrame expresado en el espacio de Part0 con el
	pivote en la articulación (ejes del torso: X derecha, Y arriba, -Z delante).
	SetPose la convierte al espacio del Motor6D: Transform = Rot(C0)⁻¹ · pose · Rot(C0).
]]

local R6Rig = {}
R6Rig.__index = R6Rig

R6Rig.JointNames = { "Root", "Neck", "RightShoulder", "LeftShoulder", "RightHip", "LeftHip" }

local JOINT_PARTS = {
	Root = { "HumanoidRootPart", "Torso" },
	Neck = { "Torso", "Head" },
	RightShoulder = { "Torso", "Right Arm" },
	LeftShoulder = { "Torso", "Left Arm" },
	RightHip = { "Torso", "Right Leg" },
	LeftHip = { "Torso", "Left Leg" },
}

local function getPart(character: Model, name: string): BasePart?
	local part = character:FindFirstChild(name)
	if part and part:IsA("BasePart") then
		return part
	end
	return nil
end

local function findMotor(part0: BasePart, part1: BasePart): Motor6D?
	for _, container in { part0, part1 } do
		for _, child in container:GetChildren() do
			if child:IsA("Motor6D") and child.Part0 == part0 and child.Part1 == part1 then
				return child
			end
		end
	end
	return nil
end

-- Intenta construir el rig sin esperar. Devuelve (rig, nil) o (nil, motivo).
function R6Rig.TryResolve(character: Model)
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if not humanoid then
		return nil, "no se encontró el Humanoid"
	end
	if humanoid.RigType ~= Enum.HumanoidRigType.R6 then
		return nil, "el Humanoid no es R6 (RigType = " .. humanoid.RigType.Name .. ")"
	end

	local joints = {}
	for _, jointName in R6Rig.JointNames do
		local names = JOINT_PARTS[jointName]
		local part0 = getPart(character, names[1])
		local part1 = getPart(character, names[2])
		if not part0 or not part1 then
			return nil, ("falta la parte %q o %q"):format(names[1], names[2])
		end
		local motor = findMotor(part0, part1)
		if not motor then
			return nil, ("no existe el Motor6D %s (%s → %s)"):format(jointName, names[1], names[2])
		end
		local c0 = motor.C0
		joints[jointName] = {
			Motor = motor,
			OriginalC0 = c0,
			Pivot = CFrame.new(c0.Position),
			Rotation = c0.Rotation,
			RotationInverse = c0.Rotation:Inverse(),
			LastC0Offset = CFrame.identity,
		}
	end

	local rig = setmetatable({
		Character = character,
		Humanoid = humanoid,
		Root = getPart(character, "HumanoidRootPart"),
		Torso = getPart(character, "Torso"),
		Head = getPart(character, "Head"),
		Joints = joints,
	}, R6Rig)
	return rig, nil
end

-- Espera (sondeando) a que el personaje tenga todas las partes y Motor6D de R6.
function R6Rig.WaitForRig(character: Model, timeout: number)
	local deadline = os.clock() + timeout
	local lastError = "tiempo de espera agotado"
	while os.clock() < deadline do
		if not character.Parent then
			return nil, "el personaje fue eliminado"
		end
		local rig, err = R6Rig.TryResolve(character)
		if rig then
			return rig, nil
		end
		lastError = err
		local humanoid = character:FindFirstChildOfClass("Humanoid")
		if humanoid and humanoid.RigType ~= Enum.HumanoidRigType.R6 then
			return nil, err -- R15 no se va a convertir en R6: no tiene sentido esperar
		end
		task.wait(0.1)
	end
	return nil, lastError
end

-- false cuando el personaje ya no existe o la muerte rompió las articulaciones.
function R6Rig:IsAlive(): boolean
	if not self.Character.Parent then
		return false
	end
	for _, joint in self.Joints do
		local motor = joint.Motor
		if motor.Parent == nil or motor.Part0 == nil or motor.Part1 == nil then
			return false
		end
	end
	return true
end

-- Escribe la pose (espacio de Part0) en Motor6D.Transform, mezclada con lo que
-- haya escrito el Animator este frame según weight (1 = solo la pose).
function R6Rig:SetPose(jointName: string, pose: CFrame, weight: number)
	local joint = self.Joints[jointName]
	if weight <= 0.001 then
		return -- cedida del todo: no se escribe (así se nota si otro la mueve)
	end
	local transform = joint.RotationInverse * pose * joint.Rotation
	if weight >= 0.999 then
		joint.Motor.Transform = transform
	else
		joint.Motor.Transform = joint.Motor.Transform:Lerp(transform, weight)
	end
	joint.LastWritten = joint.Motor.Transform
end

-- true si algo (un AnimationTrack del Animator) cambió el Transform de la articulación
-- desde la última vez que lo escribió esta pose
function R6Rig:WasOverwritten(jointName: string): boolean
	local joint = self.Joints[jointName]
	local last = joint and joint.LastWritten
	return last ~= nil and not joint.Motor.Transform:FuzzyEq(last, 1e-6)
end

-- Inverso de SetPose: pasa un Motor6D.Transform (p. ej. de un KeyframeSequence) a la
-- convención de poses de este módulo, para poder mezclarlo con poses procedurales.
function R6Rig:TransformToPose(jointName: string, transform: CFrame): CFrame
	local joint = self.Joints[jointName]
	return joint.Rotation * transform * joint.RotationInverse
end

-- Capa aditiva en C0: rota la articulación en el espacio de Part0 alrededor de su pivote.
-- Se compone con cualquier Transform (procedural o AnimationTrack).
function R6Rig:SetC0Offset(jointName: string, offset: CFrame)
	local joint = self.Joints[jointName]
	if offset:FuzzyEq(joint.LastC0Offset, 1e-4) then
		return
	end
	joint.LastC0Offset = offset
	joint.Motor.C0 = joint.Pivot * offset * joint.Rotation
end

function R6Rig:ResetC0()
	for _, joint in self.Joints do
		joint.LastC0Offset = CFrame.identity
		if joint.Motor.Parent then
			joint.Motor.C0 = joint.OriginalC0
		end
	end
end

function R6Rig:ResetTransforms()
	for _, joint in self.Joints do
		joint.Motor.Transform = CFrame.identity
		joint.LastWritten = CFrame.identity
	end
end

return R6Rig
