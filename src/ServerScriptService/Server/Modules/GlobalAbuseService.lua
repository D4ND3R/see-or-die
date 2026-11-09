--!strict
--[[
	GlobalAbuseService
	Tipo: ModuleScript (servidor)
	Ruta: ServerScriptService > Server > Modules > GlobalAbuseService

	GLOBAL ADMIN ABUSE: el Admin Abuse (AdminFun) en TODOS los servidores a la vez, con extras.
	  · Llega a todos los servidores por MessagingService y se guarda en un DataStore: los
	    servidores que abren durante el evento también se unen (con el tiempo que quede).
	  · Además de monedas xN, velocidad, gravedad y disco:
	      CoinsPerMinute  monedas gratis a todos cada minuto
	      FreeSpin        un giro gratis para cada jugador (una vez por evento)
	      Chaos           cada ChaosEvery s, algo gracioso a jugadores al azar (cabezones,
	                      peonzas, mini, saltos, bailes, jackpot de monedas)
	      Fireworks       fuegos artificiales sobre los jugadores
	  · Banner con cuenta atrás para todos (AdminAbuseClient) y anuncio global al empezar.

	  GlobalAbuseService.Start()
	  GlobalAbuseService.Launch(options, author?) -> (ok, err)  lo empieza en todos los servidores
	  GlobalAbuseService.StopAll() -> (ok, err)               lo para en todos
]]

