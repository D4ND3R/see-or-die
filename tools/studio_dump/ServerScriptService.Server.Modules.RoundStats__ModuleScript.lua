--!strict
--[[
	RoundStats
	Tipo: ModuleScript (servidor)
	Ruta: ServerScriptService > Server > Modules > RoundStats

	Lo que hizo cada jugador en la ronda y los premios al terminar (la tabla que sale
	después de la cinemática de victoria):

	  Rol · Tiempo vivo · Eliminaciones · Monedas recogidas en el mapa · Tiempo como rey
	  Premios (ShopConfig.Economy.Rewards) × multiplicador del jugador → se suman a sus
	  monedas; quien gana suma una victoria (Wins).
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local SettingsFolder = game:GetService("ReplicatedStorage"):WaitForChild("Settings")

assert(RunService:IsServer(), "RoundStats solo funciona en el servidor")

local ShopConfig = require(SettingsFolder:WaitForChild("ShopConfig"))
local ModesConfig = require(SettingsFolder:WaitForChild("ModesConfig"))
local DataService = require(script.Parent:WaitForChild("DataService"))

type Entry = {
	Role: string,
	Team: string,
	Joined: number,
	DiedAt: number?,
	Kills: number,
	Coins: number,
	KingTime: number,
	KingSince: number?,
	Quit: boolean?, -- se fue al lobby con el botón: sin premio de participar
}

export type Summary = {
	Mode: string,
	Role: string,
	Result: string, -- "win" | "lose" | "draw"
	TimeAlive: number,
	Kills: number,
	CoinsCollected: number,
	Rewards: { { Label: string, Amount: number } },
	Multiplier: number,
	Total: number,
}

local ROLE_NAMES: { [string]: string } = {
	blind = "Blind",
	survivor = "Survivor",
}

local RoundStats = {}

local entries: { [Player]: Entry } = {}
local mode = ""

function RoundStats.Begin(modeId: string)
	table.clear(entries)
	mode = modeId
end

function RoundStats.Track(player: Player, role: string, team: string)
	local entry = entries[player]
	if not entry then
		entries[player] = { Role = role, Team = team, Joined = os.clock(), Kills = 0, Coins = 0, KingTime = 0 }
		return
	end
	entry.Role = role
	entry.Team = team
end

-- Texto del rol para la tabla ("Ciego", "Rey", "Equipo rojo"...)
local function roleText(entry: Entry): string
	if entry.Team == "King" or entry.Team == "Challenger" or entry.Team == "Red" or entry.Team == "Blue" then
		local team = ModesConfig.GetTeam(entry.Team)
		if team then
			return team.Name
		end
	end
	return ROLE_NAMES[entry.Role] or entry.Role
end

-- Empieza a contar el tiempo vivo de todos (al acabar la pantalla de carga)
function RoundStats.StartClock()
	local now = os.clock()
	for _, entry in entries do
		entry.Joined = now
	end
end

-- Abandonó la partida con "Ir al lobby"
function RoundStats.MarkQuit(player: Player)
	local entry = entries[player]
	if entry then
		entry.Quit = true
	end
	RoundStats.MarkDeath(player)
end

function RoundStats.AddKill(player: Player)
	local entry = entries[player]
	if entry then
		entry.Kills += 1
	end
	DataService.AddStat(player, "Kills", 1)
end

function RoundStats.GetKills(player: Player): number
	local entry = entries[player]
	return if entry then entry.Kills else 0
end

function RoundStats.AddCoins(player: Player, amount: number)
	local entry = entries[player]
	if entry then
		entry.Coins += amount
	end
end

function RoundStats.MarkDeath(player: Player)
	local entry = entries[player]
	if entry and not entry.DiedAt then
		entry.DiedAt = os.clock()
		DataService.AddStat(player, "Deaths", 1)
	end
end

-- Revivió (compra "Revive"): vuelve a contar como vivo
function RoundStats.MarkRevived(player: Player)
	local entry = entries[player]
	if entry then
		entry.DiedAt = nil
	end
end

-- Modo Rey: empieza o deja de contar el tiempo con la corona
function RoundStats.SetKing(player: Player, isKing: boolean)
	local entry = entries[player]
	if not entry then
		return
	end
	if isKing and not entry.KingSince then
		entry.KingSince = os.clock()
	elseif not isKing and entry.KingSince then
		entry.KingTime += os.clock() - entry.KingSince
		entry.KingSince = nil
	end
end

function RoundStats.IsTracked(player: Player): boolean
	return entries[player] ~= nil
end

-- Reparte los premios y devuelve el resumen de cada jugador. winners: los que ganaron
-- (vacío con empate = draw true).
function RoundStats.Finish(winners: { Player }, draw: boolean): { [Player]: Summary }
	local rewards = ShopConfig.Economy.Rewards
	local now = os.clock()
	local summaries: { [Player]: Summary } = {}
	for player, entry in entries do
		if player.Parent ~= Players then
			continue
		end
		RoundStats.SetKing(player, false)
		local alive = (entry.DiedAt or now) - entry.Joined
		local won = table.find(winners, player) ~= nil
		local list: { { Label: string, Amount: number } } = {}
		if not entry.Quit then
			table.insert(list, { Label = "Participation", Amount = rewards.Participation })
		end
		if won then
			table.insert(list, { Label = "Victory", Amount = rewards.Win })
		end
		if entry.Kills > 0 then
			table.insert(list, { Label = ("Eliminations ×%d"):format(entry.Kills), Amount = entry.Kills * rewards.Kill })
		end
		local minutes = math.floor(alive / 60)
		if minutes > 0 then
			table.insert(list, { Label = ("Survived %d min"):format(minutes), Amount = minutes * rewards.SurvivePerMinute })
		end
		local kingTens = math.floor(entry.KingTime / 10)
		if kingTens > 0 then
			table.insert(list, { Label = ("King %d s"):format(math.floor(entry.KingTime)), Amount = kingTens * rewards.KingPerTenSeconds })
		end
		local base = 0
		for _, reward in list do
			base += reward.Amount
		end
		local multiplier = DataService.GetCoinMultiplier(player)
		local total = math.floor(base * multiplier + 0.5)
		DataService.AddCoins(player, total, true)
		DataService.AddStat(player, "Rounds", 1)
		if won then
			DataService.AddWin(player)
		end
		summaries[player] = {
			Mode = mode,
			Role = roleText(entry),
			Result = if won then "win" elseif draw then "draw" else "lose",
			TimeAlive = math.floor(alive),
			Kills = entry.Kills,
			CoinsCollected = entry.Coins,
			Rewards = list,
			Multiplier = multiplier,
			Total = total,
		}
	end
	return summaries
end

function RoundStats.Clear()
	table.clear(entries)
end

return RoundStats
