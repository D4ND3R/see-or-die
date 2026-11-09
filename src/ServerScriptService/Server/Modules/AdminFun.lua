--!strict
--[[
	AdminFun
	Tipo: ModuleScript (servidor)
	Ruta: ServerScriptService > Server > Modules > AdminFun

	Ayudas para los comandos de admin (AdminCommands): mover jugadores sin que salte el
	anti-trampas, volar, cárcel, tamaño, invisible, Admin Abuse...

	  AdminFun.Grace(player, seconds)            el anti-trampas no cuenta el movimiento
	  AdminFun.Move(player, cframe)              teletransporte "limpio"
	  AdminFun.SetFly(player, on, speed?)        vuelo (AdminFlyClient lo maneja en el cliente)
	  AdminFun.Jail(player) / Unjail(player)
	  AdminFun.StartAbuse(options) / StopAbuse()
	  AdminFun.Root(player) -> BasePart?
]]

local Players = game:GetService("Players")
local Lighting = game:GetService("Lighting")
local ServerScriptService = game:GetService("ServerScriptService")

local Modules = ServerScriptService:WaitForChild("Server"):WaitForChild("Modules")
local AntiCheatService = require(Modules:WaitForChild("AntiCheatService"))
local DataService = require(Modules:WaitForChild("DataService"))

local AdminFun = {}

-- Jugadores exentos del anti-trampas por un comando (vuelo, Admin Abuse): se quita al acabar
-- solo si lo pusimos nosotros
local exemptReasons: { [Player]: { [string]: boolean } } = {}

local function setExemptReason(player: Player, reason: string, on: boolean)
	local reasons = exemptReasons[player] or {}
	reasons[reason] = if on then true else nil
	exemptReasons[player] = reasons
	AntiCheatService.SetExempt(player, next(reasons) ~= nil)
end

function AdminFun.Root(player: Player): BasePart?
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root else nil
end

function AdminFun.Grace(player: Player, seconds: number)
	local character = player.Character
	if character then
		local now = workspace:GetServerTimeNow()
		character:SetAttribute("TeleportedAt", now)
		local current = character:GetAttribute("MovementGraceUntil")
		local untilTime = now + seconds
		if type(current) ~= "number" or current < untilTime then
			character:SetAttribute("MovementGraceUntil", untilTime)
		end
	end
end

function AdminFun.Move(player: Player, destination: CFrame)
	local root = AdminFun.Root(player)
	if not root or not player.Character then
		return
	end
	AdminFun.Grace(player, 3)
	root.AssemblyLinearVelocity = Vector3.zero
	player.Character:PivotTo(destination)
	task.spawn(function()
		pcall(function()
			player:RequestStreamAroundAsync(destination.Position, 5)
		end)
	end)
end

--------------------------------------------------------------------------------
-- Vuelo
--------------------------------------------------------------------------------
function AdminFun.SetFly(player: Player, on: boolean, speed: number?)
	local character = player.Character
	if not character then
		return
	end
	setExemptReason(player, "Fly", on)
	character:SetAttribute("AdminFlySpeed", if on then (speed or 60) else nil)
	character:SetAttribute("AdminFly", if on then true else nil)
	if not on then
		-- Al aterrizar no salta el anti-trampas por la caída
		AdminFun.Grace(player, 4)
	end
end

--------------------------------------------------------------------------------
-- Cárcel
--------------------------------------------------------------------------------
local jails: { [Player]: Model } = {}

function AdminFun.Unjail(player: Player)
	local jail = jails[player]
	if jail then
		jail:Destroy()
		jails[player] = nil
	end
end

function AdminFun.Jail(player: Player)
	AdminFun.Unjail(player)
	local root = AdminFun.Root(player)
	if not root then
		return
	end
	local center = root.Position
	local model = Instance.new("Model")
	model.Name = "AdminJail_" .. player.Name
	local size = 8
	local height = 10
	local function bar(position: Vector3, partSize: Vector3)
		local part = Instance.new("Part")
		part.Anchored = true
		part.Size = partSize
		part.Position = position
		part.Material = Enum.Material.Metal
		part.Color = Color3.fromRGB(70, 70, 80)
		part.Parent = model
	end
	local base = center - Vector3.new(0, 3, 0)
	-- Barrotes
	for i = -2, 2 do
		local offset = i * (size / 4)
		bar(base + Vector3.new(offset, height / 2, size / 2), Vector3.new(0.4, height, 0.4))
		bar(base + Vector3.new(offset, height / 2, -size / 2), Vector3.new(0.4, height, 0.4))
		bar(base + Vector3.new(size / 2, height / 2, offset), Vector3.new(0.4, height, 0.4))
		bar(base + Vector3.new(-size / 2, height / 2, offset), Vector3.new(0.4, height, 0.4))
	end
	bar(base + Vector3.new(0, height, 0), Vector3.new(size + 0.4, 0.6, size + 0.4))
	bar(base - Vector3.new(0, 0.3, 0), Vector3.new(size + 0.4, 0.6, size + 0.4))
	model.Parent = workspace
	jails[player] = model
	AdminFun.Move(player, CFrame.new(base + Vector3.new(0, 3, 0)))
