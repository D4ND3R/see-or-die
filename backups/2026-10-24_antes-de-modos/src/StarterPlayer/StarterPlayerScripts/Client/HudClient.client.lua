--!strict
--[[
	HudClient
	Tipo: LocalScript
	Ruta: StarterPlayer > StarterPlayerScripts > Client > HudClient

	  · Barra de vida propia (StarterGui > HudGui > HealthBar: Fill, Frame, Label) en lugar
	    de la de Roblox. Con poca vida avisa con un efecto y un sonido.
	  · Botones de música y sonido (StarterGui > MenuGui > Menu > MusicButton/SoundButton,
	    cada uno con un Icon). Se guardan con el jugador (LoadoutService, "Setting").
]]

local Players = game:GetService("Players")
local StarterGui = game:GetService("StarterGui")
local TweenService = game:GetService("TweenService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Modules = Shared:WaitForChild("Modules")
local Controllers = Shared:WaitForChild("Controllers")
local AssetIds = require(Modules:WaitForChild("AssetIds"))
local SfxController = require(Controllers:WaitForChild("SfxController"))
local MusicController = require(Controllers:WaitForChild("MusicController"))
local UiVfxController = require(Controllers:WaitForChild("UiVfxController"))
local LoadoutRemote = Shared:WaitForChild("Remotes"):WaitForChild("LoadoutRemote") :: RemoteFunction

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local LOW_HEALTH = 0.3

--------------------------------------------------------------------------------
-- Barra de vida
--------------------------------------------------------------------------------
task.spawn(function()
	for _ = 1, 20 do
		if pcall(function()
			StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Health, false)
		end) then
			return
		end
		task.wait(0.5)
	end
end)

local hud = playerGui:WaitForChild("HudGui", 30)
local healthBar = hud and hud:FindFirstChild("HealthBar")
local fill = healthBar and healthBar:FindFirstChild("Fill")
local healthLabel = healthBar and healthBar:FindFirstChild("Label")
local fullSize = if fill and fill:IsA("GuiObject") then fill.Size else UDim2.fromScale(1, 1)
local wasLow = false
local healthConnection: RBXScriptConnection? = nil

local function showHealth(humanoid: Humanoid)
	local ratio = math.clamp(humanoid.Health / math.max(humanoid.MaxHealth, 1), 0, 1)
	if fill and fill:IsA("GuiObject") then
		local goal = UDim2.new(fullSize.X.Scale * ratio, fullSize.X.Offset * ratio, fullSize.Y.Scale, fullSize.Y.Offset)
		TweenService:Create(fill, TweenInfo.new(0.2, Enum.EasingStyle.Quad), { Size = goal }):Play()
		fill.Visible = ratio > 0.001
	end
	if healthLabel and healthLabel:IsA("TextLabel") then
		healthLabel.Text = ("%d / %d"):format(math.ceil(humanoid.Health), math.ceil(humanoid.MaxHealth))
	end
	local low = ratio > 0 and ratio <= LOW_HEALTH
	if low and not wasLow and healthBar and healthBar:IsA("GuiObject") then
		UiVfxController.Burst("HealthWarning", healthBar, { Scale = 26 })
		UiVfxController.Shake(healthBar)
		SfxController.Play("UIHealth", { Group = "Ui" })
	end
	wasLow = low
end

local function onCharacter(character: Model)
	if healthConnection then
		healthConnection:Disconnect()
	end
	local humanoid = character:WaitForChild("Humanoid", 10)
	if not humanoid or not humanoid:IsA("Humanoid") then
		return
	end
	wasLow = false
	healthConnection = humanoid.HealthChanged:Connect(function()
		showHealth(humanoid)
	end)
	showHealth(humanoid)
end

if healthBar then
	if player.Character then
		task.spawn(onCharacter, player.Character)
	end
	player.CharacterAdded:Connect(onCharacter)
end

--------------------------------------------------------------------------------
-- Música y sonido
--------------------------------------------------------------------------------
MusicController.Start()

local menuGui = playerGui:WaitForChild("MenuGui", 30)
local menu = menuGui and menuGui:FindFirstChild("Menu")

type Toggle = {
	Setting: string,
	OnIcon: string,
	OffIcon: string,
	Apply: (enabled: boolean) -> (),
}

local TOGGLES: { [string]: Toggle } = {
	MusicButton = {
		Setting = "Music",
		OnIcon = "IconMusicOn",
		OffIcon = "IconMusicOff",
		Apply = function(enabled)
			MusicController.SetEnabled(enabled)
		end,
	},
	SoundButton = {
		Setting = "Sfx",
		OnIcon = "IconSoundOn",
		OffIcon = "IconSoundOff",
		Apply = function(enabled)
			SfxController.SetGroupEnabled("Sfx", enabled)
			SfxController.SetGroupEnabled("Ui", enabled)
			SfxController.SetGroupEnabled("Ambience", enabled)
		end,
	},
}

local function isEnabled(setting: string): boolean
	return player:GetAttribute("Setting_" .. setting) ~= false
end

for buttonName, toggle in TOGGLES do
	local button = menu and menu:FindFirstChild(buttonName)
	local icon = button and button:FindFirstChild("Icon")
	local function apply()
		local enabled = isEnabled(toggle.Setting)
		toggle.Apply(enabled)
		if icon and (icon:IsA("ImageLabel") or icon:IsA("ImageButton")) then
			(icon :: ImageLabel).Image = AssetIds.Images[if enabled then toggle.OnIcon else toggle.OffIcon]
		end
	end
	player:GetAttributeChangedSignal("Setting_" .. toggle.Setting):Connect(apply)
	apply()
	if button and button:IsA("GuiButton") then
		UiVfxController.BindButton(button)
		button.Activated:Connect(function()
			local value = not isEnabled(toggle.Setting)
			-- Se aplica al instante; el servidor lo guarda y confirma con el atributo
			player:SetAttribute("Setting_" .. toggle.Setting, value)
			task.spawn(function()
				pcall(function()
					LoadoutRemote:InvokeServer("Setting", toggle.Setting, value)
				end)
			end)
		end)
	end
end
