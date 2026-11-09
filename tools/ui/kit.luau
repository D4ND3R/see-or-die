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
			kit.stripButton("Equip", "ButtonConfirm", nil, "EQUIP", {
				LabelLeft = 0.3,
				AnchorPoint = Vector2.new(0.5, 1),
				Position = UDim2.fromScale(0.5, 0.97),
				Size = UDim2.fromScale(0.86, 0.22),
			}),
		})
	end


	----------------------------------------------------------------------------
	-- Paneles de menú (estilo de las referencias de Super Bomb Survival, con los
	-- colores, letras y contornos del juego): fondo azul marino con rayas, cabecera con
	-- Volver (Back), título con migas ("MENÚ ▶ HABILIDADES") y Cerrar (Close).
	----------------------------------------------------------------------------
	kit.PANEL = Color3.fromRGB(44, 50, 104)
	kit.PANEL_HEADER = Color3.fromRGB(27, 31, 68)
	kit.CREAM = Color3.fromRGB(255, 246, 225)
	kit.WHITE_TEXT = Color3.fromRGB(235, 240, 255)
	kit.MUTED_ON_DARK = Color3.fromRGB(160, 170, 215)

	-- { arriba, abajo, borde } de cada color de botón o mosaico
	kit.COLORS = {
		Green = { Color3.fromRGB(140, 245, 120), Color3.fromRGB(30, 176, 74), Color3.fromRGB(16, 98, 44) },
		Blue = { Color3.fromRGB(120, 175, 255), Color3.fromRGB(70, 92, 240), Color3.fromRGB(36, 44, 150) },
		Sky = { Color3.fromRGB(130, 230, 255), Color3.fromRGB(30, 160, 235), Color3.fromRGB(14, 90, 150) },
		Orange = { Color3.fromRGB(255, 205, 90), Color3.fromRGB(255, 128, 40), Color3.fromRGB(170, 70, 20) },
		Red = { Color3.fromRGB(255, 120, 110), Color3.fromRGB(226, 40, 50), Color3.fromRGB(130, 18, 30) },
		Purple = { Color3.fromRGB(205, 150, 255), Color3.fromRGB(130, 70, 235), Color3.fromRGB(70, 30, 150) },
		Teal = { Color3.fromRGB(130, 255, 220), Color3.fromRGB(30, 190, 165), Color3.fromRGB(14, 110, 95) },
		Gold = { Color3.fromRGB(255, 236, 120), Color3.fromRGB(240, 170, 30), Color3.fromRGB(150, 95, 10) },
		Pink = { Color3.fromRGB(255, 160, 220), Color3.fromRGB(235, 60, 160), Color3.fromRGB(140, 25, 95) },
		Slate = { Color3.fromRGB(205, 215, 240), Color3.fromRGB(120, 132, 175), Color3.fromRGB(60, 68, 110) },
	}

	function kit.gradient(top: Color3, bottom: Color3, rotation: number?): Instance
		return make("UIGradient", {
			Color = ColorSequence.new(top, bottom),
			Rotation = rotation or 90,
		})
	end

	-- Brillo blanco en la mitad de arriba (aspecto de caramelo de los botones del pack)
	local function shine(zIndex: number): Instance
		return make("Frame", {
			Name = "Shine",
			AnchorPoint = Vector2.new(0.5, 0),
			Position = UDim2.new(0.5, 0, 0, 3),
			Size = UDim2.new(1, -10, 0.42, 0),
			BackgroundColor3 = Color3.new(1, 1, 1),
			BackgroundTransparency = 0.78,
			BorderSizePixel = 0,
			ZIndex = zIndex,
		}, { kit.corner(0.5) })
	end

	-- Botón de color con degradado, brillo, contorno azul marino y texto con contorno.
	-- Hijos: Shine, Label (o el nombre que diga labelName), Icon (si iconKey)
	function kit.colorButton(name: string, colorKey: string, text: string, iconKey: string?, props: { [string]: any }?, labelName: string?): Instance
		local colors = kit.COLORS[colorKey] or kit.COLORS.Green
		local base = {
			Name = name,
			BackgroundColor3 = Color3.new(1, 1, 1),
			Image = "",
			AutoButtonColor = false,
		}
		for key, value in props or {} do
			base[key] = value
		end
		local z = base.ZIndex or 1
		local children: { Instance } = {
			kit.gradient(colors[1], colors[2]),
			kit.corner(0.22),
			kit.border(kit.DARK, 3),
			shine(z),
			label(labelName or "Label", {
				AnchorPoint = Vector2.new(0, 0.5),
				Position = UDim2.fromScale(if iconKey then 0.3 else 0.06, 0.5),
				Size = UDim2.fromScale(if iconKey then 0.66 else 0.88, 0.62),
				Font = Enum.Font.LuckiestGuy,
				Text = text,
				StrokeThickness = 2.5,
				ZIndex = z + 1,
			}),
		}
		if iconKey then
			table.insert(children, kit.icon("Icon", iconKey, {
				AnchorPoint = Vector2.new(0, 0.5),
				Position = UDim2.fromScale(0.05, 0.5),
				Size = UDim2.fromScale(0.24, 0.82),
				ZIndex = z + 1,
			}))
		end
		return make("ImageButton", base, children)
	end

	-- Botón de precio (Icon + Amount), mismos nombres que usan los scripts de la tienda
	function kit.priceButton(name: string, colorKey: string, iconKey: string, props: { [string]: any }?): Instance
		return kit.colorButton(name, colorKey, "0", iconKey, props, "Amount")
	end

	-- Pestaña de color; "Dim" la oscurece cuando no está elegida
	function kit.menuTab(name: string, order: number, colorKey: string, text: string, iconKey: string?): Instance
		local tab = kit.colorButton(name, colorKey, text, iconKey, {
			LayoutOrder = order,
			Size = UDim2.fromScale(0.19, 1),
		})
		make("Frame", {
			Name = "Dim",
			Size = UDim2.fromScale(1, 1),
			BackgroundColor3 = kit.DARK,
			BackgroundTransparency = 0.45,
			Visible = false,
			ZIndex = 5,
			Parent = tab,
		}, { kit.corner(0.22) })
		return tab
	end

	-- Convierte un botón (o mosaico) existente en el estilo caramelo: degradado del color,
	-- esquinas redondeadas, contorno azul marino y brillo arriba. Quita la imagen del pack.
	function kit.candy(button: Instance, colorKey: string, cornerScale: number?)
		local colors = kit.COLORS[colorKey] or kit.COLORS.Green
		local gui = button :: any
		if gui:IsA("ImageButton") or gui:IsA("ImageLabel") then
			gui.Image = ""
		end
		gui.BackgroundTransparency = 0
		gui.BackgroundColor3 = Color3.new(1, 1, 1)
		for _, child in gui:GetChildren() do
			if child:IsA("UIGradient") or child:IsA("UICorner") or (child:IsA("UIStroke") and child.ApplyStrokeMode == Enum.ApplyStrokeMode.Border) or child.Name == "Shine" then
				child:Destroy()
			end
		end
		kit.gradient(colors[1], colors[2]).Parent = gui
		kit.corner(cornerScale or 0.22).Parent = gui
		kit.border(kit.DARK, 3).Parent = gui
		shine(gui.ZIndex).Parent = gui
	end

	-- Botón de cabecera de los paneles (como las referencias): rectángulo de color con un
	-- símbolo blanco (Volver naranja ◀, Cerrar rojo ✕). El tamaño lo da su alto.
	function kit.headerButton(name: string, colorKey: string, glyphKey: string, props: { [string]: any }): Instance
		local base = {
			Name = name,
			BackgroundColor3 = Color3.new(1, 1, 1),
			Image = "",
			AutoButtonColor = false,
			ZIndex = 4,
		}
		for key, value in props do
			base[key] = value
		end
		local button = make("ImageButton", base, {
			make("UIAspectRatioConstraint", { AspectRatio = 1.7, DominantAxis = Enum.DominantAxis.Height }),
		})
		kit.candy(button, colorKey, 0.25)
		kit.icon("Glyph", glyphKey, {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromScale(0.62, 0.72),
			ZIndex = base.ZIndex + 2,
			Parent = button,
		})
		return button
	end

	-- Migas del título: "MENÚ ▶ " en gris y la sección en blanco
	function kit.crumb(parentText: string?, text: string): string
		if not parentText then
			return text
		end
		return ('<font color="#8E97C9">%s ▶</font> %s'):format(parentText, text)
	end

	-- Panel de menú. Zona de contenido: X de 0.025 a 0.975 · Y de 0.15 a 0.97
	function kit.menuPanel(parent: Instance, titleText: string, maxSize: Vector2?): Instance
		local panel = make("Frame", {
			Name = "Panel",
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.52),
			Size = UDim2.fromScale(0.8, 0.82),
			BackgroundColor3 = kit.PANEL,
			Visible = false,
			Parent = parent,
		}, {
			kit.aspect(1.5, Enum.DominantAxis.Height),
			make("UISizeConstraint", { MaxSize = maxSize or Vector2.new(1110, 740), MinSize = Vector2.new(480, 320) }),
			kit.corner(0, 18),
			kit.border(kit.CREAM, 5),
			make("ImageLabel", {
				Name = "Stripes",
				Size = UDim2.fromScale(1, 1),
				BackgroundTransparency = 1,
				Image = kit.img("PanelStripes"),
				ImageTransparency = 0.95,
				ScaleType = Enum.ScaleType.Tile,
				TileSize = UDim2.fromOffset(84, 84),
				ZIndex = 0,
			}, { kit.corner(0, 18) }),
			make("Frame", {
				Name = "Header",
				Size = UDim2.fromScale(1, 0.12),
				BackgroundColor3 = kit.PANEL_HEADER,
				BorderSizePixel = 0,
				ZIndex = 0,
			}, {
				kit.corner(0, 18),
				-- Esquinas de abajo rectas
				make("Frame", {
					Name = "Square",
					Position = UDim2.fromScale(0, 0.5),
					Size = UDim2.fromScale(1, 0.5),
					BackgroundColor3 = kit.PANEL_HEADER,
					BorderSizePixel = 0,
					ZIndex = 0,
				}),
				make("Frame", {
					Name = "Line",
					AnchorPoint = Vector2.new(0, 1),
					Position = UDim2.fromScale(0, 1),
					Size = UDim2.new(1, 0, 0, 3),
					BackgroundColor3 = kit.DARK,
					BorderSizePixel = 0,
					ZIndex = 0,
				}),
			}),
			label("Title", {
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(0.5, 0.06),
				Size = UDim2.fromScale(0.62, 0.075),
				Font = Enum.Font.LuckiestGuy,
				RichText = true,
				Text = titleText,
				StrokeThickness = 3,
				ZIndex = 3,
			}),
			kit.headerButton("Back", "Orange", "GlyphBack", {
				AnchorPoint = Vector2.new(0, 0.5),
				Position = UDim2.fromScale(0.015, 0.06),
				Size = UDim2.fromScale(0.2, 0.088),
			}),
			kit.headerButton("Close", "Red", "GlyphClose", {
				AnchorPoint = Vector2.new(1, 0.5),
				Position = UDim2.fromScale(0.985, 0.06),
				Size = UDim2.fromScale(0.2, 0.088),
			}),
		})
		return panel
	end

	-- Fondo claro (melocotón) detrás de una cuadrícula o lista, como en las referencias
	function kit.lightBox(name: string, position: UDim2, size: UDim2, parent: Instance?): Instance
		return make("Frame", {
			Name = name,
			Position = position,
			Size = size,
			BackgroundColor3 = Color3.new(1, 1, 1),
			Parent = parent,
		}, {
			kit.gradient(Color3.fromRGB(255, 240, 220), Color3.fromRGB(255, 214, 172)),
			kit.corner(0, 14),
			kit.border(kit.DARK, 3),
		})
	end

	-- Aviso de una línea sobre el fondo oscuro del panel (texto claro)
	function kit.menuNotice(parent: Instance, position: UDim2, size: UDim2): Instance
		local notice = kit.notice(parent, position, size)
		local text = notice:FindFirstChild("Text")
		if text and text:IsA("TextLabel") then
			text.TextColor3 = kit.WHITE_TEXT
			kit.stroke(kit.DARK, 1.5).Parent = text
		end
		return notice
	end

	-- Tarjeta de objeto: fondo melocotón, rareza arriba a la izquierda (Tag), sombra de
	-- color de la rareza bajo el icono (RarityBar), Name, Equipped y Selection
	function kit.menuCard(name: string): Instance
		return make("ImageButton", {
			Name = name,
			Size = UDim2.fromOffset(100, 100),
			BackgroundColor3 = Color3.new(1, 1, 1),
			Image = "",
			AutoButtonColor = false,
			Visible = false,
		}, {
			kit.gradient(Color3.fromRGB(255, 249, 238), Color3.fromRGB(255, 228, 196)),
			kit.corner(0.14),
			kit.border(Color3.fromRGB(255, 196, 140), 3),
			make("Frame", {
				Name = "RarityBar",
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(0.5, 0.66),
				Size = UDim2.fromScale(0.66, 0.16),
				BackgroundColor3 = Color3.fromRGB(150, 230, 140),
				BackgroundTransparency = 0.25,
				BorderSizePixel = 0,
				ZIndex = 2,
			}, { kit.corner(1) }),
			make("ImageLabel", {
				Name = "Icon",
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(0.5, 0.48),
				Size = UDim2.fromScale(0.58, 0.58),
				BackgroundTransparency = 1,
				ScaleType = Enum.ScaleType.Fit,
				ZIndex = 3,
			}),
			label("Tag", {
				Position = UDim2.fromScale(0.06, 0.04),
				Size = UDim2.fromScale(0.75, 0.17),
				Font = Enum.Font.LuckiestGuy,
				Text = "",
				TextXAlignment = Enum.TextXAlignment.Left,
				StrokeThickness = 1.5,
				ZIndex = 4,
			}),
			label("Name", {
				AnchorPoint = Vector2.new(0.5, 1),
				Position = UDim2.fromScale(0.5, 0.96),
				Size = UDim2.fromScale(0.9, 0.19),
				ZIndex = 4,
				StrokeThickness = 1.5,
			}),
			make("ImageLabel", {
				Name = "Equipped",
				AnchorPoint = Vector2.new(1, 0),
				Position = UDim2.fromScale(1.06, -0.06),
				Size = UDim2.fromScale(0.32, 0.32),
				BackgroundTransparency = 1,
				Image = kit.img("IconCheck"),
				Visible = false,
				ZIndex = 5,
			}),
			make("Frame", {
				Name = "Selection",
				Size = UDim2.fromScale(1, 1),
				BackgroundTransparency = 1,
				Visible = false,
				ZIndex = 5,
			}, { kit.corner(0.14), make("UIStroke", { Color = kit.GOLD, Thickness = 4 }) }),
		})
	end

	-- Columna de detalles (como el detalle + EQUIP de las referencias):
	-- Box (Icon, Name, Rarity, Stats, Description) y Equip (Label, Sub) debajo
	function kit.menuDetails(parent: Instance, position: UDim2, size: UDim2, equipText: string?): Instance
		local details = make("Frame", {
			Name = "Details",
			Position = position,
			Size = size,
			BackgroundTransparency = 1,
			Parent = parent,
		})
		make("Frame", {
			Name = "Box",
			Size = UDim2.fromScale(1, 0.71),
			BackgroundColor3 = Color3.new(1, 1, 1),
			Parent = details,
		}, {
			kit.gradient(Color3.fromRGB(240, 196, 150), Color3.fromRGB(214, 160, 116)),
			kit.corner(0, 14),
			kit.border(kit.DARK, 3),
			make("ImageLabel", {
				Name = "Icon",
				AnchorPoint = Vector2.new(0.5, 0),
				Position = UDim2.fromScale(0.5, 0.04),
				Size = UDim2.fromScale(0.42, 0.42),
				BackgroundTransparency = 1,
				ScaleType = Enum.ScaleType.Fit,
				ZIndex = 2,
			}, { kit.aspect(1) }),
			label("Name", {
				AnchorPoint = Vector2.new(0.5, 0),
				Position = UDim2.fromScale(0.5, 0.47),
				Size = UDim2.fromScale(0.92, 0.14),
				Font = Enum.Font.LuckiestGuy,
				TextColor3 = Color3.fromRGB(255, 196, 60),
				StrokeThickness = 3,
				ZIndex = 2,
			}),
			label("Rarity", {
				AnchorPoint = Vector2.new(0.5, 0),
				Position = UDim2.fromScale(0.5, 0.61),
				Size = UDim2.fromScale(0.8, 0.07),
				StrokeThickness = 1.5,
				ZIndex = 2,
			}),
			label("Stats", {
				AnchorPoint = Vector2.new(0.5, 0),
				Position = UDim2.fromScale(0.5, 0.68),
				Size = UDim2.fromScale(0.9, 0.06),
				TextColor3 = Color3.fromRGB(255, 245, 225),
				StrokeThickness = 1.5,
				ZIndex = 2,
			}),
			label("Description", {
				AnchorPoint = Vector2.new(0.5, 0),
				Position = UDim2.fromScale(0.5, 0.75),
				Size = UDim2.fromScale(0.9, 0.22),
				TextWrapped = true,
				StrokeThickness = 1.5,
				MaxTextSize = 20,
				ZIndex = 2,
			}),
		})
		local equip = kit.colorButton("Equip", "Green", equipText or "EQUIP", nil, {
			AnchorPoint = Vector2.new(0, 1),
			Position = UDim2.fromScale(0, 1),
			Size = UDim2.fromScale(1, 0.26),
			Parent = details,
		})
		local equipLabel = equip:FindFirstChild("Label") :: any
		equipLabel.AnchorPoint = Vector2.new(0.5, 0)
		equipLabel.Position = UDim2.fromScale(0.5, 0.1)
		equipLabel.Size = UDim2.fromScale(0.9, 0.5)
		label("Sub", {
			AnchorPoint = Vector2.new(0.5, 0),
			Position = UDim2.fromScale(0.5, 0.6),
			Size = UDim2.fromScale(0.8, 0.28),
			Text = "",
			StrokeThickness = 2,
			ZIndex = 2,
			Parent = equip,
		})
		return details
	end

	-- Mosaico grande del menú (Habilidades, Armas...): Title e Icon
	function kit.tile(name: string, colorKey: string, title: string, iconKey: string, props: { [string]: any }?): Instance
		local colors = kit.COLORS[colorKey] or kit.COLORS.Blue
		local base = {
			Name = name,
			BackgroundColor3 = Color3.new(1, 1, 1),
			Image = "",
			AutoButtonColor = false,
		}
		for key, value in props or {} do
			base[key] = value
		end
		return make("ImageButton", base, {
			kit.gradient(colors[1], colors[2]),
			kit.corner(0, 14),
			make("UIStroke", {
				Color = colors[1]:Lerp(Color3.new(1, 1, 1), 0.35),
				Thickness = 4,
				ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
			}),
			make("ImageLabel", {
				Name = "Stripes",
				Size = UDim2.fromScale(1, 1),
				BackgroundTransparency = 1,
				Image = kit.img("PanelStripes"),
				ImageTransparency = 0.92,
				ScaleType = Enum.ScaleType.Tile,
				TileSize = UDim2.fromOffset(70, 70),
				ZIndex = 1,
			}, { kit.corner(0, 14) }),
			label("Title", {
				AnchorPoint = Vector2.new(0.5, 0),
				Position = UDim2.fromScale(0.5, 0.06),
				Size = UDim2.fromScale(0.9, 0.2),
				Font = Enum.Font.LuckiestGuy,
				Text = title,
				StrokeThickness = 3,
				ZIndex = 3,
			}),
			make("ImageLabel", {
				Name = "Icon",
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(0.5, 0.58),
				Size = UDim2.fromScale(0.62, 0.5),
				BackgroundTransparency = 1,
				Image = kit.img(iconKey),
				ScaleType = Enum.ScaleType.Fit,
				ZIndex = 2,
			}),
		})
	end

	-- Píldora con un número o texto corto (contador de un mosaico)
	function kit.badge(parent: Instance, position: UDim2, size: UDim2, text: string): Instance
		return make("Frame", {
			Name = "Badge",
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = position,
			Size = size,
			BackgroundColor3 = Color3.new(1, 1, 1),
			BackgroundTransparency = 0.6,
			ZIndex = 3,
			Parent = parent,
		}, {
			kit.corner(1),
			label("Text", {
				Size = UDim2.fromScale(1, 1),
				Font = Enum.Font.LuckiestGuy,
				Text = text,
				StrokeThickness = 2,
				ZIndex = 4,
			}),
		})
	end

	-- ScreenGui en otro contenedor (ReplicatedFirst > LoadingGui)
	function kit.screenGuiIn(container: Instance, name: string, props: { [string]: any }): ScreenGui?
		local existing = container:FindFirstChild(name)
		if existing then
			if not rebuild[name] then
				table.insert(log, ("SKIP    %s.%s (ya existe)"):format(container.Name, name))
				return nil
			end
			existing:Destroy()
		end
		local base = { Name = name, ResetOnSpawn = false, ZIndexBehavior = Enum.ZIndexBehavior.Sibling }
		for key, value in props do
			base[key] = value
		end
		table.insert(log, ("CREATED %s.%s"):format(container.Name, name))
		return make("ScreenGui", base) :: ScreenGui
	end

	return kit
end
