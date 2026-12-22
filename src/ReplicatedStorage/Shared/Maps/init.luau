-- Catálogo de mapas (puro, sin servicios de Roblox). El servidor los rota en orden y publica el actual
-- en el atributo `CurrentMap` de ReplicatedStorage; el cliente genera el mismo trazado a partir del id.
--
-- Cada mapa: { id, name, theme, sectors, pads, startDistance, brakeMarks, jumps }
--   brakeMarks = { { sector = "...", before = {150, 100, 50} } }  franjas rojas antes de una curva dura
--   jumps      = { "Salto" }                                       sectores con rampa de salto (se señalizan)
local Maps = {}

-- Perfil de una rampa de salto ("loma"): tramo llano, rampa recta hasta un labio afilado y bajada
-- suave de aterrizaje que devuelve el suelo a la altura inicial. Todas las esquinas caen en múltiplos
-- de 5 studs para que coincidan con las muestras. Devuelve { length, lipAt, lipHeight, profile }.
--   o.lead (llano), o.ease (entrada a la rampa), o.ramp (recta), o.slope (pendiente de la rampa),
--   o.land (bajada recta), o.easeOut (salida suave), o.tail (llano final)
function Maps.jumpProfile(o)
	local rampEnd = o.lead + o.ease + o.ramp
	local lipHeight = o.slope * (o.ramp + o.ease / 2)
	-- Pendiente de bajada tal que el suelo vuelva a 0 al final del aterrizaje.
	local k = lipHeight / (o.land + o.easeOut / 2)
	local landEnd = rampEnd + o.land
	local length = landEnd + o.easeOut + o.tail
	local function profile(d: number): number
		if d <= o.lead then
			return 0
		elseif d <= o.lead + o.ease then
			local u = d - o.lead
			return o.slope * u * u / (2 * o.ease)
		elseif d <= rampEnd then
			return o.slope * o.ease / 2 + o.slope * (d - o.lead - o.ease)
		elseif d <= landEnd then
			return lipHeight - k * (d - rampEnd)
		elseif d <= landEnd + o.easeOut then
			local u = d - landEnd
			return lipHeight - k * o.land - k * (u - u * u / (2 * o.easeOut))
		end
		return 0
	end
	return { length = length, lipAt = rampEnd, lipHeight = lipHeight, landSlope = k, profile = profile }
end


-- Mapa 2: serpentina de cuatro carriles con vuelta exterior (≈8300 studs, el doble del mapa 1).
--   Carril A (este): salida, barrido rápido en S, gran bajada.   Herradura a la derecha.
--   Carril B (oeste): subida larga con pads, aproximación y RAMPA DE SALTO, aterrizaje llano.
--   Curva izquierda en dos tiempos con recta rápida.            Carril C (este): chicane, loma, tramo estrecho.
--   Espiral a la derecha.                                       Carril D (oeste): subida, bajada y vuelta exterior.
Maps.JumpShape = {
	lead = 30, -- llano antes de la rampa
	ease = 10, -- entrada suave a la rampa
	ramp = 30, -- rampa recta
	slope = 0.33, -- pendiente de la rampa (≈18°)
	land = 80, -- bajada de aterrizaje (recta)
	easeOut = 20, -- salida suave al llano
	tail = 150, -- llano de aterrizaje
}
local jump = Maps.jumpProfile(Maps.JumpShape)

