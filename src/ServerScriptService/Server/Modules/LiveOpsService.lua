--!strict
--[[
	LiveOpsService
	Tipo: ModuleScript (servidor)
	Ruta: ServerScriptService > Server > Modules > LiveOpsService

	Cosas que cambian EN DIRECTO en todos los servidores del juego (comandos de admin):

	  Anuncios globales
	    LiveOpsService.Announce(texto, autor, segundos?) -> (ok, error?)
	      · El texto se filtra con TextService (obligatorio en Roblox).
	      · Se manda por MessagingService (tema "GlobalAnnounce") a todos los servidores;
	        cada uno lo enseña a sus jugadores con AnnounceRemote → AnnouncementClient
	        (banner StarterGui > AnnouncementGui + mensaje en el chat).
	      · El servidor que lo manda lo enseña también directamente (por si MessagingService
	        tarda o falla); cada anuncio lleva un Id para no enseñarlo dos veces.

	  Códigos en directo (además de los fijos de RewardsConfig.Codes)
	    LiveOpsService.AddCode(código, premio, { Hours?, MaxUses? }, autor)
	    LiveOpsService.RemoveCode(código, autor)      también desactiva uno de RewardsConfig
	    LiveOpsService.GetCode(código) -> entrada?    la que usa RewardService al canjear
	    LiveOpsService.ListCodes() -> { { Code, Reward, Expires?, MaxUses?, Source } }
	    LiveOpsService.ClaimUse(código, entrada) -> boolean   reserva un uso si hay límite
	      · Se guardan en el DataStore "LiveOps_v1" (clave "Codes") y se avisa a todos los
	        servidores por MessagingService (tema "LiveCodes") para que recarguen al momento.
	        Cada 2 minutos se recargan igualmente por si se perdió algún aviso.
	      · Los usos globales (MaxUses) se cuentan con IncrementAsync (clave "Uses_<CÓDIGO>").
]]

