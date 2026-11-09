--!strict
--[[
	SkinsConfig
	Tipo: ModuleScript
	Ruta: ReplicatedStorage > Settings > SkinsConfig

	Skins de armas. Una skin vale para TODAS las armas: si equipas "Salchicha", cualquier
	arma que lleves sale en su versión salchicha. Las aplica SkinApplier (en el servidor,
	sobre la Tool que recibe el jugador) y se eligen en el inventario de armas.

	"Default" es el aspecto original de cada arma y lo tiene todo el mundo. El resto se
	consigue con los giros de skins o en la tienda diaria (VipGold: solo con el pase VIP).

	Style:
	  "Recolor"  cambia color/material de todas las piezas (+ efecto opcional)
	  "Rainbow"  como Recolor, pero el color va cambiando (lo anima cada cliente)
	  "Sausage"  sustituye la forma del arma por una salchicha del mismo tamaño
	Effect: "Sparkles" | "Fire" | "Particles" (textura ParticleTexture de AssetIds.VfxTextures)

	PLACEHOLDER: no hay iconos propios de skins; el inventario y la tienda muestran el icono
	del arma teñido con Swatch.
]]

export type SkinSettings = {
	Name: string,
	Description: string,
	Rarity: string,
	Order: number,
	Style: string,
	Swatch: Color3, -- color para la interfaz
	Color: Color3?,
	Material: Enum.Material?,
	Transparency: number?,
	Reflectance: number?,
	Effect: string?,
	ParticleTexture: string?,
	ParticleColor: Color3?,
	Exclusive: string?, -- "VIP": solo con ese pase (no sale en giros ni en la tienda)
	StarterOwned: boolean?,
}

local SkinsConfig: { [string]: SkinSettings } = {
	Default = {
		Name = "Original",
		Description = "Each weapon's classic look.",
		Rarity = "Common",
		Order = 0,
		Style = "None",
		Swatch = Color3.fromRGB(200, 200, 210),
		StarterOwned = true,
	},
	Wood = {
		Name = "Wood",
		Description = "Hand-carved.",
		Rarity = "Common",
		Order = 1,
		Style = "Recolor",
		Swatch = Color3.fromRGB(160, 110, 70),
		Color = Color3.fromRGB(160, 110, 70),
		Material = Enum.Material.Wood,
	},
	Charcoal = {
		Name = "Coal",
		Description = "As black as the Blind's night.",
		Rarity = "Common",
		Order = 2,
		Style = "Recolor",
		Swatch = Color3.fromRGB(55, 58, 66),
		Color = Color3.fromRGB(55, 58, 66),
		Material = Enum.Material.Slate,
	},
	Ice = {
		Name = "Ice",
		Description = "Cold to the touch.",
		Rarity = "Uncommon",
		Order = 3,
		Style = "Recolor",
		Swatch = Color3.fromRGB(150, 220, 255),
		Color = Color3.fromRGB(150, 220, 255),
		Material = Enum.Material.Ice,
		Transparency = 0.15,
	},
	Bubblegum = {
		Name = "Bubblegum",
		Description = "Pink, sweet and sticky.",
		Rarity = "Uncommon",
		Order = 4,
		Style = "Recolor",
		Swatch = Color3.fromRGB(255, 130, 200),
		Color = Color3.fromRGB(255, 130, 200),
		Material = Enum.Material.SmoothPlastic,
		Effect = "Particles",
		ParticleTexture = "heart",
		ParticleColor = Color3.fromRGB(255, 170, 220),
	},
	Neon = {
		Name = "Neon",
		Description = "Glows in the dark.",
		Rarity = "Rare",
		Order = 5,
		Style = "Recolor",
		Swatch = Color3.fromRGB(60, 240, 255),
		Color = Color3.fromRGB(60, 240, 255),
		Material = Enum.Material.Neon,
	},
	Lava = {
		Name = "Lava",
		Description = "Fresh out of the volcano.",
		Rarity = "Rare",
		Order = 6,
		Style = "Recolor",
		Swatch = Color3.fromRGB(255, 110, 30),
		Color = Color3.fromRGB(255, 110, 30),
		Material = Enum.Material.Neon,
		Effect = "Fire",
	},
	Sausage = {
		Name = "Sausage",
		Description = "Your weapon, but as a sausage. With mustard.",
		Rarity = "Epic",
		Order = 7,
		Style = "Sausage",
		Swatch = Color3.fromRGB(196, 92, 70),
		Color = Color3.fromRGB(196, 92, 70),
		Material = Enum.Material.SmoothPlastic,
	},
	Galaxy = {
		Name = "Galaxy",
		Description = "A little piece of the universe.",
		Rarity = "Epic",
		Order = 8,
		Style = "Recolor",
		Swatch = Color3.fromRGB(120, 70, 220),
		Color = Color3.fromRGB(120, 70, 220),
		Material = Enum.Material.ForceField,
		Effect = "Particles",
		ParticleTexture = "star",
		ParticleColor = Color3.fromRGB(200, 170, 255),
	},
	Gold = {
		Name = "Gold",
		Description = "For those who have already won it all.",
		Rarity = "Legendary",
		Order = 9,
		Style = "Recolor",
		Swatch = Color3.fromRGB(255, 200, 60),
		Color = Color3.fromRGB(255, 200, 60),
		Material = Enum.Material.Metal,
		Reflectance = 0.25,
		Effect = "Sparkles",
	},
	Diamond = {
		Name = "Diamond",
		Description = "Hard and shiny.",
		Rarity = "Legendary",
		Order = 10,
		Style = "Recolor",
		Swatch = Color3.fromRGB(120, 235, 255),
		Color = Color3.fromRGB(120, 235, 255),
		Material = Enum.Material.Glass,
		Transparency = 0.25,
		Effect = "Particles",
		ParticleTexture = "diamonds",
		ParticleColor = Color3.fromRGB(200, 250, 255),
	},
	Rainbow = {
		Name = "Rainbow",
		Description = "Never stops changing color.",
		Rarity = "Legendary",
		Order = 11,
		Style = "Rainbow",
		Swatch = Color3.fromRGB(255, 90, 160),
		Color = Color3.fromRGB(255, 90, 90),
		Material = Enum.Material.Neon,
	},
	VipGold = {
		Name = "Golden VIP",
		Description = "Exclusive to the VIP pass.",
		Rarity = "Legendary",
		Order = 12,
		Style = "Recolor",
		Swatch = Color3.fromRGB(255, 215, 90),
		Color = Color3.fromRGB(255, 215, 90),
		Material = Enum.Material.Neon,
		Effect = "Particles",
		ParticleTexture = "sparkle",
		ParticleColor = Color3.fromRGB(255, 235, 150),
		Exclusive = "VIP",
	},
}

return SkinsConfig
