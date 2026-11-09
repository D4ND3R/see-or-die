--[[
	run.luau
	Ejecuta los constructores de interfaz y mundo en Roblox Studio (execute_luau del MCP o
	la Command Bar, modo Edit) con tools/studio_sync_server.py en marcha:

	  local run = loadstring(game:GetService("HttpService"):GetAsync("http://127.0.0.1:34873/tools/ui/run.luau"))()
	  print(run({ "ui", "shop", "round", "world" }, { HudGui = true }))

	El primer argumento dice qué constructores ejecutar; el segundo, qué elementos
	regenerar aunque ya existan (se pierden los cambios hechos en Studio en esos).
	HttpEnabled se activa solo mientras se descargan los archivos.
]]

local HttpService = game:GetService("HttpService")

local BASE = "http://127.0.0.1:34873/"
local FILES = {
	ui = "tools/ui/build_ui.luau",
	shop = "tools/ui/build_ui_shop.luau",
	round = "tools/ui/build_ui_round.luau",
	menus = "tools/ui/build_ui_menus.luau",
	v3 = "tools/ui/build_ui_v3.luau",
	v4 = "tools/ui/build_ui_v4.luau",
	world = "tools/world/build_world.luau",
}

return function(which: { string }, rebuild: { [string]: boolean }?): string
	local previous = HttpService.HttpEnabled
	HttpService.HttpEnabled = true
	local ok, result = pcall(function()
		local ids = HttpService:JSONDecode(HttpService:GetAsync(BASE .. "assets/asset-ids.json", true))
		local presets = HttpService:JSONDecode(HttpService:GetAsync(BASE .. "tools/assets/vfx-presets.json", true))
		local makeKit = assert(loadstring(HttpService:GetAsync(BASE .. "tools/ui/kit.luau", true)))()
		local sources = {}
		for _, name in which do
			local path = assert(FILES[name], "Constructor desconocido: " .. tostring(name))
			sources[name] = assert(loadstring(HttpService:GetAsync(BASE .. path, true), name))
		end
		return { Ids = ids, Presets = presets, MakeKit = makeKit, Sources = sources }
	end)
	HttpService.HttpEnabled = previous
	if not ok then
		return "ERROR al descargar: " .. tostring(result)
	end
	local log = {}
	local kit = result.MakeKit(result.Ids, rebuild or {}, log)
	for _, name in which do
		local okBuild, err = pcall(result.Sources[name], { Kit = kit, Presets = result.Presets })
		if not okBuild then
			table.insert(log, ("ERROR   %s: %s"):format(name, tostring(err)))
		end
	end
	return "ok\n" .. table.concat(log, "\n")
end
