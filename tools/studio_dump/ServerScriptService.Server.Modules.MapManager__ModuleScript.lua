
--!strict

local ServerStorage = game:GetService("ServerStorage")
local Workspace = game:GetService("Workspace")

local Maps = ServerStorage:WaitForChild("Maps")
local random = Random.new()

export type MapInstance = {
	name: string,
	model: Model
}

local CurrentMap: MapInstance? = nil
local LastMapName: string? = nil

local MapManager = {}

function MapManager.GetMap(): MapInstance?
	local AvailableMaps: {MapInstance} = {}

	for _, v in ipairs(Maps:GetChildren()) do
		if not v:IsA("Model") then
			continue
		end

		-- Evitar repetir el mapa anterior.
		if LastMapName == v.Name then
			continue
		end

		table.insert(AvailableMaps, {
			name = v.Name,
			model = v
		})
	end

	local OptionsSize = #AvailableMaps

	if OptionsSize == 0 then
		-- Si solo existe un mapa, permitir reutilizarlo.
		for _, v in ipairs(Maps:GetChildren()) do
			if not v:IsA("Model") then
				continue
			end

			table.insert(AvailableMaps, {
				name = v.Name,
				model = v
			})
		end
	end

	OptionsSize = #AvailableMaps

	if OptionsSize == 0 then
		warn("No hay mapas disponibles en ServerStorage.Maps")
		return nil
	end

	local ChosenMap = random:NextInteger(1, OptionsSize)

	return AvailableMaps[ChosenMap]
end

function MapManager.UnloadCurrentMap()
	local map = CurrentMap
	if not map then
		return
	end

	map.model:Destroy()
	CurrentMap = nil
end

function MapManager.LoadMap(
	map: MapInstance,
	pos: CFrame
): MapInstance?
	if CurrentMap then
		warn("Ya hay un mapa cargado")
		return nil
	end

	if not map.model:IsDescendantOf(Maps) then
		warn(("El mapa %s ya no está en ServerStorage.Maps"):format(map.name))
		return nil
	end

	local NewModel = map.model:Clone()

	NewModel:PivotTo(pos)
	NewModel.Parent = Workspace

	local LoadedMap: MapInstance = {
		name = map.name,
		model = NewModel
	}

	CurrentMap = LoadedMap
	LastMapName = LoadedMap.name

	return LoadedMap
end

function MapManager.GetCurrentMap(): MapInstance?
	return CurrentMap
end

return MapManager
