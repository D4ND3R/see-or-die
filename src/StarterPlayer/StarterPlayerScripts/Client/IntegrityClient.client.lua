--!strict
--[[
	IntegrityClient
	Tipo: LocalScript
	Ruta: StarterPlayer > StarterPlayerScripts > Client > IntegrityClient

	Mitad cliente de ClientIntegrityService (detección de cambios en el cliente):
	  · Manda un latido cada AntiCheatConfig.Integrity.HeartbeatInterval segundos con la
	    clave que le dio el servidor y un número de secuencia.
	  · En cada latido incluye lo raro que ha visto:
	      - Gravity: la gravedad local no es la del servidor (workspace ServerGravity).
	      - ScriptRemoved / ScriptDisabled: falta o se apagó un script del juego que
	        estaba al entrar (StarterPlayerScripts).
	      - InjectedScript: aparece un LocalScript dentro de tu personaje o tu PlayerGui
	        que no viene de StarterGui / StarterCharacterScripts.
	Si este script se borra o se para, el servidor deja de recibir latidos y lo nota.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterGui = game:GetService("StarterGui")
local StarterPlayer = game:GetService("StarterPlayer")
local SettingsFolder = ReplicatedStorage:WaitForChild("Settings")

local AntiCheatConfig = require(SettingsFolder:WaitForChild("AntiCheatConfig")) :: any
local config = AntiCheatConfig.Integrity
if not config or not config.Enabled then
	return
end
local remote = ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Remotes"):WaitForChild("IntegrityRemote", 30) :: RemoteEvent?
if not remote then
	warn("[IntegrityClient] Falta Remotes > IntegrityRemote.")
	return
end

local player = Players.LocalPlayer
local playerScripts = player:WaitForChild("PlayerScripts")
local key: string? = nil
local seq = 0
local reports: { { Kind: string, Detail: string } } = {}
local reported: { [string]: boolean } = {}

local function report(kind: string, detail: string)
	local id = kind .. ":" .. detail
	if reported[id] then
		return
	end
	reported[id] = true
	table.insert(reports, { Kind = kind, Detail = detail })
end

-- Scripts del juego que había al entrar (los que se copian de StarterPlayerScripts)
local expected: { [LuaSourceContainer]: string } = {}
task.delay(config.StartupGrace, function()
	for _, item in playerScripts:GetDescendants() do
		if item:IsA("LocalScript") or item:IsA("ModuleScript") then
			expected[item] = item:GetFullName()
		end
	end
end)

-- Nombres de LocalScripts que sí pueden aparecer en el personaje y en PlayerGui
local allowed: { [string]: boolean } = {}
for _, root in { StarterGui, StarterPlayer:FindFirstChild("StarterCharacterScripts") } do
	if root then
		for _, item in root:GetDescendants() do
			if item:IsA("LocalScript") then
				allowed[item.Name] = true
			end
		end
	end
end
for _, name in config.AllowedScriptNames or {} do
	allowed[name] = true
end

local function watchInjected(root: Instance)
	root.DescendantAdded:Connect(function(item)
		if item:IsA("LocalScript") and not allowed[item.Name] then
			-- Los scripts de las armas que entrega el servidor (atributo WeaponName, p. ej.
			-- el RPG) son legítimos
			local tool = item:FindFirstAncestorOfClass("Tool")
			if tool and tool:GetAttribute("WeaponName") ~= nil then
				return
			end
			report("InjectedScript", item.Name)
		end
	end)
end
watchInjected(player:WaitForChild("PlayerGui"))
player.CharacterAdded:Connect(watchInjected)
if player.Character then
	watchInjected(player.Character)
end

local function check()
	local serverGravity = workspace:GetAttribute("ServerGravity")
	if type(serverGravity) == "number" and math.abs(workspace.Gravity - serverGravity) > 1 then
		report("Gravity", ("%.0f"):format(workspace.Gravity))
	end
	for item, name in expected do
		if not item:IsDescendantOf(playerScripts) then
			expected[item] = nil
			report("ScriptRemoved", name)
		elseif item:IsA("LocalScript") and not item.Enabled then
			report("ScriptDisabled", name)
		end
	end
end

remote.OnClientEvent:Connect(function(kind: string, value: any)
	if kind == "Key" and type(value) == "string" then
		key = value
	end
end)
remote:FireServer("NeedKey")

while true do
	task.wait(config.HeartbeatInterval)
	if key then
		check()
		seq += 1
		remote:FireServer("Beat", key, seq, reports)
		reports = {}
	end
end
