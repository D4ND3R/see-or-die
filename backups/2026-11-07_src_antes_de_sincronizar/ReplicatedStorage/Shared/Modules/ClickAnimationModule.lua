--!strict

local TweenService = game:GetService("TweenService")

local animation = {}
animation.__index = animation

export type AnimationType =
	"boing"
| "shrink"
| "pop"
| "pulse"
| "shake"
| "rotate"
| "flash"
| "tilt"
| "bounce"
| "heartbeat"

export type AnimationConfiguration = {
	object: Instance?,
	AnimationType: AnimationType?,
	AnimationStyle: AnimationType?,
	duration: number?,
	power: number?,
}

type AnimationData = {
	object: GuiObject,

	AnimationType: AnimationType,
	duration: number,
	power: number,

	basePosition: UDim2,
	baseAbsoluteSize: Vector2,
	baseRotation: number,
	baseBackgroundColor3: Color3,
	baseImageColor3: Color3?,
	baseTextColor3: Color3?,

	scaleObject: UIScale?,
	baseScale: number,
	createdScale: boolean,

	activeTweens: { Tween },
	generation: number,
	isRunning: boolean,
}

export type AnimationInstance =
	typeof(setmetatable({} :: AnimationData, animation))

local WHITE = Color3.new(1, 1, 1)

local DEFAULT_POWER: { [AnimationType]: number } = {
	boing = 0.18,
	shrink = 0.12,
	pop = 0.15,
	pulse = 0.10,
	shake = 8,
	rotate = 12,
	flash = 0.35,
	tilt = 8,
	bounce = 10,
	heartbeat = 0.12,
}

-- =========================================================
-- UTILIDADES
-- =========================================================

local function offsetPosition(
	position: UDim2,
	xOffset: number,
	yOffset: number
): UDim2
	return UDim2.new(
		position.X.Scale,
		position.X.Offset + xOffset,
		position.Y.Scale,
		position.Y.Offset + yOffset
	)
end

-- Calcula el efecto de UIScale en los ancestros.
-- Sirve para compensar correctamente la Position
-- cuando el elemento está dentro de otra UI escalada.
local function getAncestorScale(obj: GuiObject): number
	local totalScale = 1
	local current: Instance? = obj.Parent

	while current do
		if current:IsA("GuiObject") then
			local uiScale = current:FindFirstChildOfClass("UIScale")

			if uiScale then
				totalScale *= uiScale.Scale
			end
		end

		current = current.Parent
	end

	return math.max(totalScale, 0.001)
end

local function removeActiveTween(
	self: AnimationInstance,
	tween: Tween
)
	for index = #self.activeTweens, 1, -1 do
		if self.activeTweens[index] == tween then
			table.remove(self.activeTweens, index)
			return
		end
	end
end

-- =========================================================
-- ESTADO ORIGINAL DEL ELEMENTO
-- =========================================================

local function captureBaseline(self: AnimationInstance)
	local obj = self.object

	self.basePosition = obj.Position
	self.baseAbsoluteSize = obj.AbsoluteSize
	self.baseRotation = obj.Rotation
	self.baseBackgroundColor3 = obj.BackgroundColor3

	self.baseImageColor3 = nil
	self.baseTextColor3 = nil

	if obj:IsA("ImageLabel") or obj:IsA("ImageButton") then
		self.baseImageColor3 = obj.ImageColor3
	end

	if obj:IsA("TextLabel")
		or obj:IsA("TextButton")
		or obj:IsA("TextBox") then

		self.baseTextColor3 = obj.TextColor3
	end

	local existingScale = obj:FindFirstChildOfClass("UIScale")

	if existingScale and existingScale:IsA("UIScale") then
		self.scaleObject = existingScale
		self.baseScale = existingScale.Scale
		self.createdScale = false
	else
		self.scaleObject = nil
		self.baseScale = 1
		self.createdScale = false
	end
end

local function getUIScale(
	self: AnimationInstance
): UIScale
	local currentScale = self.scaleObject

	if currentScale and currentScale.Parent == self.object then
		return currentScale
	end

	local existingScale =
		self.object:FindFirstChildOfClass("UIScale")

	if existingScale and existingScale:IsA("UIScale") then
		self.scaleObject = existingScale
		self.baseScale = existingScale.Scale
		self.createdScale = false

		return existingScale
	end

	local newScale = Instance.new("UIScale")
	newScale.Name = "AnimationUIScale"
	newScale.Scale = 1
	newScale.Parent = self.object

	self.scaleObject = newScale
	self.baseScale = 1
	self.createdScale = true

	return newScale
end

local function destroyGeneratedScale(self: AnimationInstance)
	if self.createdScale and self.scaleObject then
		self.scaleObject:Destroy()
		self.scaleObject = nil
		self.createdScale = false
	end
