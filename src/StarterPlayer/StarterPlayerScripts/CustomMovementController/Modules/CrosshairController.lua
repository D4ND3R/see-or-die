--[[
	CrosshairController
	Tipo: ModuleScript
	Ruta: StarterPlayer > StarterPlayerScripts > CustomMovementController > Modules > CrosshairController

	Punto central del Shift Lock. Usa el ScreenGui de StarterGui (editable en Studio) y,
	si no existe, lo crea por código con la misma estructura:

	  StarterGui / PlayerGui
	    CustomMovementCrosshair (ScreenGui, ResetOnSpawn = false, IgnoreGuiInset = true)
	      Dot (Frame circular centrado)
	        UICorner · UIStroke · UIScale

	Con el GUI de Studio, el color y el tamaño del punto son los del propio Dot; la
	animación de aparición sigue usando los tiempos de MovementConfig.Crosshair.

	· IgnoreGuiInset + ScreenInsets.None: el ScreenGui cubre todo el viewport, así que
	  Position (0.5, 0.5) con AnchorPoint (0.5, 0.5) coincide exactamente con el centro
	  de la cámara en cualquier resolución.
	· ResetOnSpawn = false y destrucción de copias previas: nunca hay duplicados tras
	  reaparecer.
	· No es interactivo (Active/Interactable = false): no bloquea clics ni la cámara.
]]

local Players = game:GetService("Players")
local StarterGui = game:GetService("StarterGui")
local TweenService = game:GetService("TweenService")

local CrosshairController = {}

local GUI_NAME = "CustomMovementCrosshair"

local config
local gui: ScreenGui? = nil
local dot: Frame? = nil
local stroke: UIStroke? = nil
local scale: UIScale? = nil
local shown: boolean? = nil
local activeTweens: { Tween } = {}
local dotTransparency = 0
local strokeTransparency = 0

-- Adopta el GUI copiado desde StarterGui (llega al aparecer el personaje).
local function adoptStudioGui(playerGui: Instance): boolean
	local template = StarterGui:FindFirstChild(GUI_NAME)
	if not template then
		return false
	end
	task.spawn(function()
		local existing = playerGui:WaitForChild(GUI_NAME, 30)
		local existingDot = existing and existing:FindFirstChild("Dot")
		if not existing or not existingDot or not existingDot:IsA("GuiObject") or gui then
			return
		end
		local existingStroke = existingDot:FindFirstChildOfClass("UIStroke")
		local existingScale = existingDot:FindFirstChildOfClass("UIScale")
		if not existingScale then
			existingScale = Instance.new("UIScale")
			existingScale.Parent = existingDot
		end
		if not existingStroke then
			existingStroke = Instance.new("UIStroke")
			existingStroke.Enabled = false
			existingStroke.Parent = existingDot
		end
		dotTransparency = existingDot.BackgroundTransparency
		strokeTransparency = (existingStroke :: UIStroke).Transparency
		gui = existing :: ScreenGui
		dot = existingDot :: Frame
		stroke = existingStroke :: UIStroke
		scale = existingScale :: UIScale
		CrosshairController.SetShown(config.Crosshair.AlwaysVisible, true)
	end)
	return true
end

function CrosshairController.Init(movementConfig)
	config = movementConfig
	local crosshair = config.Crosshair
	if not crosshair.Enabled then
		return
	end

	local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")
	dotTransparency = crosshair.Transparency
	strokeTransparency = crosshair.StrokeTransparency
	if adoptStudioGui(playerGui) then
		return
	end
	local existing = playerGui:FindFirstChild(GUI_NAME)
	if existing then
		existing:Destroy()
	end

	local newGui = Instance.new("ScreenGui")
	newGui.Name = GUI_NAME
	newGui.ResetOnSpawn = false
	newGui.IgnoreGuiInset = true
	newGui.ScreenInsets = Enum.ScreenInsets.None
	newGui.DisplayOrder = crosshair.DisplayOrder
	newGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling

	local newDot = Instance.new("Frame")
	newDot.Name = "Dot"
	newDot.AnchorPoint = Vector2.new(0.5, 0.5)
	newDot.Position = UDim2.fromScale(0.5, 0.5)
	-- En Scale: caja de todo el ancho y alto Size; el UIAspectRatioConstraint la deja cuadrada
	newDot.Size = UDim2.fromScale(1, crosshair.Size)
	local aspect = Instance.new("UIAspectRatioConstraint")
	aspect.Parent = newDot
	newDot.BackgroundColor3 = crosshair.Color
	newDot.BackgroundTransparency = 1
	newDot.BorderSizePixel = 0
	newDot.Active = false
	newDot.Interactable = false

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0.5, 0)
	corner.Parent = newDot

	local newStroke = Instance.new("UIStroke")
	newStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	newStroke.Color = crosshair.StrokeColor
	newStroke.StrokeSizingMode = Enum.StrokeSizingMode.ScaledSize
	newStroke.Thickness = crosshair.StrokeThickness
	newStroke.Transparency = 1
	newStroke.Enabled = crosshair.StrokeEnabled
	newStroke.Parent = newDot

	local newScale = Instance.new("UIScale")
	newScale.Scale = crosshair.HiddenScale
	newScale.Parent = newDot

	newDot.Parent = newGui
	newGui.Parent = playerGui

	gui, dot, stroke, scale = newGui, newDot, newStroke, newScale
	CrosshairController.SetShown(crosshair.AlwaysVisible, true)
end

function CrosshairController.SetShown(value: boolean, instant: boolean?)
	if not dot or not stroke or not scale or shown == value then
		return
	end
	shown = value
	for _, tween in activeTweens do
		tween:Cancel()
	end
	table.clear(activeTweens)

	local crosshair = config.Crosshair
	local dotGoal = { BackgroundTransparency = if value then dotTransparency else 1 }
	local strokeGoal = { Transparency = if value then strokeTransparency else 1 }
	local scaleGoal = { Scale = if value then 1 else crosshair.HiddenScale }

	if instant then
		dot.BackgroundTransparency = dotGoal.BackgroundTransparency
		stroke.Transparency = strokeGoal.Transparency
		scale.Scale = scaleGoal.Scale
		return
	end

	local duration = if value then crosshair.FadeInTime else crosshair.FadeOutTime
	local fadeInfo = TweenInfo.new(duration, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	-- Ligero rebote solo en la escala; la transparencia no debe sobrepasar su objetivo
	local scaleInfo = TweenInfo.new(
		duration,
		if value then Enum.EasingStyle.Back else Enum.EasingStyle.Quad,
		Enum.EasingDirection.Out
	)
	for _, tween in
		{
			TweenService:Create(dot, fadeInfo, dotGoal),
			TweenService:Create(stroke, fadeInfo, strokeGoal),
			TweenService:Create(scale, scaleInfo, scaleGoal),
		}
	do
		tween:Play()
		table.insert(activeTweens, tween)
	end
end

-- Llamado cada frame; solo crea tweens cuando cambia la visibilidad.
function CrosshairController.Update(shiftLockEffective: boolean)
	if not dot then
		return
	end
	CrosshairController.SetShown(config.Crosshair.AlwaysVisible or shiftLockEffective, false)
end

function CrosshairController.Destroy()
	for _, tween in activeTweens do
		tween:Cancel()
	end
	table.clear(activeTweens)
	if gui then
		gui:Destroy()
	end
	gui, dot, stroke, scale, shown = nil, nil, nil, nil, nil
end

return CrosshairController
