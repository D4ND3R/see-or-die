--!strict
--[[
	TransitionClient
	Tipo: LocalScript
	Ruta: StarterPlayer > StarterPlayerScripts > Client > TransitionClient

	Cuándo sale la cortina de transición (TransitionController):
	  · El servidor la pide (RoundRemote "Transition" { Action = "Cover" | "Reveal",
	    Text, Sub, Hold }): antes de llevar a todos al mapa y antes de devolverlos al lobby.
	  · Al morir: primero se ve el ragdoll un momento y después la cortina tapa la pantalla
	    hasta que tienes personaje nuevo (en el lobby o, en los modos con reaparición, en el
	    mapa). Si reapareces enseguida, no sale.
	  · Al tener personaje nuevo con la pantalla tapada, se destapa.
	  · Si empieza la cinemática de fin de ronda (RoundStatus = "gameover") se destapa para
	    que se vea.
	La carga de la partida (MatchLoadingClient) y "Back to lobby" (MenuClient) también la usan.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local TransitionController = require(Shared:WaitForChild("Controllers"):WaitForChild("TransitionController"))
local RoundRemote = Shared:WaitForChild("Remotes"):WaitForChild("RoundRemote") :: RemoteEvent

local player = Players.LocalPlayer

local RAGDOLL_VIEW_TIME = 1.6 -- s que se ve el cuerpo antes de tapar
local RESPAWN_WAIT = 9 -- s como mucho tapada esperando personaje nuevo
local REVEAL_AFTER_SPAWN = 0.35

local waitingCharacter: Model? = nil -- personaje muerto por el que se tapó la pantalla

local function inMenu(): boolean
	return player:GetAttribute("InMenu") == true
end

local function onDied(character: Model)
	if inMenu() then
		return
	end
	task.wait(RAGDOLL_VIEW_TIME)
	-- Reapareció ya (modos con reaparición rápida) o empezó la cinemática final
	if player.Character ~= character or workspace:GetAttribute("RoundStatus") == "gameover" then
		return
	end
	-- Está la pantalla de muerte (DeathClient, cámara sobre el mapa): ella tapa todo y te
	-- devuelve al lobby; la cortina de "Respawning…" no debe salir encima
	local deathGui = player:FindFirstChildOfClass("PlayerGui") and player.PlayerGui:FindFirstChild("DeathGui")
	if deathGui and deathGui:IsA("ScreenGui") and deathGui.Enabled then
		return
	end
	waitingCharacter = character
	local inRound = workspace:GetAttribute("RoundStatus") == "ingame"
	TransitionController.Cover({
		Text = if inRound then "ELIMINATED!" else "OUCH!",
		Sub = "Respawning…",
		Hold = RESPAWN_WAIT,
	})
	-- Si el personaje nuevo llegó mientras se tapaba, se destapa ya
	if player.Character ~= character and waitingCharacter == character then
		waitingCharacter = nil
		TransitionController.Reveal(REVEAL_AFTER_SPAWN)
	end
end

local function onCharacter(character: Model)
	if waitingCharacter and waitingCharacter ~= character then
		waitingCharacter = nil
		TransitionController.Reveal(REVEAL_AFTER_SPAWN)
	elseif TransitionController.IsCovered() and not waitingCharacter then
		-- Tapada por el servidor para volver al lobby: se destapa con el personaje nuevo.
		-- Al entrar en la partida no: la destapa la pantalla de carga.
		local status = workspace:GetAttribute("RoundStatus")
		if status ~= "loading" and status ~= "modevote" then
			TransitionController.Reveal(REVEAL_AFTER_SPAWN)
		end
	end
	local humanoid = character:WaitForChild("Humanoid", 10)
	if humanoid and humanoid:IsA("Humanoid") then
		humanoid.Died:Connect(function()
			onDied(character)
		end)
	end
end

if player.Character then
	task.spawn(onCharacter, player.Character)
end
player.CharacterAdded:Connect(onCharacter)

RoundRemote.OnClientEvent:Connect(function(kind: string, payload: any)
	if kind ~= "Transition" or type(payload) ~= "table" then
		return
	end
	if payload.Action == "Cover" then
		waitingCharacter = nil
		TransitionController.Cover({
			Text = if type(payload.Text) == "string" then payload.Text else nil,
			Sub = if type(payload.Sub) == "string" then payload.Sub else nil,
			Hold = if type(payload.Hold) == "number" then payload.Hold else nil,
		})
	elseif payload.Action == "Reveal" then
		waitingCharacter = nil
		TransitionController.Reveal(if type(payload.Delay) == "number" then payload.Delay else nil)
	end
end)

-- La cinemática de fin de ronda tiene que verse
workspace:GetAttributeChangedSignal("RoundStatus"):Connect(function()
	if workspace:GetAttribute("RoundStatus") == "gameover" and TransitionController.IsCovered() then
		waitingCharacter = nil
		TransitionController.Reveal()
	end
end)