local DataStoreService = game:GetService("DataStoreService")
local HttpService = game:GetService("HttpService")
local MessagingService = game:GetService("MessagingService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TextService = game:GetService("TextService")
local SettingsFolder = ReplicatedStorage:WaitForChild("Settings")

local RewardsConfig = require(SettingsFolder:WaitForChild("RewardsConfig")) :: any

local ANNOUNCE_TOPIC = "GlobalAnnounce"
local CODES_TOPIC = "LiveCodes"
local CODES_KEY = "Codes"
local REFRESH_EVERY = 120
local DEFAULT_SECONDS = 8
local MAX_SECONDS = 30
local MAX_TEXT = 200

export type CodeEntry = {
	Reward: { [string]: any },
	Expires: number?,
	MaxUses: number?,
	CreatedBy: string?,
	CreatedAt: number?,
}
type LiveData = { Added: { [string]: CodeEntry }, Removed: { [string]: boolean } }

local LiveOpsService = {}

local store: DataStore? = nil
local live: LiveData = { Added = {}, Removed = {} }
local seenAnnouncements: { [string]: boolean } = {}
local announceRemote: RemoteEvent? = nil
local started = false

local function normalize(code: string): string
	return string.upper((code:gsub("%s", "")))
end

local function sanitize(data: any): LiveData
	local result: LiveData = { Added = {}, Removed = {} }
	if type(data) == "table" then
		if type(data.Added) == "table" then
			result.Added = data.Added
		end
		if type(data.Removed) == "table" then
			result.Removed = data.Removed
		end
	end
	return result
end

local function reload()
	if not store then
		return
	end
	local dataStore = store :: DataStore
	local ok, data = pcall(function()
		return dataStore:GetAsync(CODES_KEY)
	end)
	if ok then
		live = sanitize(data)
	else
		warn("[LiveOps] No se pudieron cargar los códigos: " .. tostring(data))
	end
end

local function publish(topic: string, message: any)
	task.spawn(function()
		local ok, err = pcall(function()
			MessagingService:PublishAsync(topic, message)
		end)
		if not ok then
			warn(("[LiveOps] No se pudo avisar a los demás servidores (%s): %s"):format(topic, tostring(err)))
		end
	end)
end

-- Cambia los códigos guardados de forma segura (UpdateAsync) y avisa a todos los servidores
local function updateCodes(change: (data: LiveData) -> ()): (boolean, string?)
	if not store then
		return false, "DataStores are not available (publish the game and enable API access in Studio)."
	end
	local dataStore = store :: DataStore
	local ok, err = pcall(function()
		dataStore:UpdateAsync(CODES_KEY, function(old: any)
			local data = sanitize(old)
			change(data)
			live = data
			return data
		end)
	end)
	if not ok then
		return false, tostring(err)
	end
	publish(CODES_TOPIC, { At = os.time() })
	return true, nil
end

--------------------------------------------------------------------------------
-- Códigos
--------------------------------------------------------------------------------
function LiveOpsService.GetCode(raw: string): CodeEntry?
	local code = normalize(raw)
	if live.Removed[code] then
		return nil
	end
	return live.Added[code] or RewardsConfig.Codes[code]
end

function LiveOpsService.AddCode(raw: string, reward: { [string]: any }, options: { Hours: number?, MaxUses: number? }, by: string): (boolean, string?)
	local code = normalize(raw)
	if code == "" or #code > 30 or not code:match("^[%w_%-]+$") then
		return false, "Codes can only use letters, numbers, - and _ (max 30)."
	end
	local entry: CodeEntry = {
		Reward = reward,
		Expires = if options.Hours and options.Hours > 0 then os.time() + math.floor(options.Hours * 3600) else nil,
		MaxUses = if options.MaxUses and options.MaxUses > 0 then math.floor(options.MaxUses) else nil,
		CreatedBy = by,
		CreatedAt = os.time(),
	}
	return updateCodes(function(data)
		data.Added[code] = entry
		data.Removed[code] = nil
	end)
end

function LiveOpsService.RemoveCode(raw: string, _by: string): (boolean, string?)
	local code = normalize(raw)
	if not LiveOpsService.GetCode(code) then
		return false, ("Code %s doesn't exist."):format(code)
	end
	return updateCodes(function(data)
		data.Added[code] = nil
		-- Los de RewardsConfig no se pueden borrar del script en directo: se desactivan
		if RewardsConfig.Codes[code] then
			data.Removed[code] = true
		end
	end)
end

function LiveOpsService.ListCodes(): { { [string]: any } }
	local list = {}
	for code, entry in RewardsConfig.Codes do
		if not live.Removed[code] and not live.Added[code] then
			table.insert(list, { Code = code, Reward = entry.Reward, Expires = entry.Expires, Source = "Config" })
		end
	end
	for code, entry in live.Added do
		table.insert(list, { Code = code, Reward = entry.Reward, Expires = entry.Expires, MaxUses = entry.MaxUses, Source = "Live" })
	end
	table.sort(list, function(a, b)
		return a.Code < b.Code
	end)
	return list
end

-- Si el código tiene usos limitados, reserva uno (global). false = ya no quedan.
function LiveOpsService.ClaimUse(raw: string, entry: CodeEntry): boolean
	if not entry.MaxUses then
		return true
	end
	if not store then
		return false
	end
	local dataStore = store :: DataStore
	local code = normalize(raw)
	local ok, uses = pcall(function()
		return dataStore:IncrementAsync("Uses_" .. code, 1)
	end)
	if not ok then
		return false
	end
	if (uses :: number) > entry.MaxUses then
		pcall(function()
			dataStore:IncrementAsync("Uses_" .. code, -1)
		end)
		return false
	end
	return true
end

--------------------------------------------------------------------------------
-- Anuncios
--------------------------------------------------------------------------------
local function deliver(message: any)
	if type(message) ~= "table" or type(message.Id) ~= "string" or type(message.Text) ~= "string" then
		return
	end
	if seenAnnouncements[message.Id] then
		return
	end
	seenAnnouncements[message.Id] = true
	if announceRemote then
		announceRemote:FireAllClients({
			Text = message.Text,
			From = message.From,
			Seconds = message.Seconds,
		})
	end
end

function LiveOpsService.Announce(text: string, author: Player?, seconds: number?): (boolean, string?)
	text = (text:gsub("^%s+", ""):gsub("%s+$", ""))
	if text == "" then
		return false, "The message is empty."
	end
	if #text > MAX_TEXT then
		return false, ("The message is too long (max %d characters)."):format(MAX_TEXT)
	end
	-- Filtro obligatorio de Roblox para texto que ven otros jugadores
	local filtered = text
	if author then
		local ok, result = pcall(function()
			local filterResult = TextService:FilterStringAsync(text, author.UserId, Enum.TextFilterContext.PublicChat)
			return filterResult:GetNonChatStringForBroadcastAsync()
		end)
		if not ok then
			return false, "Couldn't filter the message, try again."
		end
		filtered = result
	end
	local message = {
		Id = HttpService:GenerateGUID(false),
		Text = filtered,
		From = if author then author.DisplayName else "SEE OR DIE",
		Seconds = math.clamp(seconds or DEFAULT_SECONDS, 3, MAX_SECONDS),
	}
	deliver(message) -- este servidor, ya
	publish(ANNOUNCE_TOPIC, message) -- los demás
	return true, nil
end

--------------------------------------------------------------------------------
function LiveOpsService.Start()
	if started then
		return
	end
	started = true
	local remotes = ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Remotes")
	announceRemote = remotes:WaitForChild("AnnounceRemote", 10) :: RemoteEvent?
	if not announceRemote then
		warn("[LiveOps] Falta Shared > Remotes > AnnounceRemote.")
	end
	local ok = pcall(function()
		store = DataStoreService:GetDataStore("LiveOps_v1")
	end)
	if not ok then
		warn("[LiveOps] DataStores no disponibles: los códigos en directo no se guardarán.")
	end
	task.spawn(reload)

	pcall(function()
		MessagingService:SubscribeAsync(ANNOUNCE_TOPIC, function(packet)
			deliver(packet.Data)
		end)
	end)
	pcall(function()
		MessagingService:SubscribeAsync(CODES_TOPIC, function()
			task.spawn(reload)
		end)
	end)
	task.spawn(function()
		while true do
			task.wait(REFRESH_EVERY)
			reload()
			-- Los Ids solo sirven para no repetir el mismo anuncio unos segundos después
			table.clear(seenAnnouncements)
		end
	end)
end

return LiveOpsService
