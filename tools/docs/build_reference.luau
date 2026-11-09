--[[
	build_reference.luau
	Se ejecuta en Roblox Studio (barra de comandos o MCP execute_luau, modo Edit).

	Genera la REFERENCIA COMPLETA del código leyendo los scripts de Studio y la guarda en
	ServerStorage > Docs > Reference > <Parte> (ModuleScripts que solo tienen comentarios).
	Para cada script: ruta, tipo, líneas, cabecera, módulos que usa, remotos, atributos
	que escribe/lee y eventos que escucha. Para cada función: firma, línea, si es pública,
	su comentario, los pasos comentados de dentro, a qué funciones llama, qué remotos
	dispara, qué atributos toca y qué devuelve.

	Vuelve a ejecutarlo cuando cambie el código: sobrescribe la referencia.
]]

local SES = game:GetService("ScriptEditorService")

local PARTS = {
	{ Name = "1_Servidor", Title = "SERVIDOR (ServerScriptService > Server, sin AdminCommands)", Roots = { game.ServerScriptService.Server }, Skip = "AdminCommands" },
	{ Name = "2_Comandos", Title = "COMANDOS DE ADMIN (ServerScriptService > Server > AdminCommands)", Roots = { game.ServerScriptService.Server.AdminCommands } },
	{ Name = "3_Ajustes", Title = "AJUSTES (ReplicatedStorage > Settings)", Roots = { game.ReplicatedStorage.Settings } },
	{ Name = "4_Compartido", Title = "COMPARTIDO (ReplicatedStorage > Shared: Modules y Controllers)", Roots = { game.ReplicatedStorage.Shared } },
	{ Name = "5_Cliente", Title = "CLIENTE (StarterPlayer y ReplicatedFirst)", Roots = { game.StarterPlayer, game.ReplicatedFirst } },
}

-- Llamadas que no aportan (librería estándar y tipos de Roblox)
local IGNORE = {}
for _, name in {
	"table", "string", "math", "task", "coroutine", "os", "debug", "utf8", "bit32", "buffer",
	"Vector3", "Vector2", "CFrame", "UDim2", "UDim", "Color3", "Instance", "Enum", "TweenInfo",
	"NumberRange", "NumberSequence", "NumberSequenceKeypoint", "ColorSequence", "ColorSequenceKeypoint",
	"Ray", "Region3", "Rect", "BrickColor", "Random", "RaycastParams", "OverlapParams", "Font",
	"PhysicalProperties", "DateTime", "Axes", "Faces", "PathWaypoint", "self",
} do
	IGNORE[name] = true
end

local function trim(s: string): string
	return (s:gsub("^%s+", ""):gsub("%s+$", ""))
end

local function addUnique(list: { string }, seen: { [string]: boolean }, value: string)
	if not seen[value] then
		seen[value] = true
		table.insert(list, value)
	end
end

