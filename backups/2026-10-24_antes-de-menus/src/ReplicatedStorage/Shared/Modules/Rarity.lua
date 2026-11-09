--!strict
--[[
	Rarity
	Tipo: ModuleScript
	Ruta: ReplicatedStorage > Shared > Modules > Rarity

	Rarezas de habilidades, skins, emotes y armas. A mayor rareza, mejor el objeto.
	La usan la tienda (precios y probabilidades de los giros), los inventarios (color de
	las tarjetas) y el servidor (reembolso de duplicados).

	Card / Strip: claves de AssetIds.Images para el fondo de las tarjetas y botones.
]]

export type RarityInfo = {
	Id: string,
	Name: string,
	Order: number,
	Color: Color3,
	Card: string,
	Strip: string,
}

local Rarity = {}

Rarity.Order = { "Common", "Uncommon", "Rare", "Epic", "Legendary" }

Rarity.Info = {
	Common = { Id = "Common", Name = "Común", Order = 1, Color = Color3.fromRGB(176, 184, 204), Card = "CardSlate", Strip = "StripSlate" },
	Uncommon = { Id = "Uncommon", Name = "Poco común", Order = 2, Color = Color3.fromRGB(96, 214, 120), Card = "CardEmerald", Strip = "StripEmerald" },
	Rare = { Id = "Rare", Name = "Raro", Order = 3, Color = Color3.fromRGB(80, 150, 255), Card = "CardCobalt", Strip = "StripCobalt" },
	Epic = { Id = "Epic", Name = "Épico", Order = 4, Color = Color3.fromRGB(184, 110, 255), Card = "CardPlum", Strip = "StripPlum" },
	Legendary = { Id = "Legendary", Name = "Legendario", Order = 5, Color = Color3.fromRGB(255, 196, 56), Card = "CardGold", Strip = "StripGold" },
} :: { [string]: RarityInfo }

function Rarity.Get(id: string?): RarityInfo
	return Rarity.Info[id or "Common"] or Rarity.Info.Common
end

-- Ordena una lista de ids de mayor a menor rareza (y por nombre dentro de la misma).
function Rarity.Sort(list: { string }, lookup: (string) -> (string?, string?))
	table.sort(list, function(a, b)
		local rarityA, nameA = lookup(a)
		local rarityB, nameB = lookup(b)
		local orderA, orderB = Rarity.Get(rarityA).Order, Rarity.Get(rarityB).Order
		if orderA ~= orderB then
			return orderA > orderB
		end
		return (nameA or a) < (nameB or b)
	end)
end

return Rarity
