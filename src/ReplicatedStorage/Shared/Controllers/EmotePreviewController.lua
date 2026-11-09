--!strict
--[[
	EmotePreviewController
	Tipo: ModuleScript (solo cliente)
	Ruta: ReplicatedStorage > Shared > Controllers > EmotePreviewController

	Icono de cada emote: tu propio personaje haciendo el baile, dentro de un ViewportFrame
	(con un WorldModel, para que el Animator del clon funcione).

	  EmotePreviewController.Attach(icono, emoteId)
	      Pone la vista previa dentro de `icono` (un ImageLabel/ImageButton: se le quita la
	      imagen) o la actualiza si ya estaba. Siempre baila en bucle.
	  EmotePreviewController.Detach(icono)

	El clon del personaje se rehace al reaparecer o cambiar de ropa. Solo se animan las
	vistas que se ven en pantalla (las demás quedan en pausa).
	La animación es la misma Animation que usa el juego (EmotesConfig.Clip, resuelta con
	AnimationSpec.Find) y la reproduce el Animator del clon.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local EmotesConfig = require(ReplicatedStorage:WaitForChild("Settings"):WaitForChild("EmotesConfig")) :: any
local AnimationSpec = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Modules"):WaitForChild("AnimationSpec"))

local player = Players.LocalPlayer

local PREVIEW_NAME = "EmotePreview"
local CAMERA_OFFSET = Vector3.new(2.8, 1.4, -8.6) -- delante y un poco a un lado (el clon mira a -Z)
local CAMERA_TARGET = Vector3.new(0, 0.35, 0)
local FIELD_OF_VIEW = 38
local REMOVE_CLASSES = { "LuaSourceContainer", "Sound", "BillboardGui", "Highlight", "ParticleEmitter", "Tool", "ForceField", "Trail", "Beam", "Constraint", "SurfaceGui" }

type Preview = {
	Icon: GuiObject,
	Viewport: ViewportFrame,
	World: WorldModel,
	Model: Model?,
	Track: AnimationTrack?,
	EmoteId: string,
	Paused: boolean,
	Speed: number,
	Built: number,
	Connections: { RBXScriptConnection },
}

local EmotePreviewController = {}

local previews: { [GuiObject]: Preview } = {}
local templateVersion = 0
local template: Model? = nil

-- Copia quieta del personaje (sin scripts, sonidos ni herramientas)
local function buildTemplate()
	local character = player.Character
	if not character then
		return
	end
	local wasArchivable = character.Archivable
	character.Archivable = true
	local ok, copy = pcall(function()
		return character:Clone()
	end)
	character.Archivable = wasArchivable
	if not ok or not copy then
		return
	end
	for _, item in copy:GetDescendants() do
		for _, className in REMOVE_CLASSES do
			if item:IsA(className) then
				item:Destroy()
				break
			end
		end
	end
	for _, item in copy:GetDescendants() do
		if item:IsA("BasePart") then
			item.Anchored = item.Name == "HumanoidRootPart"
			item.CanCollide = false
			item.CanQuery = false
			item.CanTouch = false
			item.LocalTransparencyModifier = 0
			if item.Name == "HumanoidRootPart" then
				item.Transparency = 1
			end
		elseif item:IsA("Humanoid") then
			item.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
			item.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
			item.PlatformStand = true
		elseif item:IsA("Motor6D") then
			item.Enabled = true
			item.Transform = CFrame.identity
		elseif item:IsA("Weld") and item.Name:find("^Melee_") then
			item:Destroy() -- soldaduras del combate cuerpo a cuerpo
		end
	end
	local root = copy:FindFirstChild("HumanoidRootPart")
	if not root or not root:IsA("BasePart") then
		copy:Destroy()
		return
	end
	copy.PrimaryPart = root
	copy:PivotTo(CFrame.new())
	if template then
		template:Destroy()
	end
	template = copy
	templateVersion += 1
end

-- Reproduce el emote con el Animator del clon
local function playPreview(preview: any)
	if preview.Track then
		preview.Track:Stop(0)
		preview.Track:Destroy()
		preview.Track = nil
	end
	local emote = EmotesConfig.Emotes[preview.EmoteId]
	local animation, spec = AnimationSpec.Find(emote and emote.Clip)
	local model = preview.Model
	local humanoid = model and model:FindFirstChildOfClass("Humanoid")
	if not animation or not humanoid then
		return
	end
	local animator = humanoid:FindFirstChildOfClass("Animator") or Instance.new("Animator")
	animator.Parent = humanoid
	local ok, track = pcall(function()
		return (animator :: Animator):LoadAnimation(animation :: Animation)
	end)
	if ok and track then
		track.Looped = true
		preview.Speed = (spec and spec.Speed or 1) * (emote.Speed or 1)
		track:Play(0, 1, preview.Speed)
		preview.Track = track
		preview.Paused = false
	end
end

local function rebuildModel(preview: Preview)
	if preview.Model then
		preview.Model:Destroy()
		preview.Model = nil
	end
	if not template then
		return
	end
	local model = template:Clone()
	model.Parent = preview.World
	preview.Model = model
	preview.Built = templateVersion
	playPreview(preview)
end

-- ¿Se ve en pantalla? (ventanas cerradas o fuera de la lista no se animan)
local function onScreen(gui: GuiObject): boolean
	if gui.AbsoluteSize.X < 2 then
		return false
	end
	local current: Instance? = gui
	while current do
		if current:IsA("GuiObject") and not current.Visible then
			return false
		elseif current ~= gui and current:IsA("GuiObject") and (current.ClipsDescendants or current:IsA("ScrollingFrame")) then
			-- Fuera de la parte visible (scroll de una lista, tira del giro...): no se anima
			local position, size = gui.AbsolutePosition, gui.AbsoluteSize
			local areaPosition, areaSize = current.AbsolutePosition, current.AbsoluteSize
			if position.Y + size.Y < areaPosition.Y or position.Y > areaPosition.Y + areaSize.Y
				or position.X + size.X < areaPosition.X or position.X > areaPosition.X + areaSize.X then
				return false
			end
		elseif current:IsA("ScreenGui") then
			return current.Enabled
		end
		current = current.Parent
	end
	return false
end

function EmotePreviewController.Detach(icon: GuiObject)
	local preview = previews[icon]
	if not preview then
		return
	end
	previews[icon] = nil
	for _, connection in preview.Connections do
		connection:Disconnect()
	end
	preview.Viewport:Destroy()
end

function EmotePreviewController.Attach(icon: GuiObject, emoteId: string)
	if not EmotesConfig.Emotes[emoteId] then
		EmotePreviewController.Detach(icon)
		return
	end
	if not template then
		buildTemplate()
	end
	local preview = previews[icon]
	if preview then
		if preview.EmoteId ~= emoteId then
			preview.EmoteId = emoteId
			playPreview(preview)
		end
		return
	end
	if icon:IsA("ImageLabel") or icon:IsA("ImageButton") then
		(icon :: any).Image = ""
	end
	local viewport = Instance.new("ViewportFrame")
	viewport.Name = PREVIEW_NAME
	viewport.BackgroundTransparency = 1
	viewport.Size = UDim2.fromScale(1, 1)
	viewport.AnchorPoint = Vector2.new(0.5, 0.5)
	viewport.Position = UDim2.fromScale(0.5, 0.5)
	viewport.Ambient = Color3.fromRGB(200, 200, 210)
	viewport.LightColor = Color3.fromRGB(255, 255, 255)
	viewport.LightDirection = Vector3.new(-0.4, -1, 0.6)
	viewport.ZIndex = icon.ZIndex
	local world = Instance.new("WorldModel")
	world.Parent = viewport
	local camera = Instance.new("Camera")
	camera.FieldOfView = FIELD_OF_VIEW
	camera.CFrame = CFrame.lookAt(CAMERA_OFFSET, CAMERA_TARGET)
	camera.Parent = viewport
	viewport.CurrentCamera = camera
	viewport.Parent = icon
	local newPreview: Preview = {
		Icon = icon,
		Viewport = viewport,
		World = world,
		Model = nil,
		Track = nil,
		EmoteId = emoteId,
		Paused = false,
		Speed = 1,
		Built = -1,
		Connections = {},
	}
	previews[icon] = newPreview
	table.insert(newPreview.Connections, icon.Destroying:Connect(function()
		EmotePreviewController.Detach(icon)
	end))
	rebuildModel(newPreview)
end

-- Solo se animan las vistas que se ven; las demás se pausan
local accumulator = 0
RunService.RenderStepped:Connect(function(dt)
	accumulator += dt
	if accumulator < 0.1 then
		return
	end
	accumulator = 0
	for _, preview in previews do
		local visible = onScreen(preview.Viewport)
		if visible and preview.Built ~= templateVersion then
			rebuildModel(preview)
		end
		local track = preview.Track
		if track and visible == preview.Paused then
			preview.Paused = not visible
			track:AdjustSpeed(if visible then preview.Speed else 0)
		end
	end
end)

-- El clon se rehace al reaparecer y cuando llega la ropa
local function onCharacter(character: Model)
	task.delay(1, buildTemplate)
	if not player:HasAppearanceLoaded() then
		player.CharacterAppearanceLoaded:Once(function()
			task.delay(0.5, buildTemplate)
		end)
	end
	local _ = character
end
player.CharacterAdded:Connect(onCharacter)
if player.Character then
	task.spawn(onCharacter, player.Character)
end

return EmotePreviewController