end

local function restoreBaseline(self: AnimationInstance)
	local obj = self.object

	if obj.Parent == nil then
		return
	end

	obj.Position = self.basePosition
	obj.Rotation = self.baseRotation
	obj.BackgroundColor3 = self.baseBackgroundColor3

	if self.baseImageColor3 then
		if obj:IsA("ImageLabel") or obj:IsA("ImageButton") then
			obj.ImageColor3 = self.baseImageColor3
		end
	end

	if self.baseTextColor3 then
		if obj:IsA("TextLabel")
			or obj:IsA("TextButton")
			or obj:IsA("TextBox") then

			obj.TextColor3 = self.baseTextColor3
		end
	end

	local scale = self.scaleObject

	if scale and scale.Parent == obj then
		scale.Scale = self.baseScale
	end
end

-- =========================================================
-- TWEEN NORMAL
-- =========================================================

local function playTween(
	self: AnimationInstance,
	generation: number,
	target: Instance,
	properties: { [string]: any },
	duration: number,
	easingStyle: Enum.EasingStyle,
	easingDirection: Enum.EasingDirection
): boolean
	if self.generation ~= generation then
		return false
	end

	if self.object.Parent == nil then
		return false
	end

	local tweenInfo = TweenInfo.new(
		math.max(duration, 0.03),
		easingStyle,
		easingDirection
	)

	local currentTween = TweenService:Create(
		target,
		tweenInfo,
		properties
	)

	table.insert(self.activeTweens, currentTween)

	currentTween:Play()

	local playbackState = currentTween.Completed:Wait()

	removeActiveTween(self, currentTween)

	return self.generation == generation
		and playbackState == Enum.PlaybackState.Completed
end

-- =========================================================
-- TWEEN DE ESCALA CON CENTRO FIJO
-- =========================================================

local function scaleTo(
	self: AnimationInstance,
	generation: number,
	factor: number,
	durationFraction: number,
	easingStyle: Enum.EasingStyle,
	easingDirection: Enum.EasingDirection
): boolean
	if self.generation ~= generation then
		return false
	end

	local obj = self.object
	local scale = getUIScale(self)

	-- Escala objetivo respecto al valor original.
	local targetScale = self.baseScale * factor

	-- Diferencia de tamaño visual respecto al tamaño original.
	local deltaX =
		self.baseAbsoluteSize.X * (factor - 1)

	local deltaY =
		self.baseAbsoluteSize.Y * (factor - 1)

	-- Convertimos la diferencia visual al espacio de
	-- coordenadas del padre.
	local ancestorScale = getAncestorScale(obj)

	deltaX /= ancestorScale
	deltaY /= ancestorScale

	-- Compensamos Position para mantener fijo el centro.
	--
	-- AnchorPoint (0, 0):
	-- se desplaza hacia arriba y a la izquierda al crecer.
	--
	-- AnchorPoint (0.5, 0.5):
	-- no necesita desplazamiento adicional.

	local anchor = obj.AnchorPoint

	local targetPosition = offsetPosition(
		self.basePosition,
		(anchor.X - 0.5) * deltaX,
		(anchor.Y - 0.5) * deltaY
	)

	local tweenInfo = TweenInfo.new(
		math.max(self.duration * durationFraction, 0.03),
		easingStyle,
		easingDirection
	)

	-- Tween de escala.
	local scaleTween = TweenService:Create(
		scale,
		tweenInfo,
		{
			Scale = targetScale,
		}
	)

	-- Tween de posición simultáneo.
	local positionTween = TweenService:Create(
		obj,
		tweenInfo,
		{
			Position = targetPosition,
		}
	)

	table.insert(self.activeTweens, scaleTween)
	table.insert(self.activeTweens, positionTween)

	local completedCount = 0
	local scaleCompleted = false
	local positionCompleted = false

	local completionEvent = Instance.new("BindableEvent")

	local scaleConnection = scaleTween.Completed:Connect(function(state)
		scaleCompleted = state == Enum.PlaybackState.Completed
		completedCount += 1

		if completedCount == 2 then
			completionEvent:Fire()
		end
	end)

	local positionConnection =
		positionTween.Completed:Connect(function(state)
			positionCompleted =
			state == Enum.PlaybackState.Completed

			completedCount += 1

			if completedCount == 2 then
				completionEvent:Fire()
			end
		end)

	scaleTween:Play()
	positionTween:Play()

	-- Esperamos a que terminen ambos tweens.
	if completedCount < 2 then
		completionEvent.Event:Wait()
	end

	scaleConnection:Disconnect()
	positionConnection:Disconnect()
	completionEvent:Destroy()

	removeActiveTween(self, scaleTween)
	removeActiveTween(self, positionTween)

	return self.generation == generation
		and scaleCompleted
		and positionCompleted
