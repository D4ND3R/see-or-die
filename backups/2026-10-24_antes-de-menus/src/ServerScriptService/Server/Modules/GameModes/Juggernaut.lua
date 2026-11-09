--!strict
--[[
	Juggernaut
	El ciego es un juggernaut: mucha vida (crece con los supervivientes), un poco más
	rápido y habilidades propias más fuertes (AbilitiesConfig.ModeOverrides.Juggernaut, no
	las que eligió). Los supervivientes reciben su arma equipada.
	  · Ganan los supervivientes (todos) si derrotan al juggernaut.
	  · Gana el juggernaut si elimina a todos o si se acaba el tiempo.
]]

local GameModes = require(script.Parent)

local BASE_HEALTH = 200
local HEALTH_PER_SURVIVOR = 120
local SPEED = 1.05

local Juggernaut = {}

local function survivorTeam(ctx: GameModes.Context): { Player }
	local list: { Player } = {}
	for _, player in ctx.Players do
		if player.Parent and player:GetAttribute("Role") == "survivor" then
			table.insert(list, player)
		end
	end
	return list
end

local function juggernautWins(ctx: GameModes.Context, subtitle: string): GameModes.Result
	local winners: { Player } = {}
	for _, player in ctx.Players do
		if player.Parent and player:GetAttribute("Role") == "blind" then
			table.insert(winners, player)
		end
	end
	return { Winners = winners, Title = "¡GANA EL JUGGERNAUT!", Subtitle = subtitle, Color = Color3.fromRGB(255, 160, 60) }
end

function Juggernaut.Setup(ctx: GameModes.Context)
	GameModes.SetupBlindVsSurvivors(ctx, 1, SPEED, true)
	local survivors = #survivorTeam(ctx)
	for _, player in ctx.Players do
		if player:GetAttribute("Role") == "blind" then
			local character = player.Character
			local humanoid = character and character:FindFirstChildOfClass("Humanoid")
			if humanoid then
				humanoid.MaxHealth = BASE_HEALTH + HEALTH_PER_SURVIVOR * math.max(survivors, 1)
				humanoid.Health = humanoid.MaxHealth
			end
			if character then
				character:SetAttribute("Juggernaut", true)
			end
		end
	end
end

function Juggernaut.CheckWinner(ctx: GameModes.Context): GameModes.Result?
	if #ctx.Alive("blind") == 0 then
		return {
			Winners = survivorTeam(ctx),
			Title = "¡JUGGERNAUT DERROTADO!",
			Subtitle = "Los supervivientes lo han conseguido juntos.",
			Color = Color3.fromRGB(110, 220, 140),
		}
	elseif #ctx.Alive("survivor") == 0 then
		return juggernautWins(ctx, "Ningún superviviente ha resistido.")
	end
	return nil
end

function Juggernaut.OnTimeUp(ctx: GameModes.Context): GameModes.Result
	return Juggernaut.CheckWinner(ctx) or juggernautWins(ctx, "Se acabó el tiempo y sigue en pie.")
end

return Juggernaut