local canyonSectors = {
	{ name = "Salida", kind = "straight", length = 520, width = 70 },
	{ name = "Barrido rápido", kind = "arc", radius = 260, angle = 40, width = 66 },
	{ name = "Recta 1", kind = "straight", length = 200, width = 66 },
	{ name = "Contrabarrido", kind = "arc", radius = 260, angle = -40, width = 66 },
	{ name = "Gran bajada", kind = "straight", length = 520, rise = -60, width = 68 },
	{ name = "Herradura", kind = "arc", radius = 115, angle = 180, width = 76 },
	{ name = "Subida larga", kind = "straight", length = 540, rise = 40, width = 64 },
	{ name = "Aproximación", kind = "straight", length = 150, width = 60 },
	{ name = "Salto", kind = "straight", length = jump.length, width = 60, profile = jump.profile },
	{ name = "Curva de aterrizaje", kind = "arc", radius = 190, angle = -90, width = 62 },
	{ name = "Recta rápida", kind = "straight", length = 260, width = 64 },
	{ name = "Barrido izquierda", kind = "arc", radius = 220, angle = -90, width = 62 },
	{ name = "Chicane 1", kind = "arc", radius = 100, angle = 40, width = 56 },
	{ name = "Chicane enlace", kind = "straight", length = 60, width = 56 },
	{ name = "Chicane 2", kind = "arc", radius = 100, angle = -40, width = 56 },
	{ name = "Loma", kind = "straight", length = 240, rise = 20, width = 58 },
	{ name = "Recta C", kind = "straight", length = 300, width = 60 },
	{ name = "Estrecho", kind = "straight", length = 300, rise = 14, width = 40 },
	{ name = "Espiral", kind = "arc", radius = 85, angle = 180, rise = -24, width = 58 },
	{ name = "Subida 2", kind = "straight", length = 460, rise = 40, width = 62 },
	{ name = "Bajada 2", kind = "straight", length = 400, rise = -30, width = 64 },
	{ name = "Recta D", kind = "straight", length = 701.98, width = 62 },
	{ name = "Giro oeste", kind = "arc", radius = 130, angle = 90, width = 62 },
	{ name = "Recta norte", kind = "straight", length = 1145.57, width = 64 },
	{ name = "Giro final", kind = "arc", radius = 130, angle = 90, width = 64 },
}

Maps.List = {
	{
		id = "verano",
		name = "Costa de Verano",
		theme = "verano",
		-- sin `sectors` ni `pads`: usa los de TrackLayout (el mapa 1 original)
		startDistance = 250,
		brakeMarks = { { sector = "Horquilla", before = { 150, 100, 50 } } },
		jumps = {},
	},
	{
		id = "canon",
		name = "Cañón del Atardecer",
		theme = "atardecer",
		sectors = canyonSectors,
		pads = {
			{ sector = "Subida larga", fractions = { 0.2, 0.45, 0.7 } },
			{ sector = "Salto", fractions = { 40 / jump.length } }, -- en la rampa: llega con impulso al labio
			{ sector = "Loma", fractions = { 0.5 } },
			{ sector = "Estrecho", fractions = { 0.4 } },
			{ sector = "Subida 2", fractions = { 0.25, 0.6 } },
		},
		startDistance = 250,
		brakeMarks = {
			{ sector = "Herradura", before = { 150, 100, 50 } },
			{ sector = "Espiral", before = { 150, 100, 50 } },
		},
		jumps = { "Salto" },
		jump = jump,
	},
}

-- Lobby: pista ovalada pequeña (≈1200 studs) para dar vueltas mientras empieza la carrera. No está en
-- `Maps.List` (no rota): el servidor la construye aparte, desplazada Config.Lobby.OffsetX.
Maps.Lobby = {
	id = "lobby",
	name = "Lobby",
	theme = "verano",
	sectors = {
		{ name = "Recta 1", kind = "straight", length = 300, width = 64 },
		{ name = "Giro 1", kind = "arc", radius = 90, angle = 180, width = 64 },
		{ name = "Recta 2", kind = "straight", length = 300, width = 64 },
		{ name = "Giro 2", kind = "arc", radius = 90, width = 64 }, -- cierra el óvalo (los 180° que faltan)
	},
	pads = {},
	startDistance = 150,
	brakeMarks = {},
	jumps = {},
}

function Maps.byId(id: string?)
	for _, map in Maps.List do
		if map.id == id then
			return map
		end
	end
	return Maps.List[1]
end

-- Mapa que sigue al `id` en la rotación (da la vuelta al final).
function Maps.nextAfter(id: string?)
	for i, map in Maps.List do
		if map.id == id then
			return Maps.List[i % #Maps.List + 1]
		end
	end
	return Maps.List[1]
end

local cache = {}
-- Trazado generado del mapa con el módulo TrackLayout que se le pasa (se guarda: generar ~1700
-- muestras no es gratis). El mapa 1 usa los sectores por defecto de TrackLayout.
function Maps.layout(map, TrackLayout)
	local layout = cache[map.id]
	if not layout then
		layout = TrackLayout.generate(map.sectors or TrackLayout.Sectors, map.pads or TrackLayout.Pads)
		cache[map.id] = layout
	end
	return layout
end

return Maps
