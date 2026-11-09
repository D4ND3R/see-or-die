--!strict
--[[
	RoundGuiScript
	Tipo: LocalScript
	Ruta: StarterPlayer > StarterPlayerScripts > Client > Client > RoundGuiScript

	Estado de la ronda arriba en el centro y anuncios grandes en pantalla. El GUI está en
	StarterGui > RoundGui (editable en Studio):

	  RoundGui
	    Top
	      Status > Title          estado ("ESPERANDO JUGADORES", "EN RONDA"...)
	      Timer > Fill, TimeLabel  tiempo restante; Fill se encoge con el tiempo
	    Announcement               al empezar la ronda (tu rol) y al terminar (ganador)
	      Character · Title · Subtitle

	Sonidos y efectos: banner al cambiar de estado, pitidos en la cuenta atrás y
	victoria o derrota al terminar.
]]

local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Modules = Shared:WaitForChild("Modules")
local Controllers = Shared:WaitForChild("Controllers")
local AssetIds = require(Modules:WaitForChild("AssetIds"))
local SfxController = require(Controllers:WaitForChild("SfxController"))
local VfxController = require(Controllers:WaitForChild("VfxController"))
local UiVfxController = require(Controllers:WaitForChild("UiVfxController"))

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local gui = playerGui:WaitForChild("RoundGui", 30) :: ScreenGui?
if not gui then
	warn("[RoundGuiScript] Falta StarterGui > RoundGui.")
	return
end

local top = gui:WaitForChild("Top")
local status = top:WaitForChild("Status") :: GuiObject
local statusTitle = status:WaitForChild("Title") :: TextLabel
local timer = top:WaitForChild("Timer") :: GuiObject
local timerFill = timer:FindFirstChild("Fill")
local timeLabel = timer:WaitForChild("TimeLabel") :: TextLabel
local announcement = gui:WaitForChild("Announcement") :: GuiObject
local announcementCharacter = announcement:FindFirstChild("Character")
local announcementTitle = announcement:FindFirstChild("Title")
local announcementSubtitle = announcement:FindFirstChild("Subtitle")
local fillSize = if timerFill and timerFill:IsA("GuiObject") then timerFill.Size else UDim2.fromScale(1, 1)

local remote = Shared:WaitForChild("Remotes"):WaitForChild("RoundGuiRemote")
assert(remote:IsA("RemoteEvent"), "RoundGuiRemote debe ser un RemoteEvent")

local TITLES: { [string]: string } = {
	waiting = "ESPERANDO JUGADORES",
	intermission = "INTERMEDIO",
	ingame = "EN RONDA",
	gameover = "RONDA TERMINADA",
}
local RESULTS: { [string]: string } = {
	blind = "¡GANÓ EL CIEGO!",
	survivor = "¡GANARON LOS SUPERVIVIENTES!",
	draw = "EMPATE",
}
local ROLES = {
	blind = {
		Image = "CharacterBlind",
		Title = "¡ERES EL CIEGO!",
		Subtitle = "No ves nada: guíate por los sonidos, las huellas y tu eco (Q).",
	},
	survivor = {
		Image = "CharacterSurvivor",
		Title = "¡ERES SUPERVIVIENTE!",
		Subtitle = "Escóndete del ciego. Cada 10 s silbarás aunque no quieras: ¡muévete!",
	},
}

local lastStatus = ""
local statusMax = 1 -- segundos con los que empezó el estado actual (para la barra)
local lastSecond = -1
local hideToken = 0

local function waitingMessage(): string
	local minimum = workspace:GetAttribute("MinPlayers")
	if type(minimum) == "number" then
		return ("ESPERANDO JUGADORES (MÍN. %d)"):format(minimum)
	end
	return TITLES.waiting
end

local function announce(imageKey: string?, title: string, subtitle: string, duration: number)
	hideToken += 1
	local token = hideToken
	if announcementCharacter and announcementCharacter:IsA("ImageLabel") then
		announcementCharacter.Visible = imageKey ~= nil
		announcementCharacter.Image = if imageKey then AssetIds.Images[imageKey] or "" else ""
	end
	if announcementTitle and announcementTitle:IsA("TextLabel") then
		announcementTitle.Text = title
	end
	if announcementSubtitle and announcementSubtitle:IsA("TextLabel") then
		announcementSubtitle.Text = subtitle
	end
	UiVfxController.OpenPanel(announcement)
	UiVfxController.Burst("RewardReveal", announcement, { Scale = 30 })
	task.delay(duration, function()
		if hideToken == token and announcement.Visible then
			UiVfxController.ClosePanel(announcement)
		end
	end)
