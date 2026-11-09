--!strict
--[[
	EmotesConfig
	Tipo: ModuleScript
	Ruta: ReplicatedStorage > Shared > Modules > EmotesConfig

	Emotes. Se equipan en la rueda (sección Emotes del menú) y se usan con G: sale la
	rueda y eliges uno. Sin pase hay una rueda de 4; con el pase "Doble capacidad de
	emotes" hay dos ruedas (8 emotes) que se cambian con las flechas de abajo.

	Animation: animaciones R6 de Roblox (creador "Roblox"): se pueden usar en cualquier
	experiencia y se replican solas. Pack = "EmotePack": los da el pase "Pack de emotes".
	Placeholder = true: falta la animación (pásame el ID y se activa); no salen en la tienda.

	El emote se corta al moverte, saltar o atacar.
]]

export type EmoteSettings = {
	Name: string,
	Rarity: string,
	Order: number,
	Animation: string,
	Looped: boolean,
	Speed: number?,
	Icon: string,
	StarterOwned: boolean?,
	Pack: string?,
	Placeholder: boolean?,
}

local EmotesConfig = {}

EmotesConfig.WheelSize = 4
EmotesConfig.Wheels = 1
EmotesConfig.WheelsWithPass = 2 -- pase "Doble capacidad de emotes"
EmotesConfig.ToggleKey = Enum.KeyCode.G
EmotesConfig.GamepadKey = Enum.KeyCode.DPadDown

EmotesConfig.Emotes = {
	Wave = { Name = "Saludar", Rarity = "Common", Order = 1, Animation = "rbxassetid://128777973", Looped = false, Icon = "IconEmote", StarterOwned = true },
	Point = { Name = "Señalar", Rarity = "Common", Order = 2, Animation = "rbxassetid://128853357", Looped = false, Icon = "IconEmote", StarterOwned = true },
	Laugh = { Name = "Reír", Rarity = "Common", Order = 3, Animation = "rbxassetid://129423131", Looped = false, Icon = "IconEmote", StarterOwned = true },
	Cheer = { Name = "Animar", Rarity = "Common", Order = 4, Animation = "rbxassetid://129423030", Looped = false, Icon = "IconEmote", StarterOwned = true },
	Dance1 = { Name = "Baile clásico", Rarity = "Uncommon", Order = 5, Animation = "rbxassetid://182435998", Looped = true, Icon = "IconStar" },
	Dance2 = { Name = "Baile robot", Rarity = "Uncommon", Order = 6, Animation = "rbxassetid://182436842", Looped = true, Icon = "IconStar" },
	Dance3 = { Name = "Baile disco", Rarity = "Rare", Order = 7, Animation = "rbxassetid://182436935", Looped = true, Icon = "IconStar" },
	Dance1B = { Name = "Baile clásico II", Rarity = "Rare", Order = 8, Animation = "rbxassetid://182491037", Looped = true, Icon = "IconStar" },
	Dance2B = { Name = "Baile robot II", Rarity = "Rare", Order = 9, Animation = "rbxassetid://182491248", Looped = true, Icon = "IconStar" },
	Dance1C = { Name = "Baile clásico III", Rarity = "Epic", Order = 10, Animation = "rbxassetid://182491065", Looped = true, Icon = "IconStar", Pack = "EmotePack" },
	Dance2C = { Name = "Baile robot III", Rarity = "Epic", Order = 11, Animation = "rbxassetid://182491277", Looped = true, Icon = "IconStar", Pack = "EmotePack" },
	Dance3B = { Name = "Baile disco II", Rarity = "Epic", Order = 12, Animation = "rbxassetid://182491368", Looped = true, Icon = "IconStar", Pack = "EmotePack" },
	Dance3C = { Name = "Baile disco III", Rarity = "Legendary", Order = 13, Animation = "rbxassetid://182491423", Looped = true, Icon = "IconStar", Pack = "EmotePack" },
	-- PLACEHOLDERS: faltan las animaciones (R6, subidas por el dueño del juego)
	Flex = { Name = "Presumir", Rarity = "Rare", Order = 20, Animation = "", Looped = false, Icon = "IconArm", Placeholder = true },
	Sit = { Name = "Sentarse", Rarity = "Uncommon", Order = 21, Animation = "", Looped = true, Icon = "IconPlayer", Placeholder = true },
	Spin = { Name = "Girar", Rarity = "Epic", Order = 22, Animation = "", Looped = true, Icon = "IconWheel", Placeholder = true },
} :: { [string]: EmoteSettings }

-- Huecos totales de la rueda para quien tiene (o no) el pase.
function EmotesConfig.SlotsFor(hasPass: boolean): number
	return EmotesConfig.WheelSize * (if hasPass then EmotesConfig.WheelsWithPass else EmotesConfig.Wheels)
end

return EmotesConfig
