--!strict
--[[
	CutsceneClient
	Tipo: LocalScript
	Ruta: StarterPlayer > StarterPlayerScripts > Client > CutsceneClient

	Fin de ronda para los que jugaban o miraban (RoundRemote "Cutscene" y "Summary"):
	  1. Transición (una cortina cruza la pantalla).
	  2. Cinemática: la cámara recorre el escenario de los ganadores (Workspace >
	     WinnerStage: CameraStart → CameraEnd) con franjas de cine, el título del
	     resultado y los nombres. Suena la fanfarria.
	  3. Transición y tabla de resultados: tu rol, tiempo vivo, eliminaciones, monedas
	     recogidas, premios y total ganado.

	GUI en StarterGui > ResultsGui (editable en Studio):
	  Transition · Letterbox (Top, Bottom, Title, Subtitle, Names)
	  Summary (Result, Mode, Stats, Rewards, Total > Amount/Multiplier, Continue > Label)
	  Templates > StatRow (Icon, Label, Value) · RewardRow (Label, Value)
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
local VfxController = require(Controllers:WaitForChild("VfxController"))
local UiVfxController = require(Controllers:WaitForChild("UiVfxController"))
local MusicController = require(Controllers:WaitForChild("MusicController"))
local RoundRemote = Shared:WaitForChild("Remotes"):WaitForChild("RoundRemote") :: RemoteEvent

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local gui = playerGui:WaitForChild("ResultsGui", 30) :: ScreenGui?
if not gui then
	warn("[CutsceneClient] Falta StarterGui > ResultsGui.")
	return
end

local transition = gui:WaitForChild("Transition") :: GuiObject
local letterbox = gui:WaitForChild("Letterbox") :: GuiObject
local summary = gui:WaitForChild("Summary") :: GuiObject
local templates = gui:WaitForChild("Templates")
local HIDE_DURING = { "HudGui", "MenuGui", "RoundGui", "PlayerListGui", "SoundIndicatorGui", "CustomMovementCrosshair", "InventoryGui", "ArmoryGui", "EmotesGui", "ShopGui" }
local RESULT_TEXT = { win = "¡VICTORIA!", lose = "DERROTA", draw = "EMPATE" }
local RESULT_COLOR = {
	win = Color3.fromRGB(255, 214, 64),
	lose = Color3.fromRGB(255, 110, 110),
	draw = Color3.fromRGB(200, 200, 215),
}

transition.Visible = false
letterbox.Visible = false
summary.Visible = false
for _, template in templates:GetChildren() do
	if template:IsA("GuiObject") then
		template.Visible = false
	end
end

local cameraController: any = nil
task.spawn(function()
	local playerScripts = player:WaitForChild("PlayerScripts")
	local controller = playerScripts:WaitForChild("CustomMovementController", 30)
	local movementModules = controller and controller:WaitForChild("Modules", 10)
	local module = movementModules and movementModules:WaitForChild("CameraController", 10)
	if module and module:IsA("ModuleScript") then
		cameraController = require(module) :: any
	end
end)

local pendingSummary: { [string]: any }? = nil
local playing = false
local hidden: { [ScreenGui]: boolean } = {}

local function text(parent: Instance?, name: string): TextLabel?
	local found = parent and parent:FindFirstChild(name, true)
	return if found and found:IsA("TextLabel") then found else nil
end

local function hideHud(hide: boolean)
	if hide then
		for _, name in HIDE_DURING do
			local screen = playerGui:FindFirstChild(name)
			if screen and screen:IsA("ScreenGui") and screen.Enabled then
				hidden[screen] = true
				screen.Enabled = false
			end
		end
	else
		for screen in hidden do
			screen.Enabled = true
		end
		table.clear(hidden)
	end
end

-- Cortina que cruza la pantalla; onCovered se llama cuando la tapa entera
local function wipe(onCovered: () -> ())
	transition.Visible = true
	transition.Position = UDim2.fromScale(-1.1, 0)
	local cover = TweenService:Create(transition, TweenInfo.new(0.45, Enum.EasingStyle.Quad, Enum.EasingDirection.InOut), { Position = UDim2.fromScale(0, 0) })
	cover:Play()
	cover.Completed:Wait()
	onCovered()
	task.wait(0.15)
	local reveal = TweenService:Create(transition, TweenInfo.new(0.45, Enum.EasingStyle.Quad, Enum.EasingDirection.InOut), { Position = UDim2.fromScale(1.1, 0) })
	reveal:Play()
	reveal.Completed:Wait()
	transition.Visible = false
end

local function stageCameraPoints(): (CFrame?, CFrame?, Vector3?)
	local stage = workspace:FindFirstChild("WinnerStage")
	if not stage or not stage:IsA("Model") then
		return nil, nil, nil
	end
	local start = stage:FindFirstChild("CameraStart")
	local finish = stage:FindFirstChild("CameraEnd")
	local pads = stage:FindFirstChild("Pads")
	local focus = stage:GetPivot().Position
	if pads then
		local pad = pads:FindFirstChild("Pad1")
		if pad and pad:IsA("BasePart") then
			focus = pad.Position + Vector3.new(0, 4, 0)
		end
	end
	local startCFrame = if start and start:IsA("BasePart") then start.CFrame else CFrame.lookAt(focus + Vector3.new(0, 6, -26), focus)
	local endCFrame = if finish and finish:IsA("BasePart") then finish.CFrame else CFrame.lookAt(focus + Vector3.new(0, 4, -16), focus)
	return startCFrame, endCFrame, focus
end

local function setLetterbox(payload: { [string]: any })
	local title = text(letterbox, "Title")
	if title then
		title.Text = payload.Title or ""
		title.TextColor3 = if typeof(payload.Color) == "Color3" then payload.Color else Color3.new(1, 1, 1)
	end
	local subtitle = text(letterbox, "Subtitle")
	if subtitle then
		subtitle.Text = payload.Subtitle or ""
	end
	local names = text(letterbox, "Names")
	if names then
		local list = payload.Names or {}
		names.Text = if #list > 0 then table.concat(list, "  ·  ") else ""
	end
end

local function clearList(container: Instance?)
	if not container then
		return
	end
	for _, child in container:GetChildren() do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end
end

local function addRow(container: Instance?, templateName: string, order: number, label: string, value: string, iconKey: string?)
	local template = templates:FindFirstChild(templateName)
	if not container or not template or not template:IsA("GuiObject") then
		return
	end
	local row = template:Clone()
	row.Visible = true
	row.LayoutOrder = order
	local labelText = text(row, "Label")
	if labelText then
		labelText.Text = label
	end
	local valueText = text(row, "Value")
	if valueText then
		valueText.Text = value
	end
	local icon = row:FindFirstChild("Icon")
	if icon and icon:IsA("ImageLabel") then
		icon.Image = if iconKey then AssetIds.Images[iconKey] or "" else ""
		icon.Visible = iconKey ~= nil
	end
	row.Parent = container
end

local function formatTime(seconds: number): string
	return ("%d:%02d"):format(seconds // 60, seconds % 60)
end

local function showSummary(data: { [string]: any })
	local result = text(summary, "Result")
	if result then
		result.Text = RESULT_TEXT[data.Result] or "RONDA TERMINADA"
		result.TextColor3 = RESULT_COLOR[data.Result] or Color3.new(1, 1, 1)
	end
	local mode = text(summary, "Mode")
	if mode then
		local info = ModesConfig.Get(data.Mode)
		mode.Text = ("%s · %s"):format(if info then info.Name else "", data.Role or "")
	end
	local stats = summary:FindFirstChild("Stats")
	clearList(stats)
	addRow(stats, "StatRow", 1, "Rol", data.Role or "-", "IconPlayer")
	addRow(stats, "StatRow", 2, "Tiempo vivo", formatTime(data.TimeAlive or 0), "IconTimer")
	addRow(stats, "StatRow", 3, "Eliminaciones", tostring(data.Kills or 0), "IconSkull")
	addRow(stats, "StatRow", 4, "Monedas recogidas", tostring(data.CoinsCollected or 0), "IconCoin")
	local rewards = summary:FindFirstChild("Rewards")
	clearList(rewards)
	for index, reward in data.Rewards or {} do
		addRow(rewards, "RewardRow", index, reward.Label, ("+%d"):format(reward.Amount), nil)
	end
	local total = summary:FindFirstChild("Total")
	local amount = text(total, "Amount")
	if amount then
		amount.Text = ("+%d"):format(data.Total or 0)
	end
	local multiplier = text(total, "Multiplier")
	if multiplier then
		local value = data.Multiplier or 1
		multiplier.Visible = value > 1.001
		multiplier.Text = ("x%s"):format((string.format("%.1f", value):gsub("%.0$", "")))
	end
	UiVfxController.OpenPanel(summary)
	if data.Result == "win" then
		UiVfxController.Burst("RewardReveal", summary, { Scale = 40 })
	end
	if total and total:IsA("GuiObject") then
		task.delay(0.4, function()
			UiVfxController.Burst("CoinGain", total, { Scale = 28 })
			SfxController.Play("CoinPickup", { Group = "Ui" })
		end)
	end
end

local function playCutscene(payload: { [string]: any })
	if playing then
		return
	end
	playing = true
	local duration = math.max(payload.Duration or 7, 2)
	local camera = workspace.CurrentCamera
	local startCFrame, endCFrame, focus = stageCameraPoints()
	wipe(function()
		hideHud(true)
		if camera and startCFrame then
			if cameraController then
				cameraController.Suspend("WinnerCutscene", true)
			end
			camera.CameraType = Enum.CameraType.Scriptable
			camera.CFrame = startCFrame
		end
		setLetterbox(payload)
		letterbox.Visible = true
	end)
	MusicController.PlaySting()
	SfxController.Play(if payload.Won then "Victory" elseif payload.Draw then "RoundEnd" else "Defeat", { Group = "Ui" })
	if focus then
		VfxController.Play("VictoryConfetti", focus + Vector3.new(0, 6, 0))
	end
	UiVfxController.Burst("RoundBanner", letterbox, { Scale = 40 })
	if camera and endCFrame then
		TweenService:Create(camera, TweenInfo.new(duration, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut), { CFrame = endCFrame }):Play()
	end
	task.wait(duration)
	wipe(function()
		letterbox.Visible = false
		if cameraController then
			cameraController.Suspend("WinnerCutscene", false)
		end
		hideHud(false)
		local data = pendingSummary
		if data then
			showSummary(data)
		end
	end)
	playing = false
end

RoundRemote.OnClientEvent:Connect(function(kind: string, payload: any)
	if kind == "Cutscene" and type(payload) == "table" then
		task.spawn(playCutscene, payload)
	elseif kind == "Summary" and type(payload) == "table" then
		pendingSummary = payload
	end
end)

local continueButton = summary:FindFirstChild("Continue", true)
if continueButton and continueButton:IsA("GuiButton") then
	UiVfxController.BindButton(continueButton)
	continueButton.Activated:Connect(function()
		UiVfxController.ClosePanel(summary)
		pendingSummary = nil
	end)
end

-- La tabla se cierra sola al empezar otra votación o ronda
workspace:GetAttributeChangedSignal("RoundStatus"):Connect(function()
	local status = workspace:GetAttribute("RoundStatus")
	if (status == "modevote" or status == "ingame") and summary.Visible then
		UiVfxController.ClosePanel(summary)
		pendingSummary = nil
	end
end)