-- Datos de un trozo de código: llamadas, remotos, atributos, eventos
local function analyze(lines: { string }, from: number, to: number, localFuncs: { [string]: boolean })
	local info = {
		Calls = {}, Locals = {}, Fires = {}, SetAttr = {}, GetAttr = {}, Events = {}, Steps = {}, Returns = 0, Yields = false,
	}
	local seen = { Calls = {}, Locals = {}, Fires = {}, SetAttr = {}, GetAttr = {}, Events = {} }
	for i = from, to do
		local line = lines[i]
		local code = line:gsub("%-%-.*$", "")
		local comment = line:match("^%s*%-%-%s*(.-)%s*$")
		if comment and comment ~= "" and #info.Steps < 8 and not comment:match("^%[") then
			table.insert(info.Steps, comment)
		end
		for a, sep, b in code:gmatch("([%a_][%w_]*)([%.:])([%a_][%w_]*)%s*%(") do
			if not IGNORE[a] and not (sep == ":" and (b == "Connect" or b == "Once" or b == "Wait" or b == "GetAttribute" or b == "SetAttribute" or b == "FindFirstChild" or b == "WaitForChild" or b == "IsA" or b == "FindFirstChildOfClass" or b == "FindFirstChildWhichIsA" or b == "GetChildren" or b == "GetDescendants" or b == "Destroy" or b == "Clone" or b == "Play" or b == "format" or b == "match" or b == "gsub" or b == "find" or b == "sub" or b == "upper" or b == "lower" or b == "gmatch" or b == "split" or b == "rep" or b == "byte" or b == "Lerp" or b == "Dot" or b == "Cross" or b == "Disconnect" or b == "GetPropertyChangedSignal" or b == "GetAttributeChangedSignal")) then
				addUnique(info.Calls, seen.Calls, a .. sep .. b)
			end
			if b == "FireServer" or b == "FireClient" or b == "FireAllClients" or b == "InvokeServer" or b == "InvokeClient" then
				addUnique(info.Fires, seen.Fires, a .. ":" .. b)
			end
		end
		for name in code:gmatch("([%a_][%w_]*)%s*%(") do
			if localFuncs[name] then
				addUnique(info.Locals, seen.Locals, name)
			end
		end
		for attr in code:gmatch(':SetAttribute%(%s*"([%w_]+)"') do
			addUnique(info.SetAttr, seen.SetAttr, attr)
		end
		for attr in code:gmatch(':GetAttribute%(%s*"([%w_]+)"') do
			addUnique(info.GetAttr, seen.GetAttr, attr)
		end
		for attr in code:gmatch(':GetAttributeChangedSignal%(%s*"([%w_]+)"') do
			addUnique(info.Events, seen.Events, "cambio del atributo " .. attr)
		end
		for signal in code:gmatch("([%w_%.:]+[%w_])%s*:%s*Connect%(") do
			addUnique(info.Events, seen.Events, signal)
		end
		for prop in code:gmatch(':GetPropertyChangedSignal%(%s*"([%w_]+)"') do
			addUnique(info.Events, seen.Events, "cambio de " .. prop)
		end
		if code:match("^%s*return[%s%(]") or code:match("^%s*return$") then
			info.Returns += 1
		end
		if code:match("task%.wait%(") or code:match(":Wait%(") or code:match("Async%(") or code:match(":InvokeServer%(") then
			info.Yields = true
		end
	end
	return info
end

local function list(prefix: string, values: { string }, out: { string }, indent: string)
	if #values > 0 then
		table.insert(out, indent .. prefix .. table.concat(values, ", "))
	end
end

