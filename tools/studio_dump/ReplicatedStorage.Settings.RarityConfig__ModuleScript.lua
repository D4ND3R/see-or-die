--!strict
--[[
	RarityConfig
	Tipo: ModuleScript
	Ruta: ReplicatedStorage > Settings > RarityConfig

	Rarezas de habilidades, skins, emotes y armas. A mayor rareza, mejor el objeto.
	La usan la tienda (precios y probabilidades de los giros), los inventarios (color de
	las tarjetas) y el servidor (reembolso de duplicados).

	Card / Strip: claves de AssetIds.Images para el fondo de las tarjetas y botones antiguos.
	StyleCard(tarjeta, rareza) colorea una tarjeta (la usan los inventarios y la tienda).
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
	Common = { Id = "Common", Name = "Common", Order = 1, Color = Color3.fromRGB(176, 184, 204), Card = "CardSlate", Strip = "StripSlate" },
	Uncommon = { Id = "Uncommon", Name = "Uncommon", Order = 2, Color = Color3.fromRGB(96, 214, 120), Card = "CardEmerald", Strip = "StripEmerald" },
	Rare = { Id = "Rare", Name = "Rare", Order = 3, Color = Color3.fromRGB(80, 150, 255), Card = "CardCobalt", Strip = "StripCobalt" },
	Epic = { Id = "Epic", Name = "Epic", Order = 4, Color = Color3.fromRGB(184, 110, 255), Card = "CardPlum", Strip = "StripPlum" },
	Legendary = { Id = "Legendary", Name = "Legendary", Order = 5, Color = Color3.fromRGB(255, 196, 56), Card = "CardGold", Strip = "StripGold" },
} :: { [string]: RarityInfo }

function Rarity.Get(id: string?): RarityInfo
	return Rarity.Info[id or "Common"] or Rarity.Info.Common
end

local DEFAULT_CARD_STROKE = Color3.fromRGB(255, 196, 140)

-- Colorea una tarjeta según la rareza (id nil = hueco vacío).
--   Tarjetas del estilo de los paneles de menú (atributo "Styled"): borde y sombra
--   (RarityBar) del color de la rareza y su nombre en la etiqueta Tag.
--   Tarjetas antiguas (imagen del pack): cambia la imagen por la de la rareza.
function Rarity.StyleCard(card: Instance, id: string?)
	local info = Rarity.Get(id)
	local bar = card:FindFirstChild("RarityBar")
	if bar and bar:IsA("GuiObject") then
		bar.BackgroundColor3 = info.Color
		bar.Visible = id ~= nil
	end
	local tag = card:FindFirstChild("Tag")
	if tag and tag:IsA("TextLabel") then
		tag.Text = if id then string.upper(info.Name) else ""
		tag.TextColor3 = info.Color
	end
	if card:GetAttribute("Styled") == true then
		local stroke = card:FindFirstChildOfClass("UIStroke")
		if stroke then
			stroke.Color = if id then info.Color else DEFAULT_CARD_STROKE
		end
	elseif card:IsA("ImageLabel") or card:IsA("ImageButton") then
		local AssetIds = require(script.Parent:WaitForChild("AssetIds")) :: any
		local imageCard = card :: any
		imageCard.Image = AssetIds.Images[if id then info.Card else "CardCream"] or imageCard.Image
	end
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
