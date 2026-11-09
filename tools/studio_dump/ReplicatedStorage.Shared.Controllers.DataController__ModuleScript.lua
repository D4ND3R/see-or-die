--!strict
--[[
	DataController
	Tipo: ModuleScript (solo cliente)
	Ruta: ReplicatedStorage > Shared > Controllers > DataController

	Copia local del perfil del jugador que manda el servidor (DataService → DataRemote).
	Solo la recibe su dueño: las monedas no las ve nadie más.

	  DataController.Get()            perfil actual (o uno vacío mientras carga)
	  DataController.Changed          Signal (BindableEvent.Event) (perfil)
	  DataController.On(kind, fn)     otros avisos del servidor: "Toast", "CoinGain",
	                                  "SpinResult"
	  DataController.Owns(kind, id)   kind: "Abilities" | "Skins" | "Emotes" | "Weapons"
	  DataController.HasPass(key)

	Campos del perfil: Coins, Wins, Stats, Owned, Loadout (Survivor/Blind), Weapon, Skin,
	EmoteSlots (lista; false = hueco vacío), Settings, Boost, Passes, DailyBought, Rewards
	(Daily = { Streak, LastDay }, Group, Codes, Invites = { Count }, Tutorial), Loaded.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local DataRemote = ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Remotes"):WaitForChild("DataRemote") :: RemoteEvent

local DataController = {}

local changed = Instance.new("BindableEvent")
DataController.Changed = changed.Event

local profile: { [string]: any } = {
	Loaded = false,
	Coins = 0,
	Wins = 0,
	Stats = {},
	Owned = { Abilities = {}, Skins = {}, Emotes = {}, Weapons = {} },
	Loadout = { Survivor = {}, Blind = {} },
	Weapon = "Espada",
	Skin = "Default",
	EmoteSlots = {},
	Settings = {},
	Boost = { Multiplier = 1, Until = 0 },
	Passes = {},
	DailyBought = { Day = 0, Items = {} },
	Rewards = { Daily = { Streak = 0, LastDay = -1 }, Group = false, Codes = {}, Invites = { Count = 0 }, Tutorial = "" },
}
local listeners: { [string]: { (any) -> () } } = {}

function DataController.Get(): { [string]: any }
	return profile
end

function DataController.Owns(kind: string, id: string): boolean
	local list = profile.Owned and profile.Owned[kind]
	return list ~= nil and list[id] == true
end

function DataController.HasPass(key: string): boolean
	return profile.Passes ~= nil and profile.Passes[key] == true
end

function DataController.On(kind: string, callback: (any) -> ())
	listeners[kind] = listeners[kind] or {}
	table.insert(listeners[kind], callback)
end

local function dispatch(kind: string, payload: any)
	local list = listeners[kind]
	if list then
		for _, callback in list do
			task.spawn(callback, payload)
		end
	end
end

-- Mensaje local para la interfaz (p. ej. un aviso "Toast" que no viene del servidor)
function DataController.Notify(kind: string, payload: any)
	dispatch(kind, payload)
end

DataRemote.OnClientEvent:Connect(function(kind: string, payload: any)
	if kind == "Profile" and type(payload) == "table" then
		profile = payload
		changed:Fire(profile)
		return
	end
	dispatch(kind, payload)
end)

-- Pide el perfil por si llegó antes de que este módulo escuchara
DataRemote:FireServer("Request")

return DataController