local function header(source: string): string?
	local first = source:sub(1, 400)
	local start = first:find("%-%-%[(=*)%[")
	if not start then
		return nil
	end
	local eq = source:match("%-%-%[(=*)%[", start)
	local close = "]" .. eq .. "]"
	local bodyStart = source:find("[", start + 3 + #eq, true)
	local stop = source:find(close, bodyStart, true)
	if not stop then
		return nil
	end
	return trim(source:sub(bodyStart + 1, stop - 1))
end

-- La línea de la cabecera que habla de la función (las cabeceras listan la API)
local function headerLine(head: string?, name: string): string?
	if not head then
		return nil
	end
	local short = name:match("[%.:]([%w_]+)$") or name
	for _, l in string.split(head, "\n") do
		local plain = trim(l)
		if plain:find(name .. "(", 1, true) or plain:find("." .. short .. "(", 1, true) or plain:find(":" .. short .. "(", 1, true) or plain:match("^" .. short .. "%(") then
			return plain
		end
	end
	return nil
end

-- Descripciones escritas a mano para funciones sin comentario (Docs > Reference > Descripciones)
local DESCRIPTIONS: { [string]: string } = {}
do
	local docsFolder = game.ServerStorage:FindFirstChild("Docs")
	local ref = docsFolder and docsFolder:FindFirstChild("Reference")
	local module = ref and ref:FindFirstChild("Descripciones")
	if module and module:IsA("ModuleScript") then
		-- Una copia para que require no devuelva la versión en caché
		local ok, loaded = pcall(require, module:Clone())
		if ok and type(loaded) == "table" then
			DESCRIPTIONS = loaded
		end
	end
end

local function describeScript(script: LuaSourceContainer): string
	local source = (script.Source:gsub("\r\n", "\n"))
	local lines = string.split(source, "\n")
	local out = {}
	local path = script:GetFullName()
	table.insert(out, string.rep("=", 88))
	table.insert(out, ("%s   [%s · %d líneas]"):format(path, script.ClassName, #lines))
	table.insert(out, string.rep("=", 88))
	local head = header(source)
	if head then
		table.insert(out, "QUÉ ES (cabecera del script):")
		for _, l in string.split(head, "\n") do
			table.insert(out, "\t" .. l:gsub("^\t", ""))
		end
	else
		table.insert(out, "QUÉ ES: (sin cabecera; ver funciones)")
	end

	-- Funciones
	local funcs = {}
	local localFuncs = {}
	for i, line in lines do
		local indent, rest = line:match("^(%s*)(.*)$")
		local isLocal, name, args = nil, nil, nil
		local l, n, a = rest:match("^(local%s+)function%s+([%w_]+)%s*(%b())")
		if n then
			isLocal, name, args = true, n, a
		else
			n, a = rest:match("^function%s+([%w_%.:]+)%s*(%b())")
			if n then
				isLocal, name, args = false, n, a
			else
				n, a = rest:match("^local%s+([%w_]+)%s*=%s*function%s*(%b())")
				if n then
					isLocal, name, args = true, n, a
				else
					n, a = rest:match("^([%w_]+[%.:][%w_%.]+)%s*=%s*function%s*(%b())")
					if n then
						isLocal, name, args = false, n, a
					end
				end
			end
		end
		if name then
			local ret = rest:match("%b()%s*:%s*(.-)%s*$")
			-- Fin: primera línea "end" con la misma sangría
			local finish = #lines
			for j = i + 1, #lines do
				if lines[j]:match("^" .. indent .. "end[%s%),]*$") or lines[j]:match("^" .. indent .. "end%)") then
					finish = j
					break
				end
			end
			-- Comentario de encima
			local comment = {}
			local k = i - 1
			while k >= 1 and lines[k]:match("^%s*%-%-") and not lines[k]:match("^%s*%-%-%[") and #comment < 12 do
				local text = trim((lines[k]:gsub("^%s*%-%-+", "")))
				-- Separadores (------) y títulos de sección entre separadores: no son de la función
				if lines[k]:match("^%s*%-%-%-%-%-%-") then
					break
				end
				table.insert(comment, 1, text)
				k -= 1
			end
			if #comment > 0 and k >= 1 and lines[k]:match("^%s*%-%-%-%-%-%-") then
				comment = {}
			end
			table.insert(funcs, {
				Name = name, Args = args, Ret = ret, Line = i, Finish = finish, Local = isLocal,
				Comment = comment, Nested = #indent > 0,
			})
			if isLocal then
				localFuncs[name] = true
			end
		end
	end

	-- Resumen del script
	local all = analyze(lines, 1, #lines, localFuncs)
	local requires = {}
	local seenReq = {}
	for _, line in lines do
		for req in line:gmatch('require%(.-WaitForChild%("([%w_]+)"%)%)') do
			addUnique(requires, seenReq, req)
		end
		for req in line:gmatch("require%([%w_%.]-%.([%w_]+)%)") do
			addUnique(requires, seenReq, req)
		end
	end
	local remotes, seenRemotes = {}, {}
	for remote in source:gmatch('"([%w_]+Remote)"') do
		addUnique(remotes, seenRemotes, remote)
	end
	table.insert(out, "")
	list("USA (require): ", requires, out, "")
	list("REMOTOS: ", remotes, out, "")
	list("ATRIBUTOS QUE ESCRIBE: ", all.SetAttr, out, "")
	list("ATRIBUTOS QUE LEE: ", all.GetAttr, out, "")
	local publicCount, localCount = 0, 0
	for _, f in funcs do
		if f.Local then
			localCount += 1
		else
			publicCount += 1
		end
	end
	table.insert(out, ("FUNCIONES: %d públicas (API del módulo), %d internas"):format(publicCount, localCount))

	-- Código suelto (lo que se ejecuta al cargar): eventos conectados fuera de funciones
	local topEvents, seenTop = {}, {}
	for i, line in lines do
		if not line:match("^%s") then
			for signal in line:gmatch("([%w_%.:]+[%w_])%s*:%s*Connect%(") do
				addUnique(topEvents, seenTop, signal)
			end
		end
	end
	list("AL CARGAR SE CONECTA A: ", topEvents, out, "")

	for _, f in funcs do
		local info = analyze(lines, f.Line + 1, f.Finish - 1, localFuncs)
		table.insert(out, "")
		local kind = if f.Local then (if f.Nested then "interna (anidada)" else "interna") else "PÚBLICA"
		table.insert(out, ("  ▸ %s%s%s   [%s · línea %d-%d]"):format(f.Name, f.Args, if f.Ret and f.Ret ~= "" then " -> " .. f.Ret else "", kind, f.Line, f.Finish))
		if #f.Comment > 0 then
			table.insert(out, "      Qué hace: " .. table.concat(f.Comment, " "))
		else
			local fromHeader = headerLine(head, f.Name)
			if fromHeader then
				table.insert(out, "      Qué hace (cabecera): " .. fromHeader)
			elseif DESCRIPTIONS[script.Name .. "." .. f.Name] or DESCRIPTIONS[f.Name] then
				table.insert(out, "      Qué hace: " .. (DESCRIPTIONS[script.Name .. "." .. f.Name] or DESCRIPTIONS[f.Name]))
			end
		end
		if #info.Steps > 0 then
			table.insert(out, "      Cómo lo hace (pasos comentados):")
			for _, step in info.Steps do
				table.insert(out, "        · " .. step)
			end
		end
		list("Llama a: ", info.Calls, out, "      ")
		list("Usa funciones del script: ", info.Locals, out, "      ")
		list("Envía por remoto: ", info.Fires, out, "      ")
		list("Escribe atributos: ", info.SetAttr, out, "      ")
		list("Lee atributos: ", info.GetAttr, out, "      ")
		list("Escucha: ", info.Events, out, "      ")
		if info.Yields then
			table.insert(out, "      Espera (yield): sí — no llamarla desde algo que no pueda esperar")
		end
	end
	table.insert(out, "")
	return table.concat(out, "\n")
end

local docs = game.ServerStorage:FindFirstChild("Docs") or Instance.new("Folder")
docs.Name = "Docs"
docs.Parent = game.ServerStorage
local folder = docs:FindFirstChild("Reference")
if not folder then
	folder = Instance.new("Folder")
	folder.Name = "Reference"
	folder.Parent = docs
end

local summary = {}
for _, part in PARTS do
	local scripts = {}
	for _, root in part.Roots do
		for _, d in root:GetDescendants() do
			if d:IsA("LuaSourceContainer") and not (part.Skip and d:GetFullName():find(part.Skip)) then
				table.insert(scripts, d)
			end
		end
		if root:IsA("LuaSourceContainer") then
			table.insert(scripts, root)
		end
	end
	table.sort(scripts, function(a, b)
		return a:GetFullName() < b:GetFullName()
	end)
	local chunks = {
		"--[==[",
		"REFERENCIA COMPLETA — " .. part.Title,
		"Generada automáticamente desde el código de Studio por tools/docs/build_reference.luau",
		("el %s. NO la edites a mano: vuelve a generarla. La explicación de cada sistema y de"):format(os.date("%Y-%m-%d")),
		"cómo encaja todo está en ServerStorage > Docs > FRAMEWORK.",
		"",
		"Cómo leer cada función:",
		"  ▸ nombre(argumentos) -> tipo devuelto   [PÚBLICA = la usan otros scripts · interna = solo este script]",
		"      Qué hace           el comentario que tiene encima en el código",
		"      Cómo lo hace       los pasos comentados dentro de la función, en orden",
		"      Llama a            funciones de otros módulos/servicios que usa (Modulo.Funcion / objeto:Metodo)",
		"      Usa funciones...   funciones internas del mismo script a las que llama",
		"      Envía por remoto   mensajes al otro lado (cliente ↔ servidor)",
		"      Escribe/Lee atrib. atributos de Roblox que cambia o consulta",
		"      Escucha            eventos a los que se conecta",
		"",
		("Scripts en esta parte: %d"):format(#scripts),
		"",
	}
	for _, s in scripts do
		table.insert(chunks, (describeScript(s):gsub("%]==%]", "] ==]")))
		task.wait()
	end
	table.insert(chunks, "]==]\nreturn nil\n")
	local text = table.concat(chunks, "\n")
	local module = folder:FindFirstChild(part.Name)
	if not module then
		module = Instance.new("ModuleScript")
		module.Name = part.Name
		module.Parent = folder
	end
	SES:UpdateSourceAsync(module, function()
		return text
	end)
	table.insert(summary, ("%s: %d scripts, %d KB"):format(part.Name, #scripts, math.floor(#text / 1024)))
end
return table.concat(summary, "\n")
