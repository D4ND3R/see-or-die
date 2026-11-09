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
	      Mode                    modo de juego de la ronda (texto pequeño)
	      Timer > Fill, TimeLabel  tiempo restante; Fill se encoge con el tiempo
	    Announcement               al empezar la ronda (tu papel en el modo) y, para quien
	      Character · Title · Subtitle   miraba desde el lobby, el ganador

	Quien jugaba o miraba ve el final con la cinemática (CutsceneClient).
]]

local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Modules = Shared:WaitForChild("Modules")
local Controllers = Shared:WaitForChild("Controllers")
local AssetIds = require(Modules:WaitForChild("AssetIds"))
local ModesConfig = require(Modules:WaitForChild("ModesConfig"))
local SfxController = require(Controllers:WaitForChild("SfxController"))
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
local modeLabel = top:FindFirstChild("Mode")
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
	intermission = "VOTA EL MAPA",
	modevote = "VOTA EL MODO",
	ingame = "EN RONDA",
	gameover = "RONDA TERMINADA",
}

type RoleText = { Image: string?, Title: string, Subtitle: string }

-- Qué le toca a cada uno según el modo, su rol y su equipo
local function roleText(mode: string?, role: string?, team: string?): RoleText?
	if mode == "King" then
		if team == "King" then
			return { Image = "CharacterBlind", Title = "¡ERES EL REY!", Subtitle = "Eres ciego: que no te golpeen o te robarán la corona." }
		end
		return { Image = "CharacterSurvivor", Title = "¡ROBA LA CORONA!", Subtitle = "Nadie hace daño: golpea al rey ciego para ser tú el rey." }
	elseif mode == "Tag" then
		if role == "blind" then
			return { Image = "CharacterBlind", Title = "¡LA LLEVAS!", Subtitle = "Golpea a alguien para pasársela. Quien la lleve al final pierde." }
		end
		return { Image = "CharacterSurvivor", Title = "¡QUE NO TE PILLEN!", Subtitle = "El ciego la lleva: si te golpea, pasas a ser tú." }
	elseif mode == "PureBlindness" then
		return { Image = "CharacterBlind", Title = "¡TODOS CIEGOS!", Subtitle = "Todos contra todos. Gana el último en pie." }
	elseif mode == "TeamBlindness" then
		local red = team == "Red"
		return {
			Image = "CharacterBlind",
			Title = if red then "¡EQUIPO ROJO!" else "¡EQUIPO AZUL!",
			Subtitle = "Todos sois ciegos. Ves a tus compañeros en verde: acabad con el otro equipo.",
		}
	elseif mode == "Juggernaut" then
		if role == "blind" then
			return { Image = "CharacterBlind", Title = "¡ERES EL JUGGERNAUT!", Subtitle = "Mucha vida y habilidades brutales (Q, R, T). ¡Que no quede nadie!" }
		end
		return { Image = "CharacterSurvivor", Title = "¡A POR EL JUGGERNAUT!", Subtitle = "Tienes tu arma: derrotad juntos al ciego." }
	elseif mode == "Infection" then
		if role == "blind" then
			return { Image = "CharacterBlind", Title = "¡ERES EL CIEGO!", Subtitle = "Quien caiga se une a tu equipo de ciegos." }
		end
		return { Image = "CharacterSurvivor", Title = "¡QUE NO TE INFECTEN!", Subtitle = "Si el ciego te elimina, te conviertes en ciego." }
	end
	if role == "blind" then
		return { Image = "CharacterBlind", Title = "¡ERES EL CIEGO!", Subtitle = "No ves nada: guíate por los sonidos, las huellas y tu eco." }
	elseif role == "survivor" then
		return { Image = "CharacterSurvivor", Title = "¡ERES SUPERVIVIENTE!", Subtitle = "Escóndete del ciego. Cada 10 s silbarás aunque no quieras: ¡muévete!" }
	end
	return nil
end

local lastStatus = ""
local statusMax = 1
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

local function onStatusChanged(newStatus: string, seconds: number, info: { [string]: any })
	statusMax = math.max(seconds, 1)
	lastSecond = -1
	UiVfxController.Pop(status, 0.18)
	UiVfxController.Burst("RoundBanner", status, { Scale = 24 })
	SfxController.Play("UIRound", { Group = "Ui" })
	if newStatus == "ingame" then
		SfxController.Play("RoundStart", { Group = "Ui" })
		-- Espera un instante a que lleguen el rol y el equipo
		task.delay(0.4, function()
			if player:GetAttribute("Status") ~= "game" then
				return
			end
			local text = roleText(info.Mode, player:GetAttribute("Role") :: any, player:GetAttribute("Team") :: any)
			if text then
				local modeInfo = ModesConfig.Get(info.Mode)
				local subtitle = if modeInfo then ("%s · %s"):format(modeInfo.Name, text.Subtitle) else text.Subtitle
				announce(text.Image, text.Title, subtitle, 4.5)
			end
		end)
	elseif newStatus == "gameover" then
		local playerStatus = player:GetAttribute("Status")
		-- Los que jugaban o miraban ven la cinemática; el resto, un anuncio
		if playerStatus ~= "game" and playerStatus ~= "spectator" then
			SfxController.Play("RoundEnd", { Group = "Ui" })
			announce(nil, info.Winner or "RONDA TERMINADA", info.Subtitle or "", 3.5)
		end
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
	if (currentStatus == "intermission" or currentStatus == "modevote") and seconds <= 5 then
		SfxController.Play("CountdownBeep", { Group = "Ui" })
		UiVfxController.Burst("CountdownTick", timer, { Scale = 20 })
		UiVfxController.Pop(timeLabel, 0.25)
	elseif currentStatus == "ingame" and seconds <= 10 then
		SfxController.Play("UICountdown", { Group = "Ui" })
		UiVfxController.Burst("CountdownTick", timer, { Scale = 20 })
		UiVfxController.Pop(timeLabel, 0.25)
	end
end

remote.OnClientEvent:Connect(function(newStatus: string, seconds: number, info: any)
	local details: { [string]: any } = if type(info) == "table" then info else {}
	gui.Enabled = true
	if newStatus ~= lastStatus then
		local first = lastStatus == ""
		lastStatus = newStatus
		if not first then
			onStatusChanged(newStatus, seconds, details)
		else
			statusMax = math.max(seconds, 1)
		end
	end
	statusMax = math.max(statusMax, seconds)
	statusTitle.Text = if newStatus == "waiting" then waitingMessage() else TITLES[newStatus] or string.upper(newStatus)
	if newStatus == "gameover" and details.Winner then
		statusTitle.Text = details.Winner
	end
	if modeLabel and modeLabel:IsA("TextLabel") then
		local modeInfo = ModesConfig.Get(details.Mode)
		modeLabel.Visible = modeInfo ~= nil
		if modeInfo then
			modeLabel.Text = "MODO: " .. modeInfo.Short
			modeLabel.TextColor3 = modeInfo.Color
		end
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
