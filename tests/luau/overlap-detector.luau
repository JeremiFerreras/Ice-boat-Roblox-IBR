-- Detector de z-fighting entre cajas (módulo puro, sin Roblox).
--
-- Hay z-fighting cuando dos caras visibles miran al mismo lado, están (casi) en el mismo plano y se
-- solapan: la GPU no sabe cuál dibujar y parpadean. Dos piezas que se atraviesan (tronco dentro de
-- la copa, un ladrillo hundido en el suelo) NO lo producen: sus caras están en planos distintos.
-- Tampoco las caras que se tocan mirando en sentidos opuestos (una caja apoyada en otra).
-- Si las dos caras tienen el mismo aspecto (color, material, transparencia) el parpadeo no se ve;
-- se cuentan aparte como "mismo aspecto" y solo falla la prueba si el llamador lo pide.
--
-- Las caras tapadas por otra caja opaca (el extremo de una losa enterrado en la siguiente, la base de un
-- muro hundida en el suelo) no se ven y no cuentan: se descartan si un punto justo delante de la cara
-- cae dentro de otra caja.
--
-- Una caja: { name, center = {x,y,z}, axes = { {x,y,z}, {x,y,z}, {x,y,z} } (ortonormales),
--             half = {hx,hy,hz}, look = "texto que identifica el aspecto",
--             opaque = true/false (por defecto true: puede tapar a otras caras) }
local Detector = {}

local function dot(a, b)
	return a[1] * b[1] + a[2] * b[2] + a[3] * b[3]
end

-- Caras de una caja: normal, centro y ejes del rectángulo.
local function faces(box)
	local out = {}
	for i = 1, 3 do
		local j, k = i % 3 + 1, (i + 1) % 3 + 1
		for _, sign in { 1, -1 } do
			local axis = box.axes[i]
			local normal = { axis[1] * sign, axis[2] * sign, axis[3] * sign }
			local centre = {
				box.center[1] + normal[1] * box.half[i],
				box.center[2] + normal[2] * box.half[i],
				box.center[3] + normal[3] * box.half[i],
			}
			table.insert(out, {
				normal = normal,
				centre = centre,
				u = box.axes[j],
				v = box.axes[k],
				hu = box.half[j],
				hv = box.half[k],
			})
		end
	end
	return out
end

-- Área del solape de dos rectángulos coplanares (recorta el polígono de b contra el rectángulo de a).
local function overlapArea(fa, fb): number
	-- b en coordenadas (u, v) de a, relativas al centro de a
	local poly = {}
	local corners = { { -1, -1 }, { -1, 1 }, { 1, 1 }, { 1, -1 } }
	for _, c in corners do
		local p = {
			fb.centre[1] + fb.u[1] * fb.hu * c[1] + fb.v[1] * fb.hv * c[2] - fa.centre[1],
			fb.centre[2] + fb.u[2] * fb.hu * c[1] + fb.v[2] * fb.hv * c[2] - fa.centre[2],
			fb.centre[3] + fb.u[3] * fb.hu * c[1] + fb.v[3] * fb.hv * c[2] - fa.centre[3],
		}
		table.insert(poly, { dot(p, fa.u), dot(p, fa.v) })
	end
	-- Sutherland–Hodgman contra |u| <= hu y |v| <= hv
	local function clip(points, axis: number, limit: number, keepLess: boolean)
		local result = {}
		local count = #points
		for i = 1, count do
			local cur, nxt = points[i], points[i % count + 1]
			local curIn = if keepLess then cur[axis] <= limit else cur[axis] >= limit
			local nxtIn = if keepLess then nxt[axis] <= limit else nxt[axis] >= limit
			if curIn then
				table.insert(result, cur)
			end
			if curIn ~= nxtIn then
				local t = (limit - cur[axis]) / (nxt[axis] - cur[axis])
				table.insert(result, { cur[1] + (nxt[1] - cur[1]) * t, cur[2] + (nxt[2] - cur[2]) * t })
			end
		end
		return result
	end
	poly = clip(poly, 1, fa.hu, true)
	poly = if #poly > 0 then clip(poly, 1, -fa.hu, false) else poly
	poly = if #poly > 0 then clip(poly, 2, fa.hv, true) else poly
	poly = if #poly > 0 then clip(poly, 2, -fa.hv, false) else poly
	local area = 0
	local count = #poly
	for i = 1, count do
		local a, b = poly[i], poly[i % count + 1]
		area += a[1] * b[2] - b[1] * a[2]
	end
	return math.abs(area) / 2