local DataStoreService = game:GetService("DataStoreService")
local TextService = game:GetService("TextService")
local Debris = game:GetService("Debris")
local HttpService = game:GetService("HttpService")
local MessagingService = game:GetService("MessagingService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Modules = ServerScriptService:WaitForChild("Server"):WaitForChild("Modules")
local AdminFun = require(Modules:WaitForChild("AdminFun"))
local DataService = require(Modules:WaitForChild("DataService"))
local ShopService = require(Modules:WaitForChild("ShopService"))
local LiveOpsService = require(Modules:WaitForChild("LiveOpsService"))
local Settings = ReplicatedStorage:WaitForChild("Settings")
local EmotesConfig = require(Settings:WaitForChild("EmotesConfig"))
local AnimationSpec = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Modules"):WaitForChild("AnimationSpec"))

local TOPIC = "GlobalAdminAbuse"
local STORE = "GlobalAbuse_v1"
local KEY = "Current"

export type Options = {
	Minutes: number,
	CoinMultiplier: number,
	Speed: number,
	Gravity: number,
	Disco: boolean,
	Message: string,
	CoinsPerMinute: number,
	FreeSpin: string?, -- clave de ShopConfig.Spins o nil
	Chaos: boolean,
	ChaosEvery: number,
	Fireworks: boolean,
}

type Event = { Id: string, EndsAt: number, Options: Options, By: string }

local GlobalAbuseService = {}

local store: DataStore? = nil
local current: Event? = nil
local started = false
local spun: { [number]: boolean } = {} -- UserIds que ya recibieron el giro gratis de este evento

local function toast(player: Player, text: string, icon: string)
	DataService.Notify(player, "Toast", { Text = text, Icon = icon })
end

--------------------------------------------------------------------------------
-- Caos (cosas graciosas y sin peligro)
--------------------------------------------------------------------------------
local function randomPlayers(count: number): { Player }
	local list = Players:GetPlayers()
	for index = #list, 2, -1 do
		local swap = math.random(1, index)
		list[index], list[swap] = list[swap], list[index]
	end
	local result = {}
	for index = 1, math.min(count, #list) do
		table.insert(result, list[index])
	end
	return result
end

local function emoteIds(): { string }
	local ids = {}
	for id in EmotesConfig.Emotes do
		table.insert(ids, id)
	end
	return ids
end

local CHAOS: { { Name: string, Run: (Player) -> () } } = {
	{
		Name = "got a GIANT head",
		Run = function(player)
			local head = player.Character and player.Character:FindFirstChild("Head")
			local mesh = head and head:FindFirstChildWhichIsA("SpecialMesh")
			if mesh then
				local original = mesh.Scale
				mesh.Scale = original * 3
				task.delay(15, function()
					if mesh.Parent then
						mesh.Scale = original
					end
				end)
			end
		end,
	},
	{
		Name = "turned into a beyblade",
		Run = function(player)
			local root = AdminFun.Root(player)
			if not root then
				return
			end
			local attachment = Instance.new("Attachment")
			attachment.Parent = root
			local spinner = Instance.new("AngularVelocity")
			spinner.Attachment0 = attachment
			spinner.MaxTorque = math.huge
			spinner.AngularVelocity = Vector3.new(0, 35, 0)
			spinner.RelativeTo = Enum.ActuatorRelativeTo.World
			spinner.Parent = root
			Debris:AddItem(spinner, 4)
			Debris:AddItem(attachment, 4)
		end,
	},
	{
		Name = "shrank to mini size",
		Run = function(player)
			local character = player.Character
			if character then
				AdminFun.Grace(player, 3)
				pcall(function()
					character:ScaleTo(0.5)
				end)
				task.delay(15, function()
					if character.Parent then
						AdminFun.Grace(player, 3)
						pcall(function()
							character:ScaleTo(1)
						end)
					end
				end)
			end
		end,
	},
	{
		Name = "got YEETED",
		Run = function(player)
			local root = AdminFun.Root(player)
			if root then
				AdminFun.Grace(player, 8)
				root.AssemblyLinearVelocity = Vector3.new(math.random(-15, 15), 70, math.random(-15, 15))
			end
		end,
	},
	{
		Name = "can't stop dancing",
		Run = function(player)
			local character = player.Character
			local ids = emoteIds()
			if character and #ids > 0 then
				local emote = EmotesConfig.Emotes[ids[math.random(1, #ids)]]
				character:SetAttribute("EmoteClip", AnimationSpec.Key(emote.Clip))
				character:SetAttribute("EmoteSpeed", emote.Speed or 1)
				character:SetAttribute("EmoteStamp", workspace:GetServerTimeNow())
			end
		end,
	},
	{
		Name = "won the COIN JACKPOT (+250)",
		Run = function(player)
			DataService.AddCoins(player, 250, false)
		end,
	},
}

local function runChaos()
	local targets = randomPlayers(math.max(1, math.floor(#Players:GetPlayers() / 3)))
	local event = CHAOS[math.random(1, #CHAOS)]
	for _, target in targets do
		pcall(event.Run, target)
		for _, player in Players:GetPlayers() do
			toast(player, ("%s %s!"):format(target.DisplayName, event.Name), "IconStar")
		end
	end
end

--------------------------------------------------------------------------------
-- Fuegos artificiales
--------------------------------------------------------------------------------
local function firework(position: Vector3)
	local part = Instance.new("Part")
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.Transparency = 1
	part.Size = Vector3.one
	part.Position = position
	local emitter = Instance.new("ParticleEmitter")
	emitter.Color = ColorSequence.new(Color3.fromHSV(math.random(), 0.9, 1))
	emitter.LightEmission = 1
	emitter.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.8), NumberSequenceKeypoint.new(1, 0) })
	emitter.Lifetime = NumberRange.new(1, 1.6)
	emitter.Speed = NumberRange.new(25, 40)
	emitter.SpreadAngle = Vector2.new(180, 180)
	emitter.Drag = 3
	emitter.Acceleration = Vector3.new(0, -15, 0)
	emitter.Rate = 0
	emitter.Parent = part
	part.Parent = workspace
	emitter:Emit(80)
	Debris:AddItem(part, 3)
end

--------------------------------------------------------------------------------
-- Aplicar en este servidor
--------------------------------------------------------------------------------
local function giveFreeSpin(event: Event, player: Player)
	local spin = event.Options.FreeSpin
	if not spin or spun[player.UserId] then
		return
	end
	-- Espera a que carguen sus datos
	local deadline = os.clock() + 30
	while not DataService.IsLoaded(player) and os.clock() < deadline and player.Parent do
		task.wait(1)
	end
	if DataService.IsLoaded(player) and not spun[player.UserId] then
		spun[player.UserId] = true
		ShopService.GrantSpin(player, spin)
	end
end

local function apply(event: Event)
	local remaining = event.EndsAt - os.time()
	if remaining <= 5 then
		return
	end
	if current and current.Id == event.Id then
		return
	end
	current = event
	table.clear(spun)
	local options = event.Options
	AdminFun.StartAbuse({
		Minutes = remaining / 60,
		CoinMultiplier = options.CoinMultiplier,
		Speed = options.Speed,
		Gravity = options.Gravity,
		Disco = options.Disco,
		Message = options.Message,
		Title = "GLOBAL ADMIN ABUSE",
	})
	local token = AdminFun.AbuseToken()
	local function alive(): boolean
		return current ~= nil and current.Id == event.Id and AdminFun.IsAbuseActive() and AdminFun.AbuseToken() == token
	end
	-- Giro gratis: a los de ahora y a los que entren
	for _, player in Players:GetPlayers() do
		task.spawn(giveFreeSpin, event, player)
	end
	local joined = Players.PlayerAdded:Connect(function(player)
		if alive() then
			giveFreeSpin(event, player)
		end
	end)
	-- Monedas cada minuto
	if options.CoinsPerMinute > 0 then
		task.spawn(function()
			while true do
				task.wait(60)
				if not alive() then
					break
				end
				for _, player in Players:GetPlayers() do
					DataService.AddCoins(player, options.CoinsPerMinute, false)
					toast(player, ("GLOBAL ADMIN ABUSE: +%d free coins!"):format(options.CoinsPerMinute), "IconCoin")
				end
			end
		end)
	end
	-- Caos
	if options.Chaos then
		task.spawn(function()
			while true do
				task.wait(options.ChaosEvery)
				if not alive() then
					break
				end
				runChaos()
			end
		end)
	end
	-- Fuegos artificiales
	if options.Fireworks then
		task.spawn(function()
			while alive() do
				for _, player in Players:GetPlayers() do
					local root = AdminFun.Root(player)
					if root and math.random() < 0.5 then
						firework(root.Position + Vector3.new(math.random(-25, 25), math.random(35, 55), math.random(-25, 25)))
					end
				end
				task.wait(2.5)
			end
		end)
	end
	-- Fin
	task.spawn(function()
		while alive() do
			task.wait(1)
		end
		joined:Disconnect()
		if current and current.Id == event.Id then
			current = nil
		end
	end)
end

local function stopLocal()
	if current then
		current = nil
		AdminFun.StopAbuse()
	end
end

local function onMessage(data: any)
	if type(data) ~= "table" then
		return
	end
	if data.Action == "Start" and type(data.Event) == "table" then
		apply(data.Event)
	elseif data.Action == "Stop" then
		stopLocal()
	end
end

local function publish(data: any): (boolean, string?)
	local ok, err = pcall(function()
		MessagingService:PublishAsync(TOPIC, data)
	end)
	return ok, if ok then nil else tostring(err)
end

local function save(value: Event?): (boolean, string?)
	if not store then
		return false, "DataStores are not available (publish the game and enable API access in Studio)."
	end
	local dataStore = store :: DataStore
	local ok, err = pcall(function()
		if value then
			dataStore:SetAsync(KEY, value)
		else
			dataStore:RemoveAsync(KEY)
		end
	end)
	return ok, if ok then nil else tostring(err)
end

--------------------------------------------------------------------------------
-- API
--------------------------------------------------------------------------------
function GlobalAbuseService.Launch(options: Options, author: Player?): (boolean, string?)
	-- Filtro obligatorio de Roblox: el mensaje lo ven todos los jugadores
	if author then
		local ok, filtered = pcall(function()
			local result = TextService:FilterStringAsync(options.Message, author.UserId, Enum.TextFilterContext.PublicChat)
			return result:GetNonChatStringForBroadcastAsync()
		end)
		if not ok then
			return false, "Couldn't filter the message, try again."
		end
		options.Message = filtered
	end
	local by = if author then author.Name else "server"
	local event: Event = {
		Id = HttpService:GenerateGUID(false),
		EndsAt = os.time() + math.floor(options.Minutes * 60),
		Options = options,
		By = by,
	}
	-- Este servidor, ya; los demás por mensaje; los que abran luego lo leen del DataStore
	apply(event)
	local savedOk, saveErr = save(event)
	local sentOk, sendErr = publish({ Action = "Start", Event = event })
	LiveOpsService.Announce(("GLOBAL ADMIN ABUSE for %g min! %s"):format(options.Minutes, options.Message), nil, 10)
	if not sentOk then
		return false, "Started here, but other servers couldn't be told: " .. tostring(sendErr)
	end
	if not savedOk then
		return true, "Started in all servers (new servers won't join: " .. tostring(saveErr) .. ")"
	end
	return true, nil
end

function GlobalAbuseService.StopAll(): (boolean, string?)
	stopLocal()
	save(nil)
	return publish({ Action = "Stop" })
end

function GlobalAbuseService.Start()
	if started then
		return
	end
	started = true
	pcall(function()
		store = DataStoreService:GetDataStore(STORE)
	end)
	pcall(function()
		MessagingService:SubscribeAsync(TOPIC, function(packet)
			onMessage(packet.Data)
		end)
	end)
	-- Servidor nuevo durante un evento: se une con el tiempo que quede
	task.spawn(function()
		if not store then
			return
		end
		local dataStore = store :: DataStore
		local ok, saved = pcall(function()
			return dataStore:GetAsync(KEY)
		end)
		if ok and type(saved) == "table" and type(saved.EndsAt) == "number" and saved.EndsAt > os.time() then
			apply(saved)
		end
	end)
end

return GlobalAbuseService
