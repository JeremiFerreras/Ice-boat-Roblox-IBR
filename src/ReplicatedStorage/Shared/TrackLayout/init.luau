-- Trazado del circuito (puro, sin servicios de Roblox): se prueba con
-- `luau tests/luau/run-track-layout-tests.luau`.
--
-- El circuito es una lista de sectores (rectas y arcos) que se recorren como una tortuga:
-- cada sector sigue donde acabó el anterior, y el último arco (sin `angle`) cierra la vuelta.
--
-- Criterios de diseño ("que se vea y se sienta bien, pero sin ser fácil"):
--  * Cada curva se ve venir: antes hay una recta larga y despejada, nunca una cresta ciega.
--  * Radio constante dentro de cada curva (sin curvas que se cierran a mitad); las curvas
--    rápidas son amplias y las lentas, anchas, para que se pueda corregir.
--  * Las pendientes cambian suave (cada sector sube o baja con arranque y final suaves), así que
--    las crestas y los valles no lanzan el bote ni lo clavan; las subidas y bajadas no pasan de ~11°.
--  * Las esses tienen recta entre las dos curvas (ritmo), sin zigzags pequeños sin sentido.
--  * Lo difícil es de verdad: la horquilla al final de una bajada larga (hay que frenar), la
--    curva rápida donde el turbo no cabe, el tramo estrecho y el carrusel largo en bajada.
-- Unidades: studs. Ángulo positivo = giro a la derecha; `rise` es lo que sube (+) o baja (-)
-- el sector, repartido con arranque y final suaves.

local TrackLayout = {}

TrackLayout.Step = 5 -- separación entre muestras (studs)
TrackLayout.WidthBlend = 120 -- longitud en la que el ancho cambia al entrar a un sector

TrackLayout.Sectors = {
	{ name = "Salida", kind = "straight", length = 463.3, width = 64 },
	{ name = "Barrido 1", kind = "arc", radius = 170, angle = 102.4, width = 60 },
	{ name = "Respiro", kind = "straight", length = 110, width = 60 },
	{ name = "Esse izquierda", kind = "arc", radius = 120, angle = -45, width = 56 },
	{ name = "Enlace", kind = "straight", length = 70, width = 56 },
	{ name = "Esse derecha", kind = "arc", radius = 130, angle = 40.3, width = 56 },
	{ name = "Descenso", kind = "straight", length = 380, rise = -48, width = 64 },
	{ name = "Horquilla", kind = "arc", radius = 52, angle = 180, width = 78 },
	{ name = "Subida", kind = "straight", length = 360, rise = 30, width = 64 },
	{ name = "Cima", kind = "arc", radius = 110, angle = -64.7, rise = 6, width = 58 },
	{ name = "Estrecho", kind = "straight", length = 260, rise = 10, width = 40 },
	{ name = "Carrusel", kind = "arc", radius = 95, angle = -123.4, rise = -10, width = 56 },
	{ name = "Loma", kind = "straight", length = 220, rise = 12, width = 56 },
	{ name = "Barrido 2", kind = "arc", radius = 140, angle = 110.1, width = 60 },
	{ name = "Recta 2", kind = "straight", length = 126.9, width = 60 },
	{ name = "Codo", kind = "arc", radius = 100, angle = 83.7, width = 56 },
	{ name = "Colina subida", kind = "straight", length = 263.15, rise = 10, width = 60 },
	{ name = "Colina bajada", kind = "straight", length = 263.15, rise = -10, width = 60 },
	{ name = "Giro final", kind = "arc", radius = 90, width = 60 }, -- sin ángulo: cierra la vuelta
}

-- Pads de impulso: solo en subidas. Dan un empujón hacia delante para no perder el impulso que
-- dejó la bajada. `fractions` = posición dentro del sector (0 = inicio, 1 = final).
TrackLayout.Pads = {
	{ sector = "Subida", fractions = { 0.2, 0.45, 0.7 } },
	{ sector = "Estrecho", fractions = { 0.4 } },
	{ sector = "Loma", fractions = { 0.5 } },
	{ sector = "Colina subida", fractions = { 0.5 } },
}

