--!strict
--[[
	ClientIntegrityService
	Tipo: ModuleScript (servidor)
	Ruta: ServerScriptService > Server > Modules > ClientIntegrityService

	Detección de cambios en el cliente (la otra mitad es IntegrityClient). La pone en
	marcha AntiCheatService.Start; los ajustes están en AntiCheatConfig.Integrity.

	Límite honesto: el cliente es del jugador, así que nada de lo que corre en él es
	imposible de saltar. Esto pilla a los exploits normales (y deja rastro de los buenos):
	  · Latido: IntegrityClient manda un latido cada pocos segundos con un número de
	    secuencia y una clave que el servidor le da al entrar. Si deja de llegar (alguien
	    borró o paró el script, o congeló el cliente) o llega con la clave mala o la
	    secuencia rota, suma puntos.
	  · Informes: el cliente comprueba lo que el servidor no puede ver (la gravedad local,
	    los scripts del juego borrados o desactivados, LocalScripts metidos en sitios
	    raros) y lo manda en el latido.
	Todo suma puntos en AntiCheatService.Flag (que en Studio solo avisa en la consola).
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local HttpService = game:GetService("HttpService")
local RunService = game:GetService("RunService")

type Flag = (player: Player, points: number, reason: string, detail: string?) -> ()
type State = { Key: string, Seq: number, Joined: number, Last: number?, Missed: number }

local ClientIntegrityService = {}

local states: { [Player]: State } = {}
local started = false

-- Puntos por cada tipo de informe del cliente (lo que no está aquí no suma)
local REPORT_POINTS: { [string]: string } = {
	Gravity = "GravityPoints",
	ScriptRemoved = "TamperPoints",
	ScriptDisabled = "TamperPoints",
	InjectedScript = "InjectedPoints",
}

function ClientIntegrityService.Start(flag: Flag, config: { [string]: any })
	if started or not config.Enabled then
		return
	end
	started = true
	local remotes = ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Remotes")
	local remote = remotes:FindFirstChild("IntegrityRemote") :: RemoteEvent?
	if not remote then
		local created = Instance.new("RemoteEvent")
		created.Name = "IntegrityRemote"
		created.Parent = remotes
		remote = created
	end
	assert(remote)
	-- La gravedad buena la decide el servidor; el cliente compara la suya con esta
	workspace:SetAttribute("ServerGravity", workspace.Gravity)
	workspace:GetPropertyChangedSignal("Gravity"):Connect(function()
		workspace:SetAttribute("ServerGravity", workspace.Gravity)
	end)

	local function onPlayer(player: Player)
		local state: State = { Key = HttpService:GenerateGUID(false), Seq = 0, Joined = os.clock(), Missed = 0 }
		states[player] = state
		remote:FireClient(player, "Key", state.Key)
	end
	Players.PlayerAdded:Connect(onPlayer)
	for _, player in Players:GetPlayers() do
		task.spawn(onPlayer, player)
	end
	Players.PlayerRemoving:Connect(function(player)
		states[player] = nil
	end)

	remote.OnServerEvent:Connect(function(player: Player, kind: any, key: any, seq: any, reports: any)
		local state = states[player]
		if not state then
			return
		end
		if kind == "NeedKey" then
			-- El cliente se cargó tarde y se perdió la clave
			remote:FireClient(player, "Key", state.Key)
			return
		end
		if kind ~= "Beat" then
			return
		end
		if key ~= state.Key or type(seq) ~= "number" or seq ~= state.Seq + 1 then
			flag(player, config.TamperPoints, "Integrity", "bad heartbeat")
			state.Seq = if type(seq) == "number" then seq else state.Seq
			state.Last = os.clock()
			return
		end
		state.Seq = seq
		state.Last = os.clock()
		state.Missed = 0
		if type(reports) ~= "table" then
			return
		end
		local count = 0
		for _, report in reports do
			count += 1
			if count > 10 or type(report) ~= "table" then
				break
			end
			local pointsKey = REPORT_POINTS[tostring(report.Kind)]
			if pointsKey then
				flag(player, config[pointsKey], "Client" .. tostring(report.Kind), tostring(report.Detail):sub(1, 80))
			end
		end
	end)

	-- Latidos que faltan
	local timer = 0
	RunService.Heartbeat:Connect(function(dt)
		timer += dt
		if timer < 1 then
			return
		end
		timer = 0
		local now = os.clock()
		for player, state in states do
			local since = if state.Last then now - state.Last else now - state.Joined
			local limit = if state.Last then config.HeartbeatTimeout else config.FirstHeartbeatTimeout
			if since > limit then
				state.Missed += 1
				state.Last = now -- un aviso por cada ventana sin latido
				flag(player, config.MissingPoints, "Integrity", ("no heartbeat (%d)"):format(state.Missed))
			end
		end
	end)
end

return ClientIntegrityService
