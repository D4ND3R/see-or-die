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
	      Status > Timer > TimeLabel  tiempo restante (debajo del estado)
	        Clock > Face · Sector (Left/Right > Disc) · Ticks · HandPivot > Hand · Cap
	        La manecilla da una vuelta entera en lo que dura la fase (workspace
	        PhaseDuration / PhaseEndsAt, del servidor): al completarla, la fase termina.
	        El sector de color es el tiempo que queda (verde → amarillo → rojo).
	    Announcement               al empezar la ronda (tu papel en el modo) y, para quien
	      Character · Title · Subtitle   miraba desde el lobby, el ganador

	Quien jugaba o miraba ve el final con la cinemática (CutsceneClient).
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SettingsFolder = game:GetService("ReplicatedStorage"):WaitForChild("Settings")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Modules = Shared:WaitForChild("Modules")
local Controllers = Shared:WaitForChild("Controllers")
local AssetIds = require(Modules:WaitForChild("AssetIds"))
local ModesConfig = require(SettingsFolder:WaitForChild("ModesConfig"))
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
-- El tiempo va debajo del estado (hijo de Status); en versiones viejas, en Top
local timer = (top:FindFirstChild("Timer") or status:WaitForChild("Timer")) :: GuiObject
local timerFill = timer:FindFirstChild("Fill")
local timeLabel = timer:WaitForChild("TimeLabel") :: TextLabel
local announcement = gui:WaitForChild("Announcement") :: GuiObject
local announcementCharacter = announcement:FindFirstChild("Character")
local announcementTitle = announcement:FindFirstChild("Title")
local announcementSubtitle = announcement:FindFirstChild("Subtitle")
local fillSize = if timerFill and timerFill:IsA("GuiObject") then timerFill.Size else UDim2.fromScale(1, 1)
local clock = timer:FindFirstChild("Clock", true)

local remote = Shared:WaitForChild("Remotes"):WaitForChild("RoundGuiRemote")
assert(remote:IsA("RemoteEvent"), "RoundGuiRemote debe ser un RemoteEvent")

local TITLES: { [string]: string } = {
	waiting = "WAITING FOR PLAYERS",
	intermission = "INTERMISSION",
	mapvote = "VOTE FOR THE MAP",
	modevote = "VOTE FOR THE MODE",
	loading = "LOADING THE MAP",
	ingame = "ROUND IN PROGRESS",
	gameover = "ROUND OVER",
}

type RoleText = { Image: string?, Title: string, Subtitle: string }

-- Qué le toca a cada uno según el modo, su rol y su equipo
local function roleText(mode: string?, role: string?, team: string?): RoleText?
	if mode == "King" then
		if team == "King" then
			return { Image = "CharacterBlind", Title = "YOU'RE THE KING!", Subtitle = "You're blind: don't get hit or they'll steal your crown." }
		end
		return { Image = "CharacterSurvivor", Title = "STEAL THE CROWN!", Subtitle = "No weapons: click to catch the blind king and become the king." }
	elseif mode == "Tag" then
		if role == "blind" then
			return { Image = "CharacterBlind", Title = "YOU'RE IT!", Subtitle = "Click to catch someone and pass it on. Whoever is it at the end loses." }
		end
		return { Image = "CharacterSurvivor", Title = "DON'T GET TAGGED!", Subtitle = "The Blind is it: if they catch you, you're it." }
	elseif mode == "PureBlindness" then
		return { Image = "CharacterBlind", Title = "EVERYONE'S BLIND!", Subtitle = "Free for all. Last one standing wins." }
	elseif mode == "TeamBlindness" then
		local red = team == "Red"
		return {
			Image = "CharacterBlind",
			Title = if red then "RED TEAM!" else "BLUE TEAM!",
			Subtitle = "Everyone is blind. You see your teammates in green: take out the other team.",
		}
	elseif mode == "Juggernaut" then
		if role == "blind" then
			return { Image = "CharacterBlind", Title = "YOU'RE THE JUGGERNAUT!", Subtitle = "Tons of health and brutal abilities (Q, R, T). Leave no one standing!" }
		end
		return { Image = "CharacterSurvivor", Title = "TAKE DOWN THE JUGGERNAUT!", Subtitle = "You have your weapon: defeat the Blind together." }
	elseif mode == "Infection" then
		if role == "blind" then
			return { Image = "CharacterBlind", Title = "YOU'RE THE BLIND!", Subtitle = "Anyone who falls joins your team of Blind." }
		end
		return { Image = "CharacterSurvivor", Title = "DON'T GET INFECTED!", Subtitle = "If the Blind eliminates you, you become Blind." }
	end
	if role == "blind" then
		return { Image = "CharacterBlind", Title = "YOU'RE THE BLIND!", Subtitle = "You can't see anything: follow the sounds, footprints and your echo." }
	elseif role == "survivor" then
		return { Image = "CharacterSurvivor", Title = "YOU'RE A SURVIVOR!", Subtitle = "Hide from the Blind. Watch your NOISE meter: the Blind hears you. You whistle every 30 s!" }
	end
	return nil
end

local lastStatus = ""
local statusMax = 1
local lastSecond = -1
local hideToken = 0

