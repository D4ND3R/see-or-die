--!strict
--[[
	EmoteService
	Tipo: ModuleScript (servidor)
	Ruta: ServerScriptService > Server > Modules > EmoteService

	Los emotes son Animations (Shared > Animations > Emotes). Quien baila lo reproduce al
	momento con su Animator (EmotesClient → AnimatorModule) y el track se replica solo a los
	demás. Además avisa aquí; este servicio comprueba que tiene ese emote y lo marca en su
	personaje:
	  atributos EmoteClip (ruta de la Animation), EmoteSpeed y EmoteStamp (cada emote nuevo)
	Al borrar EmoteClip (emote cortado aquí), AnimatorModule para el track en su cliente.
	Los muñecos AnimatedNPC sí se animan con estos atributos en cada cliente.

	EmoteRemote (RemoteEvent, cliente → servidor):
	  ("Play", emoteId)   · ("Stop")
	Se puede bailar caminando. Al morir, recibir daño, sacar un arma, quedar congelado,
	aturdido o en ragdoll, el emote se quita también aquí (saltar lo corta el cliente).
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

assert(RunService:IsServer(), "EmoteService solo funciona en el servidor")

local EmotesConfig = require(ReplicatedStorage:WaitForChild("Settings"):WaitForChild("EmotesConfig")) :: any
local DataService = require(script.Parent:WaitForChild("DataService"))
local AnimationSpec = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Modules"):WaitForChild("AnimationSpec"))
local EmoteRemote = ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Remotes"):WaitForChild("EmoteRemote") :: RemoteEvent

local EmoteService = {}

local started = false

local function clear(character: Model?)
	if character and character:GetAttribute("EmoteClip") ~= nil then
		character:SetAttribute("EmoteClip", nil)
		character:SetAttribute("EmoteSpeed", nil)
	end
end

local function canEmote(character: Model): boolean
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if not humanoid or humanoid.Health <= 0 or character:FindFirstChildOfClass("Tool") then
		return false
	end
	local stunned = character:GetAttribute("StunnedUntil")
	if type(stunned) == "number" and workspace:GetServerTimeNow() < stunned then
		return false
	end
	return character:GetAttribute("Frozen") ~= true
		and character:GetAttribute("MovementLocked") ~= true
		and character:GetAttribute("Ragdoll") ~= true
end

local function watchCharacter(character: Model)
	character.ChildAdded:Connect(function(child)
		if child:IsA("Tool") then
			clear(character)
		end
	end)
	local humanoid = character:WaitForChild("Humanoid", 10)
	if humanoid and humanoid:IsA("Humanoid") then
		humanoid.Died:Connect(function()
			clear(character)
		end)
		-- Recibir daño corta el emote
		local lastHealth = humanoid.Health
		humanoid.HealthChanged:Connect(function(health)
			if health < lastHealth - 0.01 then
				clear(character)
			end
			lastHealth = health
		end)
	end
	for _, attribute in { "Frozen", "MovementLocked", "StunnedUntil", "Ragdoll" } do
		character:GetAttributeChangedSignal(attribute):Connect(function()
			if not canEmote(character) then
				clear(character)
			end
		end)
	end
end

function EmoteService.Start()
	if started then
		return
	end
	started = true
	EmoteRemote.OnServerEvent:Connect(function(player: Player, action: unknown, emoteId: unknown)
		local character = player.Character
		if not character then
			return
		end
		if action == "Stop" then
			clear(character)
			return
		end
		if action ~= "Play" or type(emoteId) ~= "string" then
			return
		end
		local emote = EmotesConfig.Emotes[emoteId]
		if not emote or not DataService.Owns(player, "Emotes", emoteId) or not canEmote(character) then
			return
		end
		-- Texto (atributo): ruta del clip o rbxassetid (AnimationSpec.Key)
		character:SetAttribute("EmoteClip", AnimationSpec.Key(emote.Clip))
		character:SetAttribute("EmoteSpeed", emote.Speed or 1)
		character:SetAttribute("EmoteStamp", workspace:GetServerTimeNow())
	end)
	local function onPlayer(player: Player)
		player.CharacterAdded:Connect(watchCharacter)
		if player.Character then
			task.spawn(watchCharacter, player.Character)
		end
	end
	Players.PlayerAdded:Connect(onPlayer)
	for _, player in Players:GetPlayers() do
		onPlayer(player)
	end
end

return EmoteService
