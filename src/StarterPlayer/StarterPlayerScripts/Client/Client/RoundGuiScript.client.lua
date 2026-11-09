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
	    TeamTitle > Prefix         al empezar la ronda: tu equipo en grande ("SURVIVORS") y
	                               encima una frase pequeña ("YOU ARE ONE OF THE")
	    Announcement               para quien miraba desde el lobby, el ganador
	      Character · Title · Subtitle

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
local SfxController = require(Controllers:WaitForChild("SfxController"))
local UiVfxController = require(Controllers:WaitForChild("UiVfxController"))
local TransitionController = require(Controllers:WaitForChild("TransitionController"))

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
-- Texto grande con tu equipo al empezar la ronda (RoundGui > TeamTitle)
local teamTitle = gui:FindFirstChild("TeamTitle") :: TextLabel?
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

-- Nombre del equipo que te toca, en grande al empezar la ronda (TeamTitle)
local BLIND_COLOR = Color3.fromRGB(255, 90, 90)
local SURVIVOR_COLOR = Color3.fromRGB(110, 230, 140)

-- Devuelve: texto grande, color y la frase pequeña de encima (TeamTitle > Prefix)
local function teamText(mode: string?, role: string?, team: string?): (string?, Color3, string)
	local blind = role == "blind"
	if mode == "King" then
		if team == "King" then
			return "KING", Color3.fromRGB(255, 210, 74), "YOU ARE THE"
		end
		return "CHALLENGERS", SURVIVOR_COLOR, "YOU ARE ONE OF THE"
	elseif mode == "Tag" then
		if blind then
			return "IT", BLIND_COLOR, "YOU ARE"
		end
		return "RUNNERS", SURVIVOR_COLOR, "YOU ARE ONE OF THE"
	elseif mode == "PureBlindness" then
		return "FREE FOR ALL", Color3.fromRGB(255, 160, 70), "EVERYONE IS BLIND"
	elseif mode == "TeamBlindness" then
		if team == "Red" then
			return "RED TEAM", BLIND_COLOR, "YOU ARE ON THE"
		end
		return "BLUE TEAM", Color3.fromRGB(90, 160, 255), "YOU ARE ON THE"
	elseif mode == "Juggernaut" and blind then
		return "JUGGERNAUT", BLIND_COLOR, "YOU ARE THE"
	elseif mode == "Infection" and blind then
		return "INFECTED", BLIND_COLOR, "YOU ARE"
	end
	if blind then
		return "BLIND", BLIND_COLOR, "YOU ARE THE"
	elseif role == "survivor" then
		return "SURVIVORS", SURVIVOR_COLOR, "YOU ARE ONE OF THE"
	end
	return nil, SURVIVOR_COLOR, "YOU ARE"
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

local teamToken = 0
local function showTeam(text: string, color: Color3, prefixText: string)
	if not teamTitle then
		return
	end
	teamToken += 1
	local token = teamToken
	local label = teamTitle :: TextLabel
	-- Espera a que se quiten la pantalla de carga y la cortina "GO!" (si no, la entrada
	-- pasa por debajo y no se ve)
	local playerGui = player:FindFirstChildOfClass("PlayerGui")
	local loading = playerGui and playerGui:FindFirstChild("MatchLoadingGui")
	local deadline = os.clock() + 8
	while os.clock() < deadline
		and (TransitionController.IsCovered() or (loading and loading:IsA("ScreenGui") and loading.Enabled))
	do
		task.wait(0.05)
	end
	task.wait(0.25)
	if token ~= teamToken or workspace:GetAttribute("RoundStatus") ~= "ingame" then
		return
	end
	local prefix = label:FindFirstChild("Prefix")
	if prefix and prefix:IsA("TextLabel") then
		prefix.Text = prefixText
		prefix.TextTransparency = 0
		local prefixStroke = prefix:FindFirstChildOfClass("UIStroke")
		if prefixStroke then
			prefixStroke.Transparency = 0
		end
	end
	label.Text = text
	label.TextColor3 = Color3.new(1, 1, 1)
	label.TextTransparency = 0
	label.Rotation = 0
	-- Degradado: arriba casi blanco, abajo el color del equipo
	local gradient = label:FindFirstChildOfClass("UIGradient")
	if gradient then
		local h, sat, v = color:ToHSV()
		gradient.Color = ColorSequence.new(Color3.fromHSV(h, sat * 0.25, 1), Color3.fromHSV(h, math.min(1, sat * 1.1), v * 0.85))
	end
	local stroke = label:FindFirstChildOfClass("UIStroke")
	if stroke then
		stroke.Transparency = 0
	end
	local scale = label:FindFirstChildOfClass("UIScale")
	if not scale then
		scale = Instance.new("UIScale")
		scale.Parent = label
	end
	local uiScale = scale :: UIScale
	-- Escala de reposo (atributo BaseScale): TextScaled no pasa de 100 px de alto, así que
	-- el texto se hace más grande con el UIScale
	local base = label:GetAttribute("BaseScale")
	base = if type(base) == "number" then base else 1
	uiScale.Scale = base
	label.Visible = true
	-- Sin efectos: sale, se queda unos segundos y se desvanece
	task.spawn(function()
		task.wait(3)
		if token ~= teamToken then
			return
		end
		local fade = TweenInfo.new(0.5, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
		TweenService:Create(label, fade, { TextTransparency = 1 }):Play()
		if stroke then
			TweenService:Create(stroke, fade, { Transparency = 1 }):Play()
		end
		if prefix and prefix:IsA("TextLabel") then
			TweenService:Create(prefix, fade, { TextTransparency = 1 }):Play()
			local prefixStroke = prefix:FindFirstChildOfClass("UIStroke")
			if prefixStroke then
				TweenService:Create(prefixStroke, fade, { Transparency = 1 }):Play()
			end
		end
		task.wait(0.5)
		if token == teamToken then
			label.Visible = false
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
			local text, color, prefixText = teamText(info.Mode, player:GetAttribute("Role") :: any, player:GetAttribute("Team") :: any)
			if text then
				showTeam(text, color, prefixText)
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
	-- El texto del modo (RoundGui > Top > Mode) tapaba el centro de la pantalla toda la
	-- partida: ya no se enseña (el modo sale en la pantalla de carga y en los resultados)
	if modeLabel and modeLabel:IsA("TextLabel") then
		modeLabel.Visible = false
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
if teamTitle then
	teamTitle.Visible = false
end
-- Recibe el estado actual aunque entre a mitad de una ronda.
remote:FireServer()