end

local function onGameOver(winner: string?)
	local result = if winner then RESULTS[winner] else nil
	local role = player:GetAttribute("Role")
	local participated = player:GetAttribute("Status") == "game" or player:GetAttribute("Status") == "spectator"
	local imageKey = if winner == "blind" then "CharacterBlind" elseif winner == "survivor" then "CharacterSurvivor" else nil
	if participated and winner and winner ~= "draw" then
		local won = role == winner
		SfxController.Play(if won then "Victory" else "Defeat", { Group = "Ui" })
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if won and root and root:IsA("BasePart") then
			VfxController.Play("VictoryConfetti", root.Position + Vector3.new(0, 3, 0))
		end
		announce(imageKey, result or "RONDA TERMINADA", if won then "¡Bien jugado!" else "La próxima será.", 4)
	else
		SfxController.Play("RoundEnd", { Group = "Ui" })
		announce(imageKey, result or "RONDA TERMINADA", "", 3.5)
	end
end

local function onStatusChanged(newStatus: string, seconds: number, winner: string?)
	statusMax = math.max(seconds, 1)
	lastSecond = -1
	UiVfxController.Pop(status, 0.18)
	UiVfxController.Burst("RoundBanner", status, { Scale = 24 })
	SfxController.Play("UIRound", { Group = "Ui" })
	if newStatus == "ingame" then
		SfxController.Play("RoundStart", { Group = "Ui" })
		local role = ROLES[player:GetAttribute("Role") :: any]
		if role and player:GetAttribute("Status") == "game" then
			announce(role.Image, role.Title, role.Subtitle, 4)
		end
	elseif newStatus == "gameover" then
		onGameOver(winner)
	end
end

local function onSecond(currentStatus: string, seconds: number)
	if seconds == lastSecond then
		return
	end
	lastSecond = seconds
	if seconds <= 0 then
		return
	end
	if currentStatus == "intermission" and seconds <= 5 then
		SfxController.Play("CountdownBeep", { Group = "Ui" })
		UiVfxController.Burst("CountdownTick", timer, { Scale = 20 })
		UiVfxController.Pop(timeLabel, 0.25)
	elseif currentStatus == "ingame" and seconds <= 10 then
		SfxController.Play("UICountdown", { Group = "Ui" })
		UiVfxController.Burst("CountdownTick", timer, { Scale = 20 })
		UiVfxController.Pop(timeLabel, 0.25)
	end
end

remote.OnClientEvent:Connect(function(newStatus: string, seconds: number, winner: string?)
	gui.Enabled = true
	if newStatus ~= lastStatus then
		local first = lastStatus == ""
		lastStatus = newStatus
		if not first then
			onStatusChanged(newStatus, seconds, winner)
		else
			statusMax = math.max(seconds, 1)
		end
	end
	statusMax = math.max(statusMax, seconds)
	statusTitle.Text = if newStatus == "waiting" then waitingMessage() else TITLES[newStatus] or string.upper(newStatus)
	if newStatus == "gameover" and winner then
		statusTitle.Text = RESULTS[winner] or TITLES.gameover
	end

	timer.Visible = newStatus ~= "waiting"
	timeLabel.Text = string.format("%02d:%02d", math.floor(seconds / 60), seconds % 60)
	if timerFill and timerFill:IsA("GuiObject") then
		local ratio = math.clamp(seconds / statusMax, 0, 1)
		local goal = UDim2.new(fillSize.X.Scale * ratio, fillSize.X.Offset * ratio, fillSize.Y.Scale, fillSize.Y.Offset)
		TweenService:Create(timerFill, TweenInfo.new(0.25), { Size = goal }):Play()
		timerFill.Visible = ratio > 0.01
	end
	onSecond(newStatus, seconds)
end)

workspace:GetAttributeChangedSignal("MinPlayers"):Connect(function()
	if lastStatus == "waiting" then
		statusTitle.Text = waitingMessage()
	end
end)

announcement.Visible = false
-- Recibe el estado actual aunque entre a mitad de una ronda.
remote:FireServer()
