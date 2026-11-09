--!strict
--[[
	ScrollCanvasClient
	Tipo: LocalScript
	Ruta: StarterPlayer > StarterPlayerScripts > Client > ScrollCanvasClient

	Arregla la altura del área de scroll de todas las listas con scroll de la interfaz
	(inventario, armería, emotes, ajustes, créditos, clasificaciones...).

	El problema: con AutomaticCanvasSize = Y, la separación entre filas (CellPadding /
	Padding) y los márgenes (UIPadding) en Scale se miden contra el área de scroll, que
	crece con el contenido; Roblox calcula la altura con los valores de antes y la última
	fila se queda cortada a la mitad.

	La solución: esas medidas se pasan a píxeles a partir del tamaño VISIBLE del
	ScrollingFrame (el mismo aspecto que en Studio) y la altura del área se calcula a mano
	con el contenido real (AbsoluteContentSize) + márgenes. Se recalcula cuando cambia el
	contenido o el tamaño de la pantalla. Las GUIs siguen diseñadas en Scale en Studio.

	Se aplica a los ScrollingFrame con AutomaticCanvasSize = Y y un UIGridLayout o
	UIListLayout. Atributo NoAutoCanvas = true en un ScrollingFrame: no se toca.
]]

local Players = game:GetService("Players")

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

type Original = {
	PadTop: UDim,
	PadBottom: UDim,
	CellPadding: UDim2?,
	CellSize: UDim2?,
	ListPadding: UDim?,
}

local handled: { [ScrollingFrame]: boolean } = {}
-- Altura de diseño de las filas de las listas (las que la tienen en Scale)
local rowHeights: { [GuiObject]: UDim } = {}

local function fit(scroll: ScrollingFrame)
	if handled[scroll] or scroll:GetAttribute("NoAutoCanvas") == true then
		return
	end
	if scroll.AutomaticCanvasSize ~= Enum.AutomaticSize.Y then
		return
	end
	local layout = scroll:FindFirstChildWhichIsA("UIGridStyleLayout")
	if not layout then
		return
	end
	handled[scroll] = true
	local padding = scroll:FindFirstChildOfClass("UIPadding")
	-- Valores de diseño (en Scale) para convertirlos siempre desde el original
	local original: Original = {
		PadTop = if padding then padding.PaddingTop else UDim.new(),
		PadBottom = if padding then padding.PaddingBottom else UDim.new(),
		CellPadding = if layout:IsA("UIGridLayout") then layout.CellPadding else nil,
		-- Sin UIAspectRatioConstraint la altura de la celda también va en Scale del área
		CellSize = if layout:IsA("UIGridLayout") and not layout:FindFirstChildOfClass("UIAspectRatioConstraint") then layout.CellSize else nil,
		ListPadding = if layout:IsA("UIListLayout") then layout.Padding else nil,
	}
	scroll.AutomaticCanvasSize = Enum.AutomaticSize.None

	-- Filas de una lista vertical con la altura en Scale: también se miden contra el área
	-- de scroll, así que se pasan a píxeles del tamaño visible
	local function trackRow(child: Instance)
		if not layout:IsA("UIListLayout") or not child:IsA("GuiObject") or rowHeights[child] then
			return
		end
		if child.Size.Y.Scale ~= 0 and not child:FindFirstChildOfClass("UIAspectRatioConstraint") then
			rowHeights[child] = child.Size.Y
			child.Destroying:Connect(function()
				rowHeights[child] = nil
			end)
		end
	end
	for _, child in scroll:GetChildren() do
		trackRow(child)
	end

	local updating = false
	local function update()
		if updating then
			return
		end
		updating = true
		local view = scroll.AbsoluteSize
		local function toPixels(value: UDim, base: number): number
			return value.Scale * base + value.Offset
		end
		local top = toPixels(original.PadTop, view.Y)
		local bottom = toPixels(original.PadBottom, view.Y)
		if padding then
			padding.PaddingTop = UDim.new(0, top)
			padding.PaddingBottom = UDim.new(0, bottom)
		end
		if layout:IsA("UIGridLayout") and original.CellPadding then
			local cellPadding = original.CellPadding
			layout.CellPadding = UDim2.new(cellPadding.X.Scale, cellPadding.X.Offset, 0, toPixels(cellPadding.Y, view.Y))
			local cellSize = original.CellSize
			if cellSize then
				layout.CellSize = UDim2.new(cellSize.X.Scale, cellSize.X.Offset, 0, toPixels(cellSize.Y, view.Y))
			end
		elseif layout:IsA("UIListLayout") and original.ListPadding and layout.FillDirection == Enum.FillDirection.Vertical then
			layout.Padding = UDim.new(0, toPixels(original.ListPadding, view.Y))
			for _, child in scroll:GetChildren() do
				local height = if child:IsA("GuiObject") then rowHeights[child] else nil
				if height then
					local row = child :: GuiObject
					row.Size = UDim2.new(row.Size.X.Scale, row.Size.X.Offset, 0, toPixels(height, view.Y))
				end
			end
		end
		local content = layout.AbsoluteContentSize.Y
		scroll.CanvasSize = UDim2.new(0, 0, 0, math.ceil(content + top + bottom))
		updating = false
	end

	scroll.ChildAdded:Connect(function(child)
		trackRow(child)
		task.defer(update)
	end)
	layout:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(update)
	scroll:GetPropertyChangedSignal("AbsoluteSize"):Connect(update)
	scroll.Destroying:Connect(function()
		handled[scroll] = nil
	end)
	update()
	-- Cuando aparecen las tarjetas por código, el layout tarda un frame en medirlas
	task.defer(update)
end

local function consider(instance: Instance)
	if instance:IsA("ScrollingFrame") then
		-- El layout puede llegar después que el ScrollingFrame
		task.defer(fit, instance)
	end
end

for _, descendant in playerGui:GetDescendants() do
	consider(descendant)
end
playerGui.DescendantAdded:Connect(consider)