end

-- =========================================================
-- TWEEN DE POSICIÓN
-- =========================================================

local function positionTo(
	self: AnimationInstance,
	generation: number,
	position: UDim2,
	durationFraction: number,
	easingStyle: Enum.EasingStyle,
	easingDirection: Enum.EasingDirection
): boolean
	return playTween(
		self,
		generation,
		self.object,
		{
			Position = position,
		},
		self.duration * durationFraction,
		easingStyle,
		easingDirection
	)
end

-- =========================================================
-- TWEEN DE ROTACIÓN
-- =========================================================

local function rotationTo(
	self: AnimationInstance,
	generation: number,
	rotation: number,
	durationFraction: number,
	easingStyle: Enum.EasingStyle,
	easingDirection: Enum.EasingDirection
): boolean
	return playTween(
		self,
		generation,
		self.object,
		{
			Rotation = rotation,
		},
		self.duration * durationFraction,
		easingStyle,
		easingDirection
	)
end

-- =========================================================
-- FLASH
-- =========================================================

local function flashProperties(
	self: AnimationInstance,
	intensity: number
): { [string]: any }
	local properties: { [string]: any } = {
		BackgroundColor3 = self.baseBackgroundColor3:Lerp(
			WHITE,
			intensity
		),
	}

	if self.baseImageColor3 then
		properties.ImageColor3 =
			self.baseImageColor3:Lerp(WHITE, intensity)
	end

	if self.baseTextColor3 then
		properties.TextColor3 =
			self.baseTextColor3:Lerp(WHITE, intensity)
	end

	return properties
end

-- =========================================================
-- EJECUCIÓN DE LOS ESTILOS
-- =========================================================

local function runAnimation(
	self: AnimationInstance,
	generation: number
): boolean
	local power = self.power
	local basePosition = self.basePosition
	local baseRotation = self.baseRotation

	local quadOut = Enum.EasingStyle.Quad
	local backOut = Enum.EasingStyle.Back
	local sineOut = Enum.EasingStyle.Sine

	local out = Enum.EasingDirection.Out

	-- BOING: crece con rebote y vuelve a su tamaño original.
	if self.AnimationType == "boing" then
		local strength = math.clamp(power, 0, 0.9)

		return scaleTo(
			self, generation,
			1 + strength,
			0.4,
			quadOut, out
		)
			and scaleTo(
				self, generation,
				1,
				0.6,
				backOut, out
			)

		-- SHRINK: se encoge y recupera el tamaño original.
	elseif self.AnimationType == "shrink" then
		local strength = math.clamp(power, 0, 0.9)

		return scaleTo(
			self, generation,
			1 - strength,
			0.35,
			quadOut, out
		)
			and scaleTo(
				self, generation,
				1,
				0.65,
				backOut, out
			)

		-- POP: se encoge ligeramente y después crece con rebote.
	elseif self.AnimationType == "pop" then
		local strength = math.clamp(power, 0, 0.9)

		return scaleTo(
			self, generation,
			1 - strength * 0.5,
			0.22,
			quadOut, out
		)
			and scaleTo(
				self, generation,
				1 + strength,
				0.36,
				backOut, out
			)
			and scaleTo(
				self, generation,
				1,
				0.42,
				backOut, out
			)

		-- PULSE: pulso de crecimiento y reducción.
	elseif self.AnimationType == "pulse" then
		local strength = math.clamp(power, 0, 0.9)

		return scaleTo(
			self, generation,
			1 + strength,
			0.45,
			sineOut, out
		)
			and scaleTo(
				self, generation,
				1,
				0.55,
				backOut, out
			)

		-- SHAKE: movimiento horizontal rápido.
	elseif self.AnimationType == "shake" then
		local distance = math.clamp(power, 0, 100)

		return positionTo(
			self, generation,
			offsetPosition(basePosition, distance, 0),
			0.25,
			sineOut, out
		)
			and positionTo(
				self, generation,
				offsetPosition(basePosition, -distance, 0),
				0.25,
				sineOut, out
			)
			and positionTo(
				self, generation,
				offsetPosition(basePosition, distance * 0.5, 0),
				0.25,
				sineOut, out
			)
			and positionTo(
				self, generation,
				basePosition,
				0.25,
				sineOut, out
			)

		-- ROTATE: gira hacia ambos lados y vuelve a la rotación original.
	elseif self.AnimationType == "rotate" then
		local angle = math.clamp(power, 0, 180)

		return rotationTo(
			self, generation,
			baseRotation + angle,
			0.3,
			sineOut, out
		)
			and rotationTo(
				self, generation,
				baseRotation - angle,
				0.35,
				sineOut, out
			)
			and rotationTo(
				self, generation,
				baseRotation,
				0.35,
				backOut, out
			)

		-- FLASH: destello temporal.
	elseif self.AnimationType == "flash" then
		local intensity = math.clamp(power, 0, 1)

		return playTween(
			self,
			generation,
			self.object,
			flashProperties(self, intensity),
			self.duration * 0.35,
			sineOut,
			out
		)
			and playTween(
				self,
				generation,
				self.object,
				flashProperties(self, 0),
				self.duration * 0.65,
				sineOut,
				out
			)

		-- TILT: inclinación rápida.
	elseif self.AnimationType == "tilt" then
		local angle = math.clamp(power, 0, 180)

		return rotationTo(
			self, generation,
			baseRotation - angle,
			0.25,
			sineOut, out
		)
			and rotationTo(
				self, generation,
				baseRotation + angle,
				0.35,
				sineOut, out
			)
			and rotationTo(
				self, generation,
				baseRotation,
				0.4,
				backOut, out
			)

		-- BOUNCE: pequeño salto vertical.
	elseif self.AnimationType == "bounce" then
		local distance = math.clamp(power, 0, 200)

		return positionTo(
			self, generation,
			offsetPosition(basePosition, 0, -distance),
			0.42,
			backOut, out
		)
			and positionTo(
				self, generation,
				offsetPosition(basePosition, 0, distance * 0.12),
				0.25,
				sineOut, out
			)
			and positionTo(
				self, generation,
				basePosition,
				0.33,
				sineOut, out
			)

		-- HEARTBEAT: dos pulsos seguidos.
	elseif self.AnimationType == "heartbeat" then
		local strength = math.clamp(power, 0, 0.9)

		return scaleTo(
			self, generation,
			1 + strength,
			0.18,
			sineOut, out
		)
			and scaleTo(
				self, generation,
				1,
				0.22,
				sineOut, out
			)
			and scaleTo(
				self, generation,
				1 + strength * 0.7,
				0.18,
				sineOut, out
			)
			and scaleTo(
				self, generation,
				1,
				0.42,
				backOut, out
			)
	end

	return false
