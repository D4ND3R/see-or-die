--!strict
--[[
	AdminAbuseClient
	Tipo: LocalScript
	Ruta: StarterPlayer > StarterPlayerScripts > Client > AdminAbuseClient

	Banner del ADMIN ABUSE (comandos adminabuse y globaladminabuse): mientras dura, arriba
	sale el título y la cuenta atrás. El servidor pone en workspace los atributos
	AdminAbuseEndsAt (hora del servidor, GetServerTimeNow) y AdminAbuseTitle.

	GUI editable: StarterGui > AdminAbuseGui > Banner > Title · Timer
]]

local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")

local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")
local gui = playerGui:WaitForChild("AdminAbuseGui", 30)
if not gui then
	warn("[AdminAbuseClient] Falta StarterGui > AdminAbuseGui.")
	return
end

local banner = gui:WaitForChild("Banner") :: GuiObject
local title = banner:WaitForChild("Title") :: TextLabel
local timer = banner:WaitForChild("Timer") :: TextLabel

local baseSize = banner.Size
banner.Visible = false
local token = 0

local function format(seconds: number): string
	seconds = math.max(0, math.floor(seconds))
	return ("%d:%02d"):format(seconds // 60, seconds % 60)
end

local function refresh()
	token += 1
	local myToken = token
	local endsAt = workspace:GetAttribute("AdminAbuseEndsAt")
	if type(endsAt) ~= "number" then
		banner.Visible = false
		return
	end
	local text = workspace:GetAttribute("AdminAbuseTitle")
	title.Text = if type(text) == "string" then text else "ADMIN ABUSE"
	banner.Visible = true
	-- Late un poco para llamar la atención
	task.spawn(function()
		local hue = 0
		while myToken == token do
			local left = endsAt - workspace:GetServerTimeNow()
			if left <= 0 then
				banner.Visible = false
				break
			end
			timer.Text = format(left)
			hue = (hue + 0.02) % 1
			title.TextColor3 = Color3.fromHSV(hue, 0.6, 1)
			task.wait(0.1)
		end
	end)
	banner.Size = UDim2.fromScale(baseSize.X.Scale * 0.8, baseSize.Y.Scale * 0.8)
	TweenService:Create(banner, TweenInfo.new(0.35, Enum.EasingStyle.Back), { Size = baseSize }):Play()
end

workspace:GetAttributeChangedSignal("AdminAbuseEndsAt"):Connect(refresh)
refresh()
