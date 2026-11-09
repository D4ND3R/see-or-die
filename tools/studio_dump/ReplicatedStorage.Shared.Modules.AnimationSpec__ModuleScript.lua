--!strict
--[[
	AnimationSpec
	Tipo: ModuleScript (servidor y cliente)
	Ruta: ReplicatedStorage > Shared > Modules > AnimationSpec

	Formato único de una animación para el animador híbrido. Cualquier animación del juego
	(Settings > AnimationsConfig, EmotesConfig...) puede escribirse de estas formas:

	  { FromRoblox = true,  Id = "rbxassetid://123" }    animación publicada en Roblox:
	                                                    se reproduce como AnimationTrack
	                                                    (se replica sola a los demás)
	  { FromRoblox = false, Path = "Emotes/Griddy" }     KeyframeSequence dentro de
	                                                    ReplicatedStorage > Shared >
	                                                    Animations: la reproduce el
	                                                    animador procedural (sin publicar)
	  "rbxassetid://123"   o  "123"                      atajo de FromRoblox = true
	  "Emotes/Griddy"                                    atajo de FromRoblox = false
	  ""  o nil                                          sin animación

	Campos opcionales en la tabla: Speed (velocidad), Looped, Priority (Enum
	AnimationPriority, solo para las de Roblox), FadeIn / FadeOut.
	También se acepta PathIfNotFromRoblox como nombre de Path.

	  AnimationSpec.Resolve(valor) -> Spec?   la forma completa (o nil si no hay animación)
	  AnimationSpec.Key(valor) -> string       texto para guardarlo en un atributo
	                                           ("rbxassetid://…" o la ruta del clip)
	  AnimationSpec.IsRoblox(valor) -> boolean
	  AnimationSpec.Roblox(id, extra?) / AnimationSpec.Clip(path, extra?)  constructores
]]

export type Spec = {
	FromRoblox: boolean,
	Id: string?, -- "rbxassetid://…" (FromRoblox)
	Path: string?, -- ruta del KeyframeSequence (no FromRoblox)
	Speed: number?,
	Looped: boolean?,
	Priority: Enum.AnimationPriority?,
	FadeIn: number?,
	FadeOut: number?,
}

local AnimationSpec = {}

local function normalizeId(value: any): string?
	if type(value) == "number" then
		return "rbxassetid://" .. tostring(math.floor(value))
	end
	if type(value) ~= "string" or value == "" then
		return nil
	end
	if string.match(value, "^%d+$") then
		return "rbxassetid://" .. value
	end
	return value
end

local function looksLikeId(text: string): boolean
	return string.match(text, "^rbxassetid://") ~= nil
		or string.match(text, "^https?://") ~= nil
		or string.match(text, "^%d+$") ~= nil
end

function AnimationSpec.Resolve(value: any): Spec?
	if value == nil then
		return nil
	end
	if type(value) == "number" then
		return { FromRoblox = true, Id = normalizeId(value) }
	end
	if type(value) == "string" then
		if value == "" then
			return nil
		end
		if looksLikeId(value) then
			return { FromRoblox = true, Id = normalizeId(value) }
		end
		return { FromRoblox = false, Path = value }
	end
	if type(value) ~= "table" then
		return nil
	end
	local id = normalizeId(value.Id or value.id)
	local path = value.Path or value.PathIfNotFromRoblox or value.path
	local fromRoblox = value.FromRoblox
	if fromRoblox == nil then
		fromRoblox = value.from_roblox
	end
	if fromRoblox == nil then
		fromRoblox = id ~= nil and path == nil
	end
	if fromRoblox and not id then
		return nil
	end
	if not fromRoblox and (type(path) ~= "string" or path == "") then
		return nil
	end
	return {
		FromRoblox = fromRoblox == true,
		Id = if fromRoblox then id else nil,
		Path = if fromRoblox then nil else path,
		Speed = value.Speed,
		Looped = value.Looped,
		Priority = value.Priority,
		FadeIn = value.FadeIn,
		FadeOut = value.FadeOut,
	}
end

function AnimationSpec.Key(value: any): string
	local spec = AnimationSpec.Resolve(value)
	if not spec then
		return ""
	end
	return (if spec.FromRoblox then spec.Id else spec.Path) :: string
end

function AnimationSpec.IsRoblox(value: any): boolean
	local spec = AnimationSpec.Resolve(value)
	return spec ~= nil and spec.FromRoblox
end

local function withExtra(base: { [string]: any }, extra: { [string]: any }?): Spec
	for key, item in extra or {} do
		base[key] = item
	end
	return base :: any
end

function AnimationSpec.Roblox(id: string | number, extra: { [string]: any }?): Spec
	return withExtra({ FromRoblox = true, Id = normalizeId(id) }, extra)
end

function AnimationSpec.Clip(path: string, extra: { [string]: any }?): Spec
	return withExtra({ FromRoblox = false, Path = path }, extra)
end

return AnimationSpec
