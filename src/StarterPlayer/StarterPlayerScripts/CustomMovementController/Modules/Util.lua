--[[
	Util
	Tipo: ModuleScript
	Ruta: StarterPlayer > StarterPlayerScripts > CustomMovementController > Modules > Util

	Utilidades compartidas: Maid (limpieza de recursos), Signal (eventos ligeros),
	suavizado independiente del framerate y registro sin inundar la consola.
]]

local Util = {}

local LOG_PREFIX = "[CustomMovement]"
local warnedKeys: { [string]: boolean } = {}

function Util.Warn(message: string)
	warn(LOG_PREFIX .. " " .. message)
end

-- Advierte una sola vez por clave.
function Util.WarnOnce(key: string, message: string)
	if warnedKeys[key] then
		return
	end
	warnedKeys[key] = true
	Util.Warn(message)
end

function Util.Print(message: string)
	print(LOG_PREFIX .. " " .. message)
end

-- Factor de interpolación exponencial: value += (target - value) * ExpAlpha(rate, dt)
function Util.ExpAlpha(responsiveness: number, dt: number): number
	if responsiveness == math.huge then
		return 1
	end
	return 1 - math.exp(-responsiveness * dt)
end

function Util.Lerp(a: number, b: number, t: number): number
	return a + (b - a) * t
end

function Util.Approach(current: number, target: number, maxDelta: number): number
	if current < target then
		return math.min(current + maxDelta, target)
	end
	return math.max(current - maxDelta, target)
end

-- Intensidad 0–1 de un aterrizaje a partir de la velocidad vertical de impacto.
function Util.LandingIntensity(impactSpeed: number, landing): number
	local range = math.max(landing.MaxImpactSpeed - landing.MinImpactSpeed, 1e-3)
	return math.clamp((impactSpeed - landing.MinImpactSpeed) / range, 0, 1)
end

--------------------------------------------------------------------------------
-- Maid: agrupa conexiones, instancias, funciones y objetos para limpiarlos juntos.
--------------------------------------------------------------------------------
local Maid = {}
Maid.__index = Maid

function Maid.new()
	return setmetatable({ _items = {} }, Maid)
end

function Maid:Give(item)
	table.insert(self._items, item)
	return item
end

function Maid:Clean()
	local items = self._items
	self._items = {}
	for index = #items, 1, -1 do
		local item = items[index]
		local kind = typeof(item)
		if kind == "RBXScriptConnection" then
			item:Disconnect()
		elseif kind == "Instance" then
			item:Destroy()
		elseif kind == "function" then
			local ok, err = pcall(item)
			if not ok then
				Util.Warn("Error durante la limpieza: " .. tostring(err))
			end
		elseif kind == "thread" then
			pcall(task.cancel, item)
		elseif kind == "table" then
			if type(item.Destroy) == "function" then
				item:Destroy()
			elseif type(item.Disconnect) == "function" then
				item:Disconnect()
			end
		end
	end
end

Maid.Destroy = Maid.Clean
Util.Maid = Maid

--------------------------------------------------------------------------------
-- Signal: evento ligero sin BindableEvent. Cada manejador corre en su propio hilo.
--------------------------------------------------------------------------------
local Signal = {}
Signal.__index = Signal

function Signal.new()
	return setmetatable({ _handlers = {} }, Signal)
end

function Signal:Connect(handler: (...any) -> ())
	local handlers = self._handlers
	local entry = { Handler = handler, Connected = true }
	table.insert(handlers, entry)
	return {
		Disconnect = function()
			if not entry.Connected then
				return
			end
			entry.Connected = false
			local index = table.find(handlers, entry)
			if index then
				table.remove(handlers, index)
			end
		end,
	}
end

function Signal:Fire(...)
	for _, entry in table.clone(self._handlers) do
		if entry.Connected then
			task.spawn(entry.Handler, ...)
		end
	end
end

Util.Signal = Signal

return Util