local function smoothstep(t: number): number
	return t * t * (3 - 2 * t)
end

local function lerp(a: number, b: number, t: number): number
	return a + (b - a) * t
end

-- Devuelve { samples, length, closure }.
--   samples[i] = { x, y, z, dx, dz, width, s, sector, curvature, slope }
--     (dx, dz) rumbo unitario en el plano, curvature = 1/radio con signo (+ derecha), slope = dy/ds
function TrackLayout.generate(sectors, pads)
	sectors = sectors or TrackLayout.Sectors
	pads = pads or (if sectors == TrackLayout.Sectors then TrackLayout.Pads else {})

	local turned = 0
	for _, sector in sectors do
		if sector.kind == "arc" and sector.angle then
			turned += sector.angle
		end
	end

	local samples = {}
	local x, z, y, theta, s = 0, 0, 0, 0, 0
	local prevWidth = sectors[#sectors].width

	for index, sector in sectors do
		local angle = sector.angle or (360 - turned)
		local length = if sector.kind == "straight" then sector.length else math.abs(math.rad(angle)) * sector.radius
		local count = math.max(1, math.ceil(length / TrackLayout.Step))
		local step = length / count
		local rise = sector.rise or 0
		-- `profile(d)` (opcional) da la altura (studs) a distancia d desde el inicio del sector; debe
		-- valer `rise` al final. Sirve para rampas de salto, que no son una subida suave.
		local profile = sector.profile
		local blend = math.min(TrackLayout.WidthBlend, length)
		local curvature = if sector.kind == "arc" then math.sign(angle) / sector.radius else 0
		local dtheta = if sector.kind == "arc" then math.rad(angle) / count else 0

		for i = 0, count - 1 do
			local t = i / count
			local width = lerp(prevWidth, sector.width, smoothstep(math.min(i * step / blend, 1)))
			local slope = if length > 0 then rise * 6 * t * (1 - t) / length else 0
			local height = rise * smoothstep(t)
			if profile then
				local d = i * step
				height = profile(d)
				slope = (profile(math.min(d + step / 2, length)) - profile(math.max(d - step / 2, 0))) / (math.min(d + step / 2, length) - math.max(d - step / 2, 0))
			end
			table.insert(samples, {
				x = x,
				y = y + height,
				z = z,
				dx = math.cos(theta),
				dz = math.sin(theta),
				width = width,
				s = s + i * step,
				sector = index,
				curvature = curvature,
				slope = slope,
			})
			if sector.kind == "straight" then
				x += math.cos(theta) * step
				z += math.sin(theta) * step
			else
				local chord = 2 * sector.radius * math.sin(math.abs(dtheta) / 2)
				x += math.cos(theta + dtheta / 2) * chord
				z += math.sin(theta + dtheta / 2) * chord
				theta += dtheta
			end
		end
		y += rise
		s += length
		prevWidth = sector.width
	end

	return { samples = samples, sectors = sectors, pads = pads, length = s, closure = math.sqrt(x * x + z * z), closureHeight = y }
end

-- Muestra a distancia `distance` desde la salida (interpolada entre vecinas).
function TrackLayout.frameAt(layout, distance: number)
	local samples = layout.samples
	-- Búsqueda binaria por distancia: las muestras no caen exactamente cada Step studs porque cada
	-- sector las reparte a su manera.
	distance = distance % layout.length
	local lo, hi = 1, #samples
	while lo < hi do
		local mid = (lo + hi + 1) // 2
		if samples[mid].s <= distance then
			lo = mid
		else
			hi = mid - 1
		end
	end
	local index = lo
	local a = samples[index]
	local b = samples[index % #samples + 1]
	local span = if b.s > a.s then b.s - a.s else layout.length - a.s
	local t = math.clamp((distance - a.s) / span, 0, 1)
	return {
		slope = lerp(a.slope, b.slope, t),
		x = lerp(a.x, b.x, t),
		y = lerp(a.y, b.y, t),
		z = lerp(a.z, b.z, t),
		dx = a.dx,
		dz = a.dz,
		width = lerp(a.width, b.width, t),
	}
end

-- Índice de la muestra más cercana a (x, z). Con `hint` solo busca cerca de esa muestra (barato cada
-- frame); si el bote quedó lejos de la ventana (teletransporte) repite la búsqueda completa.
function TrackLayout.nearestIndex(layout, x: number, z: number, hint: number?): number
	local samples = layout.samples
	local count = #samples
	local best, bestDist = 1, math.huge
	local function consider(i: number)
		local sample = samples[i]
		local d = (sample.x - x) ^ 2 + (sample.z - z) ^ 2
		if d < bestDist then
			best, bestDist = i, d
		end
	end
	if hint then
		for k = -40, 40 do
			consider((hint - 1 + k) % count + 1)
		end
		if bestDist < 150 * 150 then
			return best
		end
	end
	for i = 1, count do
		consider(i)
	end
	return best
end

-- Inicio y largo (studs) de un sector por nombre.
function TrackLayout.sectorRange(layout, name: string): (number?, number?)
	local index
	for i, sector in layout.sectors do
		if sector.name == name then
			index = i
		end
	end
	local first, last
	for _, sample in layout.samples do
		if sample.sector == index then
			first = first or sample.s
			last = sample.s
		end
	end
	if not first then
		return nil, nil
	end
	local nextStart = if index < #layout.sectors then TrackLayout.sectorRange(layout, layout.sectors[index + 1].name) else layout.length
	return first, (nextStart or layout.length) - first
end

-- Distancia desde la salida hasta el inicio de un sector por nombre.
function TrackLayout.sectorStart(layout, name: string): number?
	local start = TrackLayout.sectorRange(layout, name)
	return start
end

-- Distancias (desde la salida) del centro de cada pad de impulso.
function TrackLayout.padDistances(layout): { number }
	local distances = {}
	for _, pad in layout.pads do
		local start, length = TrackLayout.sectorRange(layout, pad.sector)
		if start and length then
			for _, fraction in pad.fractions do
				table.insert(distances, start + length * fraction)
			end
		end
	end
	return distances
end

-- Ancho libre para decoración (banco de nieve) a cada lado del circuito, muestra a muestra, sin
-- invadir ninguna otra parte del circuito (deja `margin` studs) ni cruzar el centro de una curva.
-- Devuelve { left = {...}, right = {...} } con un ancho por muestra (0 = sin sitio).
function TrackLayout.shoulderWidths(layout, maxWidth: number, margin: number, wallThickness: number)
	local samples = layout.samples
	local count = #samples
	local result = { left = {}, right = {} }

	for i, a in samples do
		for _, side in { -1, 1 } do
			-- Punto en el borde exterior del muro de ese lado.
			local offset = a.width / 2 + wallThickness
			local qx = a.x + -a.dz * side * offset
			local qz = a.z + a.dx * side * offset
			local free = maxWidth + margin

			for j, b in samples do
				local along = math.abs(b.s - a.s)
				along = math.min(along, layout.length - along)
				if along > 100 then
					local d = math.sqrt((qx - b.x) ^ 2 + (qz - b.z) ^ 2) - b.width / 2 - wallThickness
					if d < free then
						free = d
					end
				end
			end

			-- Lado interior de una curva: el banco no puede pasar del centro del arco.
			if a.curvature ~= 0 and math.sign(a.curvature) * side < 0 then
				free = math.min(free, 1 / math.abs(a.curvature) - offset)
			end

			local width = math.clamp(free - margin, 0, maxWidth)
			if width < 6 then
				width = 0
			end
			result[if side < 0 then "left" else "right"][i] = width
		end
	end
	return result
end

return TrackLayout