end

-- =========================================================
-- CONSTRUCTOR
-- =========================================================

function animation.Start(
	Settings: AnimationConfiguration
): AnimationInstance?
	local obj = Settings.object

	if not obj or not obj:IsA("GuiObject") then
		return nil
	end

	if not obj:FindFirstAncestorWhichIsA("ScreenGui") then
		return nil
	end

	-- Acepta ambos nombres para compatibilidad.
	local animationType: AnimationType =
		Settings.AnimationType
		or Settings.AnimationStyle
		or "boing"

	local defaultPower = DEFAULT_POWER[animationType]

	if defaultPower == nil then
		return nil
	end

	local self: AnimationInstance = setmetatable({
		object = obj,

		AnimationType = animationType,
		duration = math.max(Settings.duration or 0.22, 0.03),
		power = Settings.power or defaultPower,

		basePosition = obj.Position,
		baseAbsoluteSize = obj.AbsoluteSize,
		baseRotation = obj.Rotation,
		baseBackgroundColor3 = obj.BackgroundColor3,
		baseImageColor3 = nil :: Color3?,
		baseTextColor3 = nil :: Color3?,

		scaleObject = nil :: UIScale?,
		baseScale = 1,
		createdScale = false,

		activeTweens = {} :: { Tween },
		generation = 0,
		isRunning = false,
	}, animation)

	captureBaseline(self)

	return self
end

-- =========================================================
-- FIRE
-- =========================================================

function animation.Fire(self: AnimationInstance)
	-- Cancela una ejecución anterior antes de iniciar otra.
	animation.Cancel(self)

	if self.object.Parent == nil then
		return
	end

	-- Actualiza la posición y el tamaño iniciales.
	captureBaseline(self)

	local generation = self.generation

	self.isRunning = true

	task.spawn(function()
		runAnimation(self, generation)

		-- No permitimos que una ejecución vieja restaure
		-- propiedades mientras se está ejecutando otra.
		if self.generation ~= generation then
			return
		end

		restoreBaseline(self)

		self.isRunning = false

		table.clear(self.activeTweens)

		destroyGeneratedScale(self)
	end)
end

-- =========================================================
-- CANCEL
-- =========================================================

function animation.Cancel(self: AnimationInstance)
	-- Invalida las secuencias que estén ejecutándose.
	self.generation += 1

	if self.isRunning then
		for _, currentTween in ipairs(self.activeTweens) do
			currentTween:Cancel()
		end

		table.clear(self.activeTweens)

		restoreBaseline(self)

		self.isRunning = false
	end

	destroyGeneratedScale(self)
end

return animation