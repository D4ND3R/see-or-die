--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Modules = Shared:WaitForChild("Modules")

local AnimationModule = require(
	Modules:WaitForChild("ClickAnimationModule")
)

local Remotes = Shared:WaitForChild("Remotes")
local EventInstance = Remotes:WaitForChild("ChangeStateRemote")

assert(
	EventInstance:IsA("RemoteFunction"),
	"ChangeStateRemote no es un RemoteFunction"
)

local Event = EventInstance :: RemoteFunction

local player = Players.LocalPlayer
local PlayerGui = script.Parent
local Gui = PlayerGui:WaitForChild("GeneralGui")
local ButtonInstance = Gui:WaitForChild("StateButton")

assert(
	ButtonInstance:IsA("ImageButton"),
	"StateButton debe ser un ImageButton"
)

local Button = ButtonInstance :: ImageButton

local InverseImgage: {[string] : string} = {
	lobby = "rbxassetid://137975579704891",
	noplay = "rbxassetid://133477983465879"
}

local clickAnimation = AnimationModule.Start({
	object = Button,
	AnimationType = "boing",
	duration = 0.22,
	power = 0.1,
})

-- La imagen refleja el estado real del servidor (atributo "Status" del jugador),
-- también al entrar y al reaparecer.
local function syncImage()
	local status = player:GetAttribute("Status")
	if type(status) == "string" and InverseImgage[status] then
		Button.Image = InverseImgage[status]
	end
end

local busy = false

local function ChangeState()
	if busy then
		return
	end
	busy = true

	if clickAnimation then
		clickAnimation:Fire()
	end

	local ok, res = pcall(function()
		return Event:InvokeServer()
	end)
	busy = false

	if not ok or res == false then
		return
	end

	if type(res) == "string" and InverseImgage[res] then
		Button.Image = InverseImgage[res]
	end
end

Button.Activated:Connect(ChangeState)
player:GetAttributeChangedSignal("Status"):Connect(syncImage)
syncImage()
