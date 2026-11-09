--!strict
--[[
	NoiseClient
	Tipo: LocalScript
	Ruta: StarterPlayer > StarterPlayerScripts > Client > NoiseClient

	Recibe los ruidos que emite el servidor (NoiseService: dash, silbido, eco...) y:
	  1. Reproduce el sonido en 3D en el punto donde ocurrió, con su efecto visual.
	  2. Muestra un indicador alrededor del centro de la pantalla que apunta hacia donde
	     salió el sonido. Se recalcula cada frame con la cámara: si giras, el indicador
	     gira con ella (arriba = delante, abajo = detrás).
	  3. Si eres el ciego, revela durante un momento el contorno de quien hizo el ruido.

	Los ruidos propios no llegan aquí (ya se oyeron al instante), salvo el silbido
	obligatorio, que decide el servidor: ese suena en tu personaje sin indicador.

	GUI: StarterGui > SoundIndicatorGui (editable en Studio)
	  Container                     aquí se crean los indicadores
	  Templates > Indicator         Frame que se rota; dentro Arrow (ImageLabel)
	  Templates > Label             Frame que no rota; dentro Icon (ImageLabel) y Text
	Tipos de ruido y su aspecto en GameplayConfig.Noises / SoundIndicator.
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SettingsFolder = game:GetService("ReplicatedStorage"):WaitForChild("Settings")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Modules = Shared:WaitForChild("Modules")
local Controllers = Shared:WaitForChild("Controllers")
local GameplayConfig = require(SettingsFolder:WaitForChild("GameplayConfig"))
local AssetIds = require(Modules:WaitForChild("AssetIds"))
local BlindVision = require(Modules:WaitForChild("BlindVision"))
local SfxController = require(Controllers:WaitForChild("SfxController"))
local VfxController = require(Controllers:WaitForChild("VfxController"))
local NoiseRemote = Shared:WaitForChild("Remotes"):WaitForChild("NoiseRemote") :: RemoteEvent

type Indicator = {
	Root: GuiObject,
	Label: GuiObject?,
	Position: Vector3,
	Born: number,
	Duration: number,
	Range: number,
	Intensity: number,
}

local player = Players.LocalPlayer
local indicatorSettings = GameplayConfig.SoundIndicator

local gui = player:WaitForChild("PlayerGui"):WaitForChild("SoundIndicatorGui", 30)
local container = gui and gui:FindFirstChild("Container")
local templates = gui and gui:FindFirstChild("Templates")
local indicatorTemplate = templates and templates:FindFirstChild("Indicator")
local labelTemplate = templates and templates:FindFirstChild("Label")
if not container or not indicatorTemplate or not indicatorTemplate:IsA("GuiObject") then
	warn("[NoiseClient] Falta StarterGui > SoundIndicatorGui (Container + Templates > Indicator): los ruidos suenan pero sin indicador.")
end
if indicatorTemplate and indicatorTemplate:IsA("GuiObject") then
	indicatorTemplate.Visible = false
end
if labelTemplate and labelTemplate:IsA("GuiObject") then
	labelTemplate.Visible = false
end

local indicators: { Indicator } = {}

-- Transparencia de todas las imágenes y textos de un indicador (respeta la de la plantilla)
local function setAlpha(root: GuiObject, alpha: number)
	for _, item in root:GetDescendants() do
		local base = item:GetAttribute("BaseTransparency")
		if item:IsA("ImageLabel") then
			if type(base) ~= "number" then
				base = item.ImageTransparency
				item:SetAttribute("BaseTransparency", base)
			end
			item.ImageTransparency = 1 - (1 - (base :: number)) * alpha
		elseif item:IsA("TextLabel") then
			if type(base) ~= "number" then
				base = item.TextTransparency
				item:SetAttribute("BaseTransparency", base)
			end
			item.TextTransparency = 1 - (1 - (base :: number)) * alpha
			item.TextStrokeTransparency = math.max(item.TextTransparency, 0.4)
		end
	end
end

-- extra (marcas del sound-o-meter): Range, Intensity (0-1: tamaño y opacidad)
local function createIndicator(definition, position: Vector3, extra: { [string]: any }?)
	if not container or not indicatorTemplate or not indicatorTemplate:IsA("GuiObject") then
		return
	end
	if #indicators >= indicatorSettings.MaxIndicators then
		local oldest = table.remove(indicators, 1)
		if oldest then
			oldest.Root:Destroy()
			if oldest.Label then
				oldest.Label:Destroy()
			end
		end
	end
	local root = indicatorTemplate:Clone()
	root.Visible = true
	local intensity = if extra and type(extra.Intensity) == "number" then math.clamp(extra.Intensity, 0, 1) else 1
	if extra then
		-- Más ruido = flecha más grande
		local scale = 0.65 + 0.55 * intensity
		root.Size = UDim2.new(root.Size.X.Scale * scale, root.Size.X.Offset * scale, root.Size.Y.Scale * scale, root.Size.Y.Offset * scale)
	end
	local arrow = root:FindFirstChild("Arrow")
	if arrow and arrow:IsA("ImageLabel") then
		arrow.ImageColor3 = definition.Color
	end
	root.Parent = container

	local label: GuiObject? = nil
	if labelTemplate and labelTemplate:IsA("GuiObject") then
		local newLabel = labelTemplate:Clone()
		newLabel.Visible = true
		local icon = newLabel:FindFirstChild("Icon")
		if icon and icon:IsA("ImageLabel") then
			icon.Image = AssetIds.Images[definition.Icon] or ""
		end
		local text = newLabel:FindFirstChild("Text")
		if text and text:IsA("TextLabel") then
			text.Text = definition.Label or ""
			text.TextColor3 = definition.Color
		end
		newLabel.Parent = container
		label = newLabel
	end

	table.insert(indicators, {
		Root = root,
		Label = label,
		Position = position,
		Born = os.clock(),
		Duration = definition.IndicatorDuration or 2.5,
		Range = if extra and type(extra.Range) == "number" then extra.Range else definition.HearingRange or 100,
		Intensity = intensity,
	})
end

local function updateIndicators()
	local camera = workspace.CurrentCamera
	if not camera or #indicators == 0 then
		return
	end
	local now = os.clock()
	local viewport = camera.ViewportSize
	local center = viewport / 2
	local radius = math.min(viewport.X, viewport.Y) * indicatorSettings.RingRadius
	local cameraCFrame = camera.CFrame
	local listener = cameraCFrame.Position
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if root and root:IsA("BasePart") then
		listener = root.Position
	end

	for index = #indicators, 1, -1 do
		local indicator = indicators[index]
		local age = now - indicator.Born
		if age >= indicator.Duration then
			indicator.Root:Destroy()
			if indicator.Label then
				indicator.Label:Destroy()
			end
			table.remove(indicators, index)
			continue
		end
		-- Dirección en el espacio de la cámara: 0 = delante, 90 = derecha, 180 = detrás
		local relative = cameraCFrame:PointToObjectSpace(indicator.Position)
		local angle = math.atan2(relative.X, -relative.Z)
		local direction = Vector2.new(math.sin(angle), -math.cos(angle))
		indicator.Root.Position = UDim2.fromOffset(center.X + direction.X * radius, center.Y + direction.Y * radius)
		indicator.Root.Rotation = math.deg(angle)

		-- Se desvanece con el tiempo; los sonidos lejanos se ven más tenues
		local distance = (indicator.Position - listener).Magnitude
		local proximity = 1 - math.clamp(distance / indicator.Range, 0, 1)
		local alpha = (1 - (age / indicator.Duration) ^ 2) * (indicatorSettings.MinAlpha + (1 - indicatorSettings.MinAlpha) * proximity)
		alpha *= 0.45 + 0.55 * indicator.Intensity
		setAlpha(indicator.Root, alpha)
		if indicator.Label then
			local labelPosition = center + direction * (radius - indicatorSettings.LabelInset)
			indicator.Label.Position = UDim2.fromOffset(labelPosition.X, labelPosition.Y)
			setAlpha(indicator.Label, alpha)
		end
	end
end

NoiseRemote.OnClientEvent:Connect(function(kind: string, position: Vector3, sourceUserId: number, sourceCharacter: Model?, includeSource: boolean?, extra: any)
	if typeof(position) ~= "Vector3" then
		return
	end
	local definition = GameplayConfig.Noises[kind]
	if not definition then
		return
	end
	local validCharacter = typeof(sourceCharacter) == "Instance" and (sourceCharacter :: Instance):IsA("Model")
	local sourceRoot: Instance? = if validCharacter then (sourceCharacter :: Model):FindFirstChild("HumanoidRootPart") else nil
	local soundTarget: Vector3 | BasePart = if sourceRoot and sourceRoot:IsA("BasePart") then sourceRoot else position
	local vfxDirection: Vector3? = nil
	if definition.VfxDirection == "Back" and typeof(soundTarget) == "Instance" then
		vfxDirection = -(soundTarget :: BasePart).CFrame.LookVector
	end

	if sourceUserId == player.UserId then
		-- Silbido obligatorio: suena en tu personaje, sin indicador
		if includeSource then
			SfxController.PlayAt(definition.Sound, soundTarget)
			if definition.Vfx then
				VfxController.Play(definition.Vfx, soundTarget, { Follow = typeof(soundTarget) == "Instance", Direction = vfxDirection })
			end
		end
		return
	end

	if type(extra) ~= "table" then
		extra = nil
	end
	-- Marcas del sound-o-meter: solo indicador (y contorno si es muy ruidoso)
	if definition.BlindOnly then
		createIndicator(definition, position, extra)
		local reveal = extra and extra.Reveal
		if validCharacter and type(reveal) == "number" and reveal > 0 then
			BlindVision.OnNoise(sourceCharacter :: Model, reveal)
		end
		return
	end

	if definition.Sound then
		SfxController.PlayAt(definition.Sound, soundTarget)
	end
	if definition.Vfx then
		VfxController.Play(definition.Vfx, soundTarget, { Follow = typeof(soundTarget) == "Instance", Direction = vfxDirection })
	end

	local camera = workspace.CurrentCamera
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local listener = if root and root:IsA("BasePart") then root.Position elseif camera then camera.CFrame.Position else position
	if (position - listener).Magnitude <= definition.HearingRange then
		createIndicator(definition, position)
		if validCharacter and (definition.BlindRevealTime or 0) > 0 then
			BlindVision.OnNoise(sourceCharacter :: Model, definition.BlindRevealTime)
		end
	end
end)

RunService.RenderStepped:Connect(updateIndicators)
