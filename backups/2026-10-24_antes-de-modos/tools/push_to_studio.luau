--[[
	push_to_studio.luau
	Se ejecuta en Roblox Studio (herramienta execute_luau del MCP, modo Edit) con
	tools/studio_sync_server.py en marcha. Lee tools/studio-manifest.json y:
	  · crea o actualiza cada script con push = true (y las carpetas intermedias),
	  · borra las rutas de "remove",
	  · crea las instancias de "instances" que falten (RemoteEvents, carpetas...).
	HttpEnabled se activa solo durante la operación y se restaura al terminar.
]]

local HttpService = game:GetService("HttpService")
local ScriptEditorService = game:GetService("ScriptEditorService")

local BASE = "http://127.0.0.1:34873/"

local function service(name: string): Instance
	if name == "Workspace" then
		return workspace
	end
	return game:GetService(name)
end

local function findPath(path: { string }, create: boolean, leafClass: string?): Instance?
	local current: Instance = service(path[1])
	for index = 2, #path do
		local name = path[index]
		local child = current:FindFirstChild(name)
		if not child then
			if not create then
				return nil
			end
			child = Instance.new(if index == #path and leafClass then leafClass else "Folder")
			child.Name = name
			child.Parent = current
		end
		current = child
	end
	return current
end

local function setSource(target: Instance, source: string)
	local ok = pcall(function()
		ScriptEditorService:UpdateSourceAsync(target :: any, function()
			return source
		end)
	end)
	if not ok then
		(target :: any).Source = source
	end
end

local previous = HttpService.HttpEnabled
local log = {}
local ok, err = pcall(function()
	HttpService.HttpEnabled = true
	local manifest = HttpService:JSONDecode(HttpService:GetAsync(BASE .. "tools/studio-manifest.json", true))

	for _, entry in manifest.scripts do
		if not entry.push then
			continue
		end
		local source = HttpService:GetAsync(BASE .. entry.file, true)
		local target = findPath(entry.path, true, entry.class) :: Instance
		if target.ClassName ~= entry.class then
			-- Clase distinta (p. ej. Script → LocalScript): se sustituye conservando los hijos
			local replacement = Instance.new(entry.class)
			replacement.Name = target.Name
			for _, child in target:GetChildren() do
				child.Parent = replacement
			end
			replacement.Parent = target.Parent
			target:Destroy()
			target = replacement
		end
		setSource(target, source)
		table.insert(log, "OK      " .. table.concat(entry.path, "."))
	end

	for _, path in manifest.remove do
		local target = findPath(path, false)
		if target then
			target:Destroy()
			table.insert(log, "REMOVED " .. table.concat(path, "."))
		end
	end

	for _, entry in manifest.instances do
		if not findPath(entry.path, false) then
			findPath(entry.path, true, entry.class)
			table.insert(log, "CREATED " .. table.concat(entry.path, ".") .. " (" .. entry.class .. ")")
		end
	end
end)
HttpService.HttpEnabled = previous

return (if ok then "ok" else "ERROR: " .. tostring(err)) .. "\n" .. table.concat(log, "\n")