end

-- Busca pares con caras que parpadean. Devuelve una lista de
-- { a, b, area, gap, sameLook } con a/b = nombres de las cajas.
--   options.planeEpsilon: distancia máxima entre planos (studs) para considerarlos el mismo
--   options.minArea:      solape mínimo (studs²) para contar
function Detector.find(boxes, options)
	options = options or {}
	local planeEps = options.planeEpsilon or 0.03
	local minArea = options.minArea or 0.05
	local cell = 48

	local radius, faceCache = {}, {}
	local grid, large = {}, {}
	for index, box in boxes do
		radius[index] = math.sqrt(box.half[1] ^ 2 + box.half[2] ^ 2 + box.half[3] ^ 2)
		if radius[index] > 250 then
			table.insert(large, index)
		else
			local r = radius[index]
			for gx = math.floor((box.center[1] - r) / cell), math.floor((box.center[1] + r) / cell) do
				for gz = math.floor((box.center[3] - r) / cell), math.floor((box.center[3] + r) / cell) do
					local key = gx * 100003 + gz
					local bucket = grid[key]
					if not bucket then
						bucket = {}
						grid[key] = bucket
					end
					table.insert(bucket, index)
				end
			end
		end
	end

	-- ¿Hay una caja opaca (distinta de `skip`) que contenga el punto?
	local function covered(p, skip: number): boolean
		local function inside(index): boolean
			local box = boxes[index]
			if index == skip or box.opaque == false then
				return false
			end
			local rx, ry, rz = p[1] - box.center[1], p[2] - box.center[2], p[3] - box.center[3]
			for k = 1, 3 do
				local axis = box.axes[k]
				if math.abs(rx * axis[1] + ry * axis[2] + rz * axis[3]) >= box.half[k] - 1e-4 then
					return false
				end
			end
			return true
		end
		for _, index in grid[math.floor(p[1] / cell) * 100003 + math.floor(p[3] / cell)] or {} do
			if inside(index) then
				return true
			end
		end
		for _, index in large do
			if inside(index) then
				return true
			end
		end
		return false
	end

	local function getFaces(index)
		local f = faceCache[index]
		if not f then
			f = faces(boxes[index])
			for _, face in f do
				local front = {
					face.centre[1] + face.normal[1] * 0.01,
					face.centre[2] + face.normal[2] * 0.01,
					face.centre[3] + face.normal[3] * 0.01,
				}
				face.exposed = not covered(front, index)
			end
			faceCache[index] = f
		end
		return f
	end

	local found = {}
	local tested = {}
	local function testPair(i, j)
		local a, b = boxes[i], boxes[j]
		local dx, dy, dz = a.center[1] - b.center[1], a.center[2] - b.center[2], a.center[3] - b.center[3]
		local reach = radius[i] + radius[j] + planeEps
		if dx * dx + dy * dy + dz * dz > reach * reach then
			return
		end
		for _, fa in getFaces(i) do
			for _, fb in getFaces(j) do
				-- La distancia entre planos se mide junto a las caras (del centro de una al plano de la
				-- otra), no desde el origen del mundo: lejos del origen una inclinación mínima la falsearía.
				local offset = { fb.centre[1] - fa.centre[1], fb.centre[2] - fa.centre[2], fb.centre[3] - fa.centre[3] }
				local separation = math.abs(dot(fa.normal, offset))
				if fa.exposed and fb.exposed and dot(fa.normal, fb.normal) > 1 - 1e-6 and separation <= planeEps then
					local area = overlapArea(fa, fb)
					if area > minArea then
						table.insert(found, {
							ia = i,
							ib = j,
							a = a.name,
							b = b.name,
							area = area,
							gap = separation,
							sameLook = a.look == b.look,
						})
					end
				end
			end
		end
	end

	for _, bucket in grid do
		for x = 1, #bucket do
			for y = x + 1, #bucket do
				local i, j = bucket[x], bucket[y]
				local key = if i < j then i * 1000003 + j else j * 1000003 + i
				if not tested[key] then
					tested[key] = true
					testPair(i, j)
				end
			end
		end
	end
	for _, i in large do
		for j = 1, #boxes do
			if j ~= i and not (radius[j] > 250 and j < i) then
				testPair(i, j)
			end
		end
	end
	return found
end

return Detector
