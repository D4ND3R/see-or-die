--!strict
--[[
	Rey
	Un jugador al azar es el rey, y el rey es ciego. Nadie hace daño ni lleva armas: los
	aspirantes atrapan con un clic (CatchService) y quien atrapa al rey le roba la corona
	(y pasa a ser el rey ciego). Tras robarla, el nuevo rey es inmune unos segundos.
	  · Gana quien sea rey cuando se acaba el tiempo.
	Si alguien muere (caída al vacío), vuelve al mapa con su mismo papel.

	La corona es ReplicatedStorage > Assets > Crown (editable en Studio).
]]

local Players = game:GetService("Players")
local ServerScriptService = game:GetService("ServerScriptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameModes = require(script.Parent)
local Modules = ServerScriptService.Server.Modules
local NoiseService = require(Modules.NoiseService)
local EffectService = require(Modules.EffectService)
local RoundStats = require(Modules.RoundStats)

local KING_SPEED = 1.15
local STEAL_IMMUNITY = 3
local CROWN_NAME = "KingCrown"

local King = {}

local function crownTemplate(): Instance?
	local assets = ReplicatedStorage:FindFirstChild("Assets")
	return assets and assets:FindFirstChild("Crown")
end

local function removeCrown(player: Player)
	local character = player.Character
	local crown = character and character:FindFirstChild(CROWN_NAME)
	if crown then
		crown:Destroy()
	end
end

-- La corona va soldada a la cabeza; si no existe la plantilla, una pieza dorada simple
local function giveCrown(player: Player)
	removeCrown(player)
	local character = player.Character
	local head = character and character:FindFirstChild("Head")
	if not character or not head or not head:IsA("BasePart") then
		return
	end
	local template = crownTemplate()
	local crown: Instance
	if template then
		crown = template:Clone()
	else
		local part = Instance.new("Part")
		part.Size = Vector3.new(1.6, 0.6, 1.6)
		part.Color = Color3.fromRGB(255, 200, 40)
		part.Material = Enum.Material.Neon
		crown = part
	end
	crown.Name = CROWN_NAME
	local primary: BasePart? = nil
	if crown:IsA("BasePart") then
		primary = crown
	elseif crown:IsA("Model") then
		primary = crown.PrimaryPart or crown:FindFirstChildWhichIsA("BasePart", true)
	end
	if not primary then
		crown:Destroy()
		return
	end
	local primaryPart = primary :: BasePart
	-- Encima de la cabeza y siempre derecha: solo el giro horizontal de la cabeza (si la
	-- plantilla tuviera el pivote girado, la corona saldría tumbada)
	local _, yaw, _ = head.CFrame:ToOrientation()
	-- Apoyada sobre la cabeza según su alto (la corona es un MeshPart; si fuera un modelo, su caja)
	local height = if crown:IsA("Model") then crown:GetExtentsSize().Y else primaryPart.Size.Y
	local offset = CFrame.new(head.Position + Vector3.new(0, head.Size.Y / 2 + height / 2 - 0.08, 0)) * CFrame.Angles(0, yaw, 0)
	if crown:IsA("Model") then
		-- Con PrimaryPart el pivote sale de su PivotOffset: se endereza (sin el giro de la pieza)
		primaryPart.PivotOffset = primaryPart.CFrame:ToObjectSpace(CFrame.new(primaryPart.Position))
		crown:PivotTo(offset)
	else
		primaryPart.CFrame = offset
	end
	for _, item in crown:GetDescendants() do
		if item:IsA("BasePart") then
			item.Anchored = false
			item.CanCollide = false
			item.Massless = true
			if item ~= primaryPart then
				local inner = Instance.new("WeldConstraint")
				inner.Part0 = primaryPart
				inner.Part1 = item
				inner.Parent = item
			end
		end
	end
	primaryPart.Anchored = false
	primaryPart.CanCollide = false
	primaryPart.Massless = true
	local weld = Instance.new("WeldConstraint")
	weld.Part0 = head
	weld.Part1 = primaryPart
	weld.Parent = primaryPart
	local highlight = Instance.new("Highlight")
	highlight.FillColor = Color3.fromRGB(255, 205, 60)
	highlight.OutlineColor = Color3.fromRGB(255, 240, 160)
	highlight.FillTransparency = 0.3
	highlight.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
	highlight.Parent = crown
	crown.Parent = character
end

local function makeKing(ctx: GameModes.Context, player: Player, previous: Player?)
	if previous and previous.Parent == Players then
		removeCrown(previous)
		ctx.SetRole(previous, "survivor", "Challenger", 1)
		RoundStats.SetKing(previous, false)
	end
	ctx.Data.King = player
	ctx.Data.KingSince = os.clock()
	ctx.SetRole(player, "blind", "King", KING_SPEED)
	RoundStats.SetKing(player, true)
	giveCrown(player)
	workspace:SetAttribute("KingUserId", player.UserId)
end

function King.Setup(ctx: GameModes.Context)
	local order = GameModes.Shuffle(ctx.Players, ctx.Random)
	for index, player in order do
		ctx.SetRole(player, "survivor", "Challenger", 1)
		ctx.StripWeapons(player) -- sin arma: los aspirantes atrapan con un clic (CatchService)
		ctx.Teleport(player, ctx.SpawnFor("Spread", index))
	end
	if order[1] then
		-- Espera a que llegue al mapa para soldarle la corona en su sitio
		task.delay(0.6, function()
			if ctx.Data.King == nil and order[1].Parent == Players then
				makeKing(ctx, order[1], nil)
			end
		end)
		ctx.SetRole(order[1], "blind", "King", KING_SPEED)
	end
end

-- Nadie hace daño: entre jugadores en partida solo hay empujones
function King.Rule(_ctx: GameModes.Context, attacker: Player?, target: Player): string
	if target:GetAttribute("Status") ~= "game" then
		return "none"
	end
	if attacker and (attacker == target or attacker:GetAttribute("Status") ~= "game") then
		return "none"
	end
	return "push"
end

function King.OnHit(ctx: GameModes.Context, attacker: Player?, target: Player?, _info: any, result: string)
	if result ~= "push" or not attacker or not target or target ~= ctx.Data.King or attacker == target then
		return
	end
	if os.clock() - (ctx.Data.KingSince or 0) < STEAL_IMMUNITY then
		return
	end
	makeKing(ctx, attacker, target)
	local character = attacker.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if root and root:IsA("BasePart") then
		NoiseService.Emit("CrownSteal", root.Position, attacker, { IncludeSource = true })
		EffectService.Play("CrownSteal", root.Position)
	end
	ctx.Announce(nil, ("%s stole the crown!"):format(attacker.DisplayName), "IconCrown")
end

-- Caídas: vuelve con el mismo papel (el rey conserva la corona)
function King.OnKilled(ctx: GameModes.Context, _killer: Player?, victim: Player): boolean
	task.delay(2, function()
		ctx.Respawn(victim, function(_character)
			ctx.Teleport(victim, ctx.SpawnFor("Spread", ctx.Random:NextInteger(1, 8)))
			if ctx.Data.King == victim then
				task.delay(0.6, function()
					if ctx.Data.King == victim then
						giveCrown(victim)
					end
				end)
			end
		end)
	end)
	return true
end

-- Caer al vacío no mata: vuelve al mapa (el rey conserva la corona)
function King.Rescue(ctx: GameModes.Context, _player: Player): CFrame
	return ctx.SpawnFor("Spread", ctx.Random:NextInteger(1, 8))
end

-- Sigue en la partida (aunque esté reapareciendo tras caerse)
local function inMatch(player: Player): boolean
	return player.Parent == Players and player:GetAttribute("Status") == "game"
end

function King.CheckWinner(ctx: GameModes.Context): GameModes.Result?
	local king = ctx.Data.King
	if king and not inMatch(king) then
		-- El rey se fue (del juego o al lobby): la corona pasa a otro al azar
		removeCrown(king)
		local alive = ctx.Alive(nil)
		if #alive > 0 then
			makeKing(ctx, alive[ctx.Random:NextInteger(1, #alive)], nil)
		else
			ctx.Data.King = nil
		end
	end
	-- Si solo queda uno en la partida, se acaba: es el rey
	if ctx.Solo then
		return nil
	end
	local remaining: { Player } = {}
	for _, player in ctx.Players do
		if inMatch(player) then
			table.insert(remaining, player)
		end
	end
	if #remaining == 1 and #ctx.Players > 1 then
		return {
			Winners = remaining,
			Title = ("%s IS THE KING!"):format(string.upper(remaining[1].DisplayName)),
			Subtitle = "Everyone else has left.",
			Color = Color3.fromRGB(255, 205, 60),
		}
	elseif #remaining == 0 then
		return { Winners = {}, Title = "NO KING", Draw = true }
	end
	return nil
end

function King.OnTimeUp(ctx: GameModes.Context): GameModes.Result
	local king = ctx.Data.King
	if king and inMatch(king) then
		return {
			Winners = { king },
			Title = ("%s IS THE KING!"):format(string.upper(king.DisplayName)),
			Subtitle = "Finished with the crown.",
			Color = Color3.fromRGB(255, 205, 60),
		}
	end
	return { Winners = {}, Title = "NO KING", Draw = true }
end

function King.Cleanup(ctx: GameModes.Context)
	for _, player in ctx.Players do
		removeCrown(player)
	end
	workspace:SetAttribute("KingUserId", nil)
end

return King
