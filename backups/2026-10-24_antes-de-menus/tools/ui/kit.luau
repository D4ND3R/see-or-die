--[[
	kit.luau
	Utilidades comunes de los constructores de interfaz (build_ui*.luau y
	tools/world/build_world.luau). Devuelve una función: makeKit(ids, rebuild, log) -> kit.

	  ids      contenido de assets/asset-ids.json
	  rebuild  { [nombre] = true }: elementos que se regeneran aunque ya existan
	  log      lista donde se apunta lo que se crea o se salta

	Estilo del juego: Luckiest Guy para títulos, Fredoka One para el resto, texto blanco con
	contorno azul oscuro, tarjetas y paneles del pack ECHO.
]]

return function(ids, rebuild: { [string]: boolean }, log: { string })
	local StarterGui = game:GetService("StarterGui")

	local kit = {}
	kit.DARK = Color3.fromRGB(22, 26, 58)
	kit.CREAM_TEXT = Color3.fromRGB(38, 48, 98)
	kit.MUTED_TEXT = Color3.fromRGB(90, 100, 140)
	kit.GOLD = Color3.fromRGB(255, 214, 64)
	kit.rebuild = rebuild
	kit.log = log

	function kit.img(name: string): string
		local id = ids.images[name]
		assert(id, "Falta la imagen " .. name)
		return "rbxassetid://" .. tostring(id)
	end

	function kit.vfxTexture(name: string): number
		local id = ids.vfxTextures[name]
		assert(id, "Falta la textura " .. name)
		return id
	end

	function kit.make(className: string, props: { [string]: any }, children: { Instance }?): Instance
		local instance = Instance.new(className)
		for key, value in props do
			if key ~= "Parent" then
				(instance :: any)[key] = value
			end
		end
		for _, child in children or {} do
			child.Parent = instance
		end
		if props.Parent then
			instance.Parent = props.Parent
		end
		return instance
	end
	local make = kit.make

	function kit.corner(scale: number, offset: number?): Instance
		return make("UICorner", { CornerRadius = UDim.new(scale, offset or 0) })
	end

	function kit.stroke(color: Color3, thickness: number, transparency: number?): Instance
		return make("UIStroke", {
			Color = color,
			Thickness = thickness,
			Transparency = transparency or 0,
			ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual,
		})
	end

	-- Borde alrededor de la caja (no del texto)
	function kit.border(color: Color3, thickness: number, transparency: number?): Instance
		return make("UIStroke", {
			Color = color,
			Thickness = thickness,
			Transparency = transparency or 0,
			ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
		})
	end

	function kit.aspect(ratio: number, dominant: Enum.DominantAxis?): Instance
		return make("UIAspectRatioConstraint", { AspectRatio = ratio, DominantAxis = dominant or Enum.DominantAxis.Width })
	end

	function kit.padding(all: number): Instance
		return make("UIPadding", {
			PaddingTop = UDim.new(0, all),
			PaddingBottom = UDim.new(0, all),
			PaddingLeft = UDim.new(0, all),
			PaddingRight = UDim.new(0, all),
		})
	end

	function kit.list(direction: Enum.FillDirection, padding: number, horizontal: Enum.HorizontalAlignment?, vertical: Enum.VerticalAlignment?): Instance
		return make("UIListLayout", {
			FillDirection = direction,
			Padding = UDim.new(0, padding),
			HorizontalAlignment = horizontal or Enum.HorizontalAlignment.Center,
			VerticalAlignment = vertical or Enum.VerticalAlignment.Center,
			SortOrder = Enum.SortOrder.LayoutOrder,
		})
	end

	function kit.grid(cellSize: UDim2, padding: UDim2): Instance
		return make("UIGridLayout", {
			CellSize = cellSize,
			CellPadding = padding,
			HorizontalAlignment = Enum.HorizontalAlignment.Center,
			SortOrder = Enum.SortOrder.LayoutOrder,
		})
	end

	-- Texto con contorno oscuro, estilo dibujos
	function kit.label(name: string, props: { [string]: any }): Instance
		local base = {
			Name = name,
			BackgroundTransparency = 1,
			Font = Enum.Font.FredokaOne,
			TextColor3 = Color3.new(1, 1, 1),
			TextScaled = true,
			Text = "",
		}
		for key, value in props do
			base[key] = value
		end
		local strokeThickness = props.StrokeThickness
		base.StrokeThickness = nil
		local maxSize = props.MaxTextSize
		base.MaxTextSize = nil
		local children = {}
		if strokeThickness ~= false then
			table.insert(children, kit.stroke(kit.DARK, if type(strokeThickness) == "number" then strokeThickness else 2))
		end
		if maxSize then
			table.insert(children, make("UITextSizeConstraint", { MaxTextSize = maxSize }))
		end
		return make("TextLabel", base, children)
	end
	local label = kit.label

	-- Etiqueta de tecla (cuadradito oscuro con borde blanco)
	function kit.keyBadge(text: string, size: number): Instance
		return label("Key", {
			Position = UDim2.fromOffset(-6, -6),
			Size = UDim2.fromOffset(size, size),
			BackgroundTransparency = 0,
			BackgroundColor3 = kit.DARK,
			Text = text,
			StrokeThickness = false,
			ZIndex = 6,
		}) :: TextLabel
	end

	function kit.finishKey(key: Instance)
		kit.corner(0.3).Parent = key
		kit.border(Color3.new(1, 1, 1), 1.5).Parent = key
	end

	function kit.icon(name: string, imageKey: string?, props: { [string]: any }?): Instance
		local base = {
			Name = name,
			BackgroundTransparency = 1,
			Image = if imageKey then kit.img(imageKey) else "",
			ScaleType = Enum.ScaleType.Fit,
		}
		for key, value in props or {} do
			base[key] = value
		end
		return make("ImageLabel", base)
	end

	-- ScreenGui nuevo en StarterGui; nil si ya existe y no está en rebuild
	function kit.screenGui(name: string, props: { [string]: any }): ScreenGui?
		local existing = StarterGui:FindFirstChild(name)
		if existing then
			if not rebuild[name] then
				table.insert(log, "SKIP    StarterGui." .. name .. " (ya existe)")
				return nil
			end
			existing:Destroy()
		end
		local base = {
			Name = name,
			ResetOnSpawn = false,
			ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		}
		for key, value in props do
			base[key] = value
		end
		table.insert(log, "CREATED StarterGui." .. name)
		return make("ScreenGui", base) :: ScreenGui
	end

	-- Panel del pack (4:3) con título en la cabecera y botón de cerrar.
	-- Zona de contenido (crema): Position (0.05, 0.37) · Size (0.9, 0.51)
	function kit.panel(parent: Instance, imageKey: string, titleText: string, maxSize: Vector2?): Instance
		return make("ImageLabel", {
			Name = "Panel",
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.52),
			Size = UDim2.fromScale(0.74, 0.84),
			BackgroundTransparency = 1,
			Image = kit.img(imageKey),
			Visible = false,
			Parent = parent,
		}, {
			kit.aspect(4 / 3, Enum.DominantAxis.Height),
			make("UISizeConstraint", { MaxSize = maxSize or Vector2.new(940, 705), MinSize = Vector2.new(440, 330) }),
			label("Title", {
				Position = UDim2.fromScale(0.27, 0.15),
				Size = UDim2.fromScale(0.5, 0.14),
				Font = Enum.Font.LuckiestGuy,
				Text = titleText,
				TextXAlignment = Enum.TextXAlignment.Left,
				StrokeThickness = 3,
			}),
			make("ImageButton", {
				Name = "Close",
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(0.925, 0.215),
				Size = UDim2.fromScale(0.085, 0.085),
				BackgroundTransparency = 1,
				Image = kit.img("IconClose"),
				AutoButtonColor = false,
				ZIndex = 5,
			}, { kit.aspect(1) }),
		})
	end

	-- Aviso de una línea (Icon + Text) dentro de un panel
	function kit.notice(parent: Instance, position: UDim2, size: UDim2): Instance
		return make("Frame", {
			Name = "Notice",
			Position = position,
			Size = size,
			BackgroundTransparency = 1,
			Parent = parent,
		}, {
			make("ImageLabel", {
				Name = "Icon",
				Size = UDim2.fromScale(1, 1),
				BackgroundTransparency = 1,
				Image = kit.img("IconInfo"),
			}, { kit.aspect(1, Enum.DominantAxis.Height) }),
			label("Text", {
				Position = UDim2.new(0, 34, 0, 0),
				Size = UDim2.new(1, -34, 1, 0),
				Text = "",
				TextColor3 = Color3.fromRGB(60, 70, 115),
				TextXAlignment = Enum.TextXAlignment.Left,
				StrokeThickness = false,
			}),
		})
	end

	-- Pestaña con forma de tira del pack
	function kit.tab(name: string, order: number, imageKey: string, text: string, iconKey: string?): Instance
		local children: { Instance } = {
			kit.aspect(3, Enum.DominantAxis.Height),
			label("Label", {
				Position = UDim2.fromScale(if iconKey then 0.3 else 0.08, 0.2),
				Size = UDim2.fromScale(if iconKey then 0.64 else 0.84, 0.6),
				Font = Enum.Font.LuckiestGuy,
				Text = text,
			}),
		}
		if iconKey then
			table.insert(children, kit.icon("Icon", iconKey, {
				AnchorPoint = Vector2.new(0, 0.5),
				Position = UDim2.fromScale(0.05, 0.5),
				Size = UDim2.fromScale(0.24, 0.9),
			}))
		end
		return make("ImageButton", {
			Name = name,
			LayoutOrder = order,
			Size = UDim2.fromScale(0.19, 1),
			BackgroundTransparency = 1,
			Image = kit.img(imageKey),
			AutoButtonColor = false,
		}, children)
	end

	-- Botón alargado con icono a la izquierda y texto (EQUIPAR, precios...)
	function kit.stripButton(name: string, imageKey: string, iconKey: string?, text: string, props: { [string]: any }?): Instance
		local base = {
			Name = name,
			BackgroundTransparency = 1,
			Image = kit.img(imageKey),
			AutoButtonColor = false,
			ScaleType = Enum.ScaleType.Fit,
		}
		for key, value in props or {} do
			base[key] = value
		end
		-- LabelLeft: dónde empieza el texto (las tiras con dibujo propio, como ButtonConfirm)
		local labelLeft = base.LabelLeft or (if iconKey then 0.33 else 0.08)
		base.LabelLeft = nil
		local children: { Instance } = {
			label(if iconKey then "Amount" else "Label", {
				Position = UDim2.fromScale(labelLeft, 0.2),
				Size = UDim2.fromScale(0.92 - labelLeft, 0.6),
				Font = Enum.Font.LuckiestGuy,
				Text = text,
				ZIndex = 3,
			}),
		}
		if iconKey then
			table.insert(children, kit.icon("Icon", iconKey, {
				AnchorPoint = Vector2.new(0, 0.5),
				Position = UDim2.fromScale(0.08, 0.5),
				Size = UDim2.fromScale(0.22, 0.78),
				ZIndex = 3,
			}))
		end
		return make("ImageButton", base, children)
	end

	-- Tarjeta cuadrada de objeto (habilidad, arma, skin, emote)
	function kit.itemCard(name: string): Instance
		return make("ImageButton", {
			Name = name,
			Size = UDim2.fromOffset(100, 100),
			BackgroundTransparency = 1,
			Image = kit.img("CardCream"),
			AutoButtonColor = false,
			Visible = false,
		}, {
			make("ImageLabel", {
				Name = "Icon",
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(0.5, 0.4),
				Size = UDim2.fromScale(0.55, 0.55),
				BackgroundTransparency = 1,
				ScaleType = Enum.ScaleType.Fit,
				ZIndex = 2,
			}),
			label("Name", {
				AnchorPoint = Vector2.new(0.5, 1),
				Position = UDim2.fromScale(0.5, 0.9),
				Size = UDim2.fromScale(0.82, 0.2),
				ZIndex = 3,
				StrokeThickness = 1.5,
			}),
			make("Frame", {
				Name = "RarityBar",
				AnchorPoint = Vector2.new(0.5, 1),
				Position = UDim2.fromScale(0.5, 0.97),
				Size = UDim2.fromScale(0.5, 0.05),
				BackgroundColor3 = Color3.new(1, 1, 1),
				BorderSizePixel = 0,
				ZIndex = 3,
			}, { kit.corner(1) }),
			make("ImageLabel", {
				Name = "Equipped",
				AnchorPoint = Vector2.new(1, 0),
				Position = UDim2.fromScale(1.05, -0.05),
				Size = UDim2.fromScale(0.32, 0.32),
				BackgroundTransparency = 1,
				Image = kit.img("IconCheck"),
				Visible = false,
				ZIndex = 4,
			}),
			make("Frame", {
				Name = "Selection",
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(0.5, 0.5),
				Size = UDim2.fromScale(0.94, 0.94),
				BackgroundTransparency = 1,
				Visible = false,
				ZIndex = 4,
			}, { kit.corner(0.2), make("UIStroke", { Color = kit.GOLD, Thickness = 4 }) }),
		})
	end

	-- Caja de detalles (Icon, Name, Rarity, Stats, Description, Equip)
	function kit.details(parent: Instance, position: UDim2, size: UDim2): Instance
		return make("Frame", {
			Name = "Details",
			Position = position,
			Size = size,
			BackgroundColor3 = Color3.new(1, 1, 1),
			BackgroundTransparency = 0.25,
			Parent = parent,
		}, {
			kit.corner(0.08),
			kit.border(kit.CREAM_TEXT, 2),
			make("ImageLabel", {
				Name = "Icon",
				Position = UDim2.fromScale(0.05, 0.05),
				Size = UDim2.fromScale(0.28, 0.3),
				BackgroundTransparency = 1,
				ScaleType = Enum.ScaleType.Fit,
			}, { kit.aspect(1) }),
			label("Name", {
				Position = UDim2.fromScale(0.36, 0.05),
				Size = UDim2.fromScale(0.6, 0.13),
				Font = Enum.Font.LuckiestGuy,
				TextColor3 = kit.CREAM_TEXT,
				TextXAlignment = Enum.TextXAlignment.Left,
				StrokeThickness = false,
			}),
			label("Rarity", {
				Position = UDim2.fromScale(0.36, 0.19),
				Size = UDim2.fromScale(0.6, 0.08),
				TextXAlignment = Enum.TextXAlignment.Left,
				StrokeThickness = 1,
			}),
			label("Stats", {
				Position = UDim2.fromScale(0.36, 0.28),
				Size = UDim2.fromScale(0.6, 0.07),
				TextColor3 = kit.MUTED_TEXT,
				TextXAlignment = Enum.TextXAlignment.Left,
				StrokeThickness = false,
			}),
			label("Description", {
				Position = UDim2.fromScale(0.05, 0.39),
				Size = UDim2.fromScale(0.9, 0.33),
				TextColor3 = Color3.fromRGB(45, 50, 80),
				TextWrapped = true,
				TextXAlignment = Enum.TextXAlignment.Left,
				TextYAlignment = Enum.TextYAlignment.Top,
				StrokeThickness = false,
				MaxTextSize = 18,
			}),
			kit.stripButton("Equip", "ButtonConfirm", nil, "EQUIPAR", {
				LabelLeft = 0.3,
				AnchorPoint = Vector2.new(0.5, 1),
				Position = UDim2.fromScale(0.5, 0.97),
				Size = UDim2.fromScale(0.86, 0.22),
			}),
		})
	end

	return kit
end