end

--------------------------------------------------------------------------------
-- Admin Abuse
--------------------------------------------------------------------------------
export type AbuseOptions = {
	Minutes: number,
	CoinMultiplier: number,
	Speed: number,
	Gravity: number,
	Disco: boolean,
	Message: string?,
	Title: string?, -- texto del banner (AdminAbuseClient); por defecto "ADMIN ABUSE"
}

local abuseToken = 0
local abuseActive = false
local savedGravity = workspace.Gravity
local savedAmbient: Color3? = nil
local savedOutdoor: Color3? = nil

local function applyAbuseTo(player: Player, options: AbuseOptions)
	setExemptReason(player, "Abuse", true)
	local character = player.Character
	if character and options.Speed ~= 1 then
		character:SetAttribute("MovementSpeedMultiplier", options.Speed)
	end
	if options.CoinMultiplier > 1 then
		DataService.AddBoost(player, options.CoinMultiplier, options.Minutes)
	end
end

local abuseConnections: { RBXScriptConnection } = {}

function AdminFun.StopAbuse()
	if not abuseActive then
		return
	end
	abuseActive = false
	abuseToken += 1
	for _, connection in abuseConnections do
		connection:Disconnect()
	end
	table.clear(abuseConnections)
	workspace.Gravity = savedGravity
	if savedAmbient then
		Lighting.Ambient = savedAmbient
		Lighting.OutdoorAmbient = savedOutdoor :: Color3
	end
	savedAmbient = nil
	workspace:SetAttribute("AdminAbuse", nil)
	workspace:SetAttribute("AdminAbuseEndsAt", nil)
	workspace:SetAttribute("AdminAbuseTitle", nil)
	for _, player in Players:GetPlayers() do
		setExemptReason(player, "Abuse", false)
		local character = player.Character
		if character then
			character:SetAttribute("MovementSpeedMultiplier", nil)
		end
		AdminFun.Grace(player, 4)
		DataService.Notify(player, "Toast", { Text = "ADMIN ABUSE is over. Back to normal!", Icon = "IconClock" })
	end
end

function AdminFun.StartAbuse(options: AbuseOptions)
	AdminFun.StopAbuse()
	abuseActive = true
	abuseToken += 1
	local token = abuseToken
	savedGravity = workspace.Gravity
	workspace.Gravity = options.Gravity
	workspace:SetAttribute("AdminAbuse", true)
	-- Banner con la cuenta atrás para todos (AdminAbuseClient)
	workspace:SetAttribute("AdminAbuseEndsAt", workspace:GetServerTimeNow() + options.Minutes * 60)
	workspace:SetAttribute("AdminAbuseTitle", options.Title or "ADMIN ABUSE")
	for _, player in Players:GetPlayers() do
		applyAbuseTo(player, options)
		DataService.Notify(player, "Toast", {
			Text = options.Message or ("ADMIN ABUSE! %g min of chaos"):format(options.Minutes),
			Icon = "IconStar",
		})
	end
	-- Los que entran o reaparecen durante el evento también lo reciben
	table.insert(abuseConnections, Players.PlayerAdded:Connect(function(player)
		player.CharacterAdded:Wait()
		if abuseActive and token == abuseToken then
			applyAbuseTo(player, options)
		end
	end))
	for _, player in Players:GetPlayers() do
		table.insert(abuseConnections, player.CharacterAdded:Connect(function(character)
			if abuseActive and token == abuseToken and options.Speed ~= 1 then
				character:SetAttribute("MovementSpeedMultiplier", options.Speed)
			end
		end))
	end
	if options.Disco then
		savedAmbient = Lighting.Ambient
		savedOutdoor = Lighting.OutdoorAmbient
		task.spawn(function()
			local hue = 0
			while abuseActive and token == abuseToken do
				hue = (hue + 0.07) % 1
				local color = Color3.fromHSV(hue, 0.8, 0.9)
				Lighting.Ambient = color
				Lighting.OutdoorAmbient = color
				task.wait(0.3)
			end
		end)
	end
	task.delay(options.Minutes * 60, function()
		if token == abuseToken then
			AdminFun.StopAbuse()
		end
	end)
end

function AdminFun.IsAbuseActive(): boolean
	return abuseActive
end

-- Cambia de evento solo si sigue el mismo (para los bucles de GlobalAbuseService)
function AdminFun.AbuseToken(): number
	return abuseToken
end

Players.PlayerRemoving:Connect(function(player)
	exemptReasons[player] = nil
	AdminFun.Unjail(player)
end)

return AdminFun