local function waitingMessage(): string
	local minimum = workspace:GetAttribute("MinPlayers")
	local ready = workspace:GetAttribute("EligiblePlayers")
	if type(minimum) == "number" and type(ready) == "number" then
		-- Solo cuentan quienes ya están jugando en el lobby (no en el menú ni en el tutorial)
		return ("WAITING FOR PLAYERS (%d/%d)"):format(math.min(ready, minimum), minimum)
	elseif type(minimum) == "number" then
		return ("WAITING FOR PLAYERS (MIN. %d)"):format(minimum)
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
			announce(nil, info.Winner or "ROUND OVER", info.Subtitle or "", 3.5)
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
	if (currentStatus == "intermission" or currentStatus == "mapvote" or currentStatus == "modevote") and seconds <= 5 then
		SfxController.Play("CountdownBeep", { Group = "Ui" })
		UiVfxController.Pop(timeLabel, 0.25)
		if clock and clock:IsA("GuiObject") then
			UiVfxController.Pop(clock, 0.12)
		end
	elseif currentStatus == "ingame" and seconds <= 10 then
		SfxController.Play("UICountdown", { Group = "Ui" })
		UiVfxController.Pop(timeLabel, 0.25)
		if clock and clock:IsA("GuiObject") then
			UiVfxController.Pop(clock, 0.12)
		end
	end
end

remote.OnClientEvent:Connect(function(newStatus: string, seconds: number, info: any)
	local details: { [string]: any } = if type(info) == "table" then info else {}
	-- (No se fuerza gui.Enabled: lo apagan la cinemática y el menú principal y lo
	-- devuelven ellos; forzarlo aquí lo enseñaba encima de la cinemática)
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
	-- Quien no juega no vota: en las votaciones ve que no está jugando
	if player:GetAttribute("Status") == "noplay" and (newStatus == "intermission" or newStatus == "mapvote" or newStatus == "modevote") then
		statusTitle.Text = "YOU'RE NOT PLAYING"
	end
	if newStatus == "gameover" and details.Winner then
		statusTitle.Text = details.Winner
	end
	if modeLabel and modeLabel:IsA("TextLabel") then
		local modeInfo = ModesConfig.Get(details.Mode)
		modeLabel.Visible = modeInfo ~= nil
		if modeInfo then
			modeLabel.Text = "MODE: " .. modeInfo.Short
			modeLabel.TextColor3 = modeInfo.Color
		end
	end

	timer.Visible = newStatus ~= "waiting"
	timeLabel.Text = string.format("%02d:%02d", math.floor(seconds / 60), seconds % 60)
	-- Con el reloj, la barra vieja se queda oculta
	if timerFill and timerFill:IsA("GuiObject") and not clock then
		local ratio = math.clamp(seconds / statusMax, 0, 1)
		local goal = UDim2.new(fillSize.X.Scale * ratio, fillSize.X.Offset * ratio, fillSize.Y.Scale, fillSize.Y.Offset)
		TweenService:Create(timerFill, TweenInfo.new(0.25), { Size = goal }):Play()
		timerFill.Visible = ratio > 0.01
	end
	onSecond(newStatus, seconds)
end)

for _, attribute in { "MinPlayers", "EligiblePlayers" } do
	workspace:GetAttributeChangedSignal(attribute):Connect(function()
		if lastStatus == "waiting" then
			statusTitle.Text = waitingMessage()
		end
	end)
end

--------------------------------------------------------------------------------
-- Reloj: la manecilla da una vuelta entera en lo que dura la fase
--------------------------------------------------------------------------------
local GREEN = Color3.fromRGB(110, 220, 140)
local YELLOW = Color3.fromRGB(255, 206, 64)
local RED = Color3.fromRGB(255, 90, 80)

local function part(name: string): Instance?
	return if clock then clock:FindFirstChild(name, true) else nil
end
local handPivot = part("HandPivot")
local sector = part("Sector")
local leftHalf = sector and sector:FindFirstChild("Left")
local rightHalf = sector and sector:FindFirstChild("Right")
local leftDisc = leftHalf and leftHalf:FindFirstChild("Disc")
local rightDisc = rightHalf and rightHalf:FindFirstChild("Disc")

local function remainingColor(fraction: number): Color3
	if fraction > 0.5 then
		return YELLOW:Lerp(GREEN, (fraction - 0.5) / 0.5)
	end
	if fraction > 0.25 then
		return RED:Lerp(YELLOW, (fraction - 0.25) / 0.25)
	end
	return RED
end

-- Sector del tiempo que queda: desde la manecilla (angle, grados desde las 12 en el
-- sentido del reloj) hasta las 12. Cada mitad es un disco con un degradado de corte duro
-- que se gira (los marcos no se giran, así el recorte de cada mitad funciona).
local function setSector(angle: number, color: Color3)
	for _, disc in { leftDisc, rightDisc } do
		if disc and disc:IsA("GuiObject") then
			disc.BackgroundColor3 = color
		end
	end
	local rightCut = rightDisc and rightDisc:FindFirstChildOfClass("UIGradient")
	local leftCut = leftDisc and leftDisc:FindFirstChildOfClass("UIGradient")
	if rightCut then
		rightCut.Rotation = math.min(angle, 180)
	end
	if leftCut then
		leftCut.Rotation = if angle < 180 then 180 else angle
	end
end

RunService.RenderStepped:Connect(function()
	if not clock or not timer.Visible or not gui.Enabled then
		return
	end
	local duration = workspace:GetAttribute("PhaseDuration")
	local endsAt = workspace:GetAttribute("PhaseEndsAt")
	local fraction = 1
	if type(duration) == "number" and duration > 0 and type(endsAt) == "number" then
		fraction = math.clamp((endsAt - workspace:GetServerTimeNow()) / duration, 0, 1)
	end
	local angle = 360 * (1 - fraction)
	if handPivot and handPivot:IsA("GuiObject") then
		handPivot.Rotation = angle
	end
	setSector(angle, remainingColor(fraction))
end)

announcement.Visible = false
-- Recibe el estado actual aunque entre a mitad de una ronda.
remote:FireServer()
