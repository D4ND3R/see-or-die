--!strict
--[[
	UICorrectionController
	Tipo: ModuleScript (solo cliente)
	Ruta: ReplicatedStorage > Shared > Controllers > UICorrectionController

	Adapta la interfaz a cualquier tamaño de pantalla. La UI está diseñada sobre un lienzo
	de 1000 x 600 (la ventana de Studio sin la barra superior); cada ScreenGui recibe un
	UIScale "UICorrectionScale" que lo adapta a la pantalla. En pantallas más pequeñas
	que el diseño se encoge entero; en las más grandes solo crece una parte (GROWTH,
	tope MAX_SCALE) para que en monitores grandes y Mac no salga todo gigante y pisado:
	  · Lo que va en Scale (paneles al 80 %, cuadrículas...) sigue ocupando la misma
	    proporción de la pantalla.
	  · Lo que va en Offset (barra de habilidades, monedas, vida, lista de jugadores,
	    botones del menú...) crece o se encoge con la pantalla en vez de quedarse en
	    píxeles fijos.
	  · Se usa el eje más justo, min(ancho / 1000, alto / 600): lo que cabía en el diseño
	    cabe siempre, también en móviles, tablets y pantallas ultrapanorámicas.
	Si la pantalla es tan pequeña que el lienzo no llega al tamaño de diseño, se rebaja el
	MinSize de los UISizeConstraint para que los paneles no se salgan.

	  UICorrectionController.GetScale(gui) -> number
	      escala de la ScreenGui en la que está gui (1 si no se escala)
	  UICorrectionController.ToCanvas(gui, píxeles: Vector2) -> Vector2
	      pasa píxeles de pantalla (ViewportSize, AbsolutePosition, AbsoluteSize...) a
	      Offset dentro de gui. Úsalo siempre que coloques algo con UDim2.fromOffset a
	      partir de píxeles, o quedará desplazado.
	  UICorrectionController.SetUserScale(n)   multiplicador extra (p. ej. un ajuste de
	      "tamaño de la interfaz"); 1 = normal
	  UICorrectionController.Changed            (gui: ScreenGui, scale: number)

	No se escalan: UiEffectsGui (partículas en píxeles), las ScreenGui que no vienen de
	StarterGui (las crean los scripts) y las que tengan el atributo UICorrection = false.
	Se pone en marcha solo al hacer require (UICorrectionClient lo hace al entrar).
]]

local Players = game:GetService("Players")
local StarterGui = game:GetService("StarterGui")

local DESIGN_SIZE = Vector2.new(1000, 600)
local MIN_SCALE = 0.4
local MAX_SCALE = 1.5
-- Al crecer por encima del diseño solo se aplica parte del aumento: en una pantalla
-- grande se ve más mundo, no botones gigantes (lo que recomiendan los devs: tamaño en
-- píxeles + UIScale con límites, no estirar todo con la pantalla)
local GROWTH = 0.35
local SCALE_NAME = "UICorrectionScale"
local MIN_SIZE_ATTRIBUTE = "UICorrectionMinSize"
local FIT_MARGIN = 0.96 -- un panel nunca pasa del 96 % del lienzo
local EXCLUDED: { [string]: boolean } = {
	UiEffectsGui = true,
}

type Tracked = {
	Scale: UIScale,
	Connections: { RBXScriptConnection },
}

local UICorrectionController = {}

local changedEvent = Instance.new("BindableEvent")
UICorrectionController.Changed = changedEvent.Event

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local tracked: { [ScreenGui]: Tracked } = {}
local userScale = 1

local function shouldScale(gui: ScreenGui): boolean
	if EXCLUDED[gui.Name] or gui:GetAttribute("UICorrection") == false then
		return false
	end
	return StarterGui:FindFirstChild(gui.Name) ~= nil
end

local function computeScale(gui: ScreenGui): number
	local size = gui.AbsoluteSize
	if size.X <= 0 or size.Y <= 0 then
		return 1
	end
	local fit = math.min(size.X / DESIGN_SIZE.X, size.Y / DESIGN_SIZE.Y)
	if fit > 1 then
		fit = 1 + (fit - 1) * GROWTH
	end
	return math.clamp(fit * userScale, MIN_SCALE, MAX_SCALE)
end

-- El MinSize está en unidades del lienzo: si el lienzo es más pequeño que él, el panel
-- se saldría de la pantalla
local function fitConstraint(constraint: UISizeConstraint, canvas: Vector2)
	local original = constraint:GetAttribute(MIN_SIZE_ATTRIBUTE)
	if typeof(original) ~= "Vector2" then
		original = constraint.MinSize
		constraint:SetAttribute(MIN_SIZE_ATTRIBUTE, original)
	end
	local base = original :: Vector2
	local limit = canvas * FIT_MARGIN
	constraint.MinSize = Vector2.new(math.min(base.X, limit.X), math.min(base.Y, limit.Y))
end

local function fitConstraints(gui: ScreenGui, scale: number)
	local canvas = gui.AbsoluteSize / scale
	for _, descendant in gui:GetDescendants() do
		if descendant:IsA("UISizeConstraint") then
			fitConstraint(descendant, canvas)
		end
	end
end

local function update(gui: ScreenGui)
	local entry = tracked[gui]
	if not entry then
		return
	end
	local scale = computeScale(gui)
	fitConstraints(gui, scale)
	if math.abs(entry.Scale.Scale - scale) > 0.001 then
		entry.Scale.Scale = scale
		changedEvent:Fire(gui, scale)
	end
end

local function untrack(gui: ScreenGui)
	local entry = tracked[gui]
	if not entry then
		return
	end
	tracked[gui] = nil
	for _, connection in entry.Connections do
		connection:Disconnect()
	end
end

local function track(gui: ScreenGui)
	if tracked[gui] or not shouldScale(gui) then
		return
	end
	local scale = gui:FindFirstChild(SCALE_NAME)
	if not scale or not scale:IsA("UIScale") then
		local created = Instance.new("UIScale")
		created.Name = SCALE_NAME
		created.Parent = gui
		scale = created
	end
	local entry: Tracked = { Scale = scale :: UIScale, Connections = {} }
	tracked[gui] = entry
	table.insert(entry.Connections, gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
		update(gui)
	end))
	-- Paneles que los scripts añaden más tarde (clones de plantillas)
	table.insert(entry.Connections, gui.DescendantAdded:Connect(function(descendant)
		if descendant:IsA("UISizeConstraint") then
			fitConstraint(descendant, gui.AbsoluteSize / entry.Scale.Scale)
		end
	end))
	table.insert(entry.Connections, gui.AncestryChanged:Connect(function()
		if not gui:IsDescendantOf(playerGui) then
			untrack(gui)
		end
	end))
	update(gui)
end

function UICorrectionController.GetScale(gui: Instance): number
	local screen = if gui:IsA("ScreenGui") then gui else gui:FindFirstAncestorWhichIsA("ScreenGui")
	local entry = screen and tracked[screen :: ScreenGui]
	return if entry then entry.Scale.Scale else 1
end

function UICorrectionController.ToCanvas(gui: Instance, pixels: Vector2): Vector2
	return pixels / UICorrectionController.GetScale(gui)
end

function UICorrectionController.SetUserScale(value: number)
	userScale = math.clamp(value, 0.5, 1.5)
	for gui in tracked do
		update(gui)
	end
end

for _, child in playerGui:GetChildren() do
	if child:IsA("ScreenGui") then
		track(child)
	end
end
playerGui.ChildAdded:Connect(function(child)
	if child:IsA("ScreenGui") then
		track(child)
	end
end)

return UICorrectionController
