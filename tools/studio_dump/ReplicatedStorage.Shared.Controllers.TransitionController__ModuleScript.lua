--!strict
--[[
	TransitionController
	Tipo: ModuleScript (solo cliente)
	Ruta: ReplicatedStorage > Shared > Controllers > TransitionController

	Pantalla de transición: una cortina inclinada con rayas cruza la pantalla, tapa todo
	(con el logo y un texto) y después sigue de largo para destapar. Se usa al entrar en
	la partida, al volver al lobby, al morir y al salir con "Back to lobby".

	GUI en StarterGui > TransitionGui (editable en Studio):
	  Wipe (Frame inclinado: degradado, Stripes, EdgeA, EdgeB)
	  Content (CanvasGroup: Icon, Logo, Text, Sub)

	  TransitionController.Cover(options?)   tapa la pantalla; espera a que esté tapada
	      options: { Text, Sub, Hold }   Hold: s máximos tapada (por defecto 10, luego
	      se destapa sola para que nadie se quede con la pantalla tapada)
	  TransitionController.Reveal(delay?)   destapa (no hace nada si no está tapada)
	  TransitionController.IsCovered()
	  TransitionController.Flash(options?)  tapa, espera options.Hold (0.6 s) y destapa
]]

local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local GuiService = game:GetService("GuiService")

local SfxController = require(script.Parent:WaitForChild("SfxController"))

export type Options = {
	Text: string?,
	Sub: string?,
	Hold: number?,
}

local TransitionController = {}

local COVER_TIME = 0.45
local REVEAL_TIME = 0.5
local DEFAULT_HOLD = 10
local OFF_LEFT = -1.1
local CENTER = 0.5
local OFF_RIGHT = 2.1

local player = Players.LocalPlayer
local state = "idle" -- idle | covering | covered | revealing
local token = 0

local function getGui(): ScreenGui?
	local playerGui = player:FindFirstChildOfClass("PlayerGui")
	local gui = playerGui and (playerGui:FindFirstChild("TransitionGui") or playerGui:WaitForChild("TransitionGui", 5))
	return if gui and gui:IsA("ScreenGui") then gui else nil
end

local function parts(gui: ScreenGui): (GuiObject?, CanvasGroup?)
	local wipe = gui:FindFirstChild("Wipe")
	local content = gui:FindFirstChild("Content")
	return if wipe and wipe:IsA("GuiObject") then wipe else nil, if content and content:IsA("CanvasGroup") then content else nil
end

local function setText(content: CanvasGroup?, options: Options?)
	if not content then
		return
	end
	local opts: Options = options or {}
	local text = content:FindFirstChild("Text")
	if text and text:IsA("TextLabel") then
		text.Text = opts.Text or ""
		text.Visible = (opts.Text or "") ~= ""
	end
	local sub = content:FindFirstChild("Sub")
	if sub and sub:IsA("TextLabel") then
		sub.Text = opts.Sub or ""
		sub.Visible = (opts.Sub or "") ~= ""
	end
end

local function wipeTo(wipe: GuiObject, x: number, duration: number, direction: Enum.EasingDirection): Tween
	local goal = UDim2.new(x, 0, wipe.Position.Y.Scale, wipe.Position.Y.Offset)
	local tween = TweenService:Create(wipe, TweenInfo.new(duration, Enum.EasingStyle.Quart, direction), { Position = goal })
	tween:Play()
	return tween
end

function TransitionController.IsCovered(): boolean
	return state == "covered" or state == "covering"
end

function TransitionController.Reveal(delay: number?)
	if state == "idle" or state == "revealing" then
		return
	end
	token += 1
	local myToken = token
	task.spawn(function()
		if delay and delay > 0 then
			task.wait(delay)
		end
		-- Si aún está tapando, se espera a que termine para no cortar la cortina a medias
		while state == "covering" and token == myToken do
			task.wait()
		end
		if token ~= myToken or state ~= "covered" then
			return
		end
		local gui = getGui()
		if not gui then
			state = "idle"
			return
		end
		local wipe, content = parts(gui)
		state = "revealing"
		SfxController.Play("TransitionOut", { Group = "Ui", Pitch = 1.15 })
		if content then
			TweenService:Create(content, TweenInfo.new(0.15), { GroupTransparency = 1 }):Play()
		end
		if wipe then
			if GuiService.ReducedMotionEnabled then
				wipe.Position = UDim2.new(OFF_RIGHT, 0, wipe.Position.Y.Scale, wipe.Position.Y.Offset)
			else
				local tween = wipeTo(wipe, OFF_RIGHT, REVEAL_TIME, Enum.EasingDirection.In)
				tween.Completed:Wait()
			end
		end
		if token == myToken then
			state = "idle"
			gui.Enabled = false
		end
	end)
end

function TransitionController.Cover(options: Options?)
	local gui = getGui()
	if not gui then
		return
	end
	local wipe, content = parts(gui)
	setText(content, options)
	local hold = (options and options.Hold) or DEFAULT_HOLD
	token += 1
	local myToken = token
	-- Red de seguridad: nunca se queda tapada para siempre
	task.delay(hold + COVER_TIME, function()
		if token == myToken and TransitionController.IsCovered() then
			TransitionController.Reveal()
		end
	end)
	if state == "covered" then
		return
	end
	if state == "covering" then
		while state == "covering" and token == myToken do
			task.wait()
		end
		return
	end
	state = "covering"
	gui.Enabled = true
	SfxController.Play("TransitionIn", { Group = "Ui" })
	if content then
		content.GroupTransparency = 1
	end
	if wipe then
		wipe.Position = UDim2.new(OFF_LEFT, 0, wipe.Position.Y.Scale, wipe.Position.Y.Offset)
		if GuiService.ReducedMotionEnabled then
			wipe.Position = UDim2.new(CENTER, 0, wipe.Position.Y.Scale, wipe.Position.Y.Offset)
		else
			local tween = wipeTo(wipe, CENTER, COVER_TIME, Enum.EasingDirection.Out)
			tween.Completed:Wait()
		end
	end
	if state == "covering" then
		state = "covered"
	end
	if content and state == "covered" then
		TweenService:Create(content, TweenInfo.new(0.2), { GroupTransparency = 0 }):Play()
		local icon = content:FindFirstChild("Icon")
		if icon and icon:IsA("GuiObject") then
			local scale = icon:FindFirstChildOfClass("UIScale")
			if scale then
				scale.Scale = 0.3
				TweenService:Create(scale, TweenInfo.new(0.4, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
			end
		end
	end
end

function TransitionController.Flash(options: Options?)
	TransitionController.Cover(options)
	TransitionController.Reveal((options and options.Hold) or 0.6)
end

return TransitionController
