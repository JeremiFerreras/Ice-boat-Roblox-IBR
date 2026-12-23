-- Z-fighting: busca caras visibles de bloques distintos que coinciden en el mismo plano y se solapan.
--
-- 1) Pruebas del detector con cajas sintéticas.
-- 2) Construye cada mapa (pista, paisaje) y un bote con el simulador de Roblox de roblox-mock.luau y
--    exige que no haya caras coplanares solapadas de distinto aspecto. Un tronco dentro de una copa o
--    una caja apoyada en otra no cuentan: sus caras no están en el mismo plano mirando al mismo lado.
--
-- Antes de ejecutarla hay que generar los constructores adaptados:
--   python3 tools/gen_overlap_harness.py
local Detector = require("./overlap-detector")
-- El simulador no contiene la geometría real de MeshPart; la prueba cubre las Parts de fallback.

local function check(name, condition)
	if not condition then
		error("FAIL " .. name, 2)
	end
	print("PASS " .. name)
end

local X, Y, Z = { 1, 0, 0 }, { 0, 1, 0 }, { 0, 0, 1 }
local function box(name, cx, cy, cz, hx, hy, hz, look, axes)
	return { name = name, center = { cx, cy, cz }, half = { hx, hy, hz }, axes = axes or { X, Y, Z }, look = look or "gris" }
end

-- Pruebas del detector -----------------------------------------------------------------------
do
	local function count(boxes, options, onlyVisible)
		-- pares de piezas distintas (una pareja puede coincidir por arriba y por abajo a la vez)
		local pairs_ = {}
		local n = 0
		for _, hit in Detector.find(boxes, options) do
			if (not onlyVisible or not hit.sameLook) and not pairs_[hit.a .. "|" .. hit.b] then
				pairs_[hit.a .. "|" .. hit.b] = true
				n += 1
			end
		end
		return n
	end

	check("dos losas a la misma altura con distinto color parpadean", count({
		box("suelo", 0, 0, 0, 10, 0.5, 10, "blanco"),
		box("mancha", 2, 0, 2, 3, 0.5, 3, "rojo"),
	}, nil, true) == 1)
	check("una marca cuyo techo queda a 0,01 del suelo parpadea", count({
		box("suelo", 0, 0, 0, 10, 0.5, 10, "blanco"),
		box("marca", 0, 0.46, 0, 2, 0.05, 2, "rojo"),
	}, nil, true) == 1)
	check("una marca con el techo 0,1 sobre el suelo no parpadea", count({
		box("suelo", 0, 0, 0, 10, 0.5, 10, "blanco"),
		box("marca", 0, 0.55, 0, 2, 0.05, 2, "rojo"),
	}, nil, true) == 0)
	check("tronco que atraviesa la copa no parpadea", count({
		box("copa", 0, 6, 0, 4, 2, 4, "verde"),
		box("tronco", 0, 2, 0, 0.5, 5, 0.5, "marrón"),
	}, nil, true) == 0)
	check("caja apoyada sobre otra (caras opuestas) no parpadea", count({
		box("base", 0, 0, 0, 5, 1, 5, "gris"),
		box("encima", 0, 2, 0, 2, 1, 2, "rojo"),
	}, nil, true) == 0)
	check("caja hundida en el suelo (techo sobresale) no parpadea", count({
		box("suelo", 0, 0, 0, 10, 0.5, 10, "blanco"),
		box("piedra", 0, 0.3, 0, 1, 0.7, 1, "gris"),
	}, nil, true) == 0)
	check("caras al mismo plano pero sin solape no parpadean", count({
		box("izquierda", -5, 0, 0, 5, 0.5, 5, "blanco"),
		box("derecha", 6, 0, 0, 5, 0.5, 5, "rojo"),
	}, nil, true) == 0)
	check("mismo aspecto se cuenta aparte (no se ve)", count({
		box("a", 0, 0, 0, 10, 0.5, 10, "blanco"),
		box("b", 2, 0, 2, 3, 0.5, 3, "blanco"),
	}, nil, true) == 0 and count({
		box("a", 0, 0, 0, 10, 0.5, 10, "blanco"),
		box("b", 2, 0, 2, 3, 0.5, 3, "blanco"),
	}, nil, false) == 1)
	local c, s = math.cos(math.rad(30)), math.sin(math.rad(30))
	local turned = { { c, 0, -s }, Y, { s, 0, c } }
	check("detecta el solape con una caja girada", count({
		box("suelo", 0, 0, 0, 10, 0.5, 10, "blanco"),
		box("giro", 0, 0, 0, 3, 0.5, 3, "rojo", turned),
	}, nil, true) == 1)
	check("un hueco de 0,2 entre planos no cuenta", count({
		box("suelo", 0, 0, 0, 10, 0.5, 10, "blanco"),
		box("losa", 0, 0.2, 0, 3, 0.5, 3, "rojo"),
	}, nil, true) == 0)
	check("la cara enterrada en otra caja no cuenta (losa dentro de la siguiente)", count({
		box("losa1", 0, 0, 0, 5, 0.5, 5, "blanco"),
		box("losa2", 0, 0, 5, 5, 0.5, 5, "rojo"), -- el extremo +Z de losa1 queda dentro de losa2
		box("bloque", 0, 1.5, 10, 5, 1.5, 5, "gris"), -- su cara -Z (z=5) coincide con la cara -Z de losa2... enterrada
	}, nil, true) == 2)
	do
		-- Dos losas inclinadas casi iguales, lejos del origen, separadas 0,14: no parpadean.
		local function tilted(name, angle, cy, look)
			local ca, sa = math.cos(angle), math.sin(angle)
			return box(name, 900, cy, 900, look == "rojo" and 3 or 5, 0.5, look == "rojo" and 3 or 5, look, { X, { 0, ca, sa }, { 0, -sa, ca } })
		end
		check("lejos del origen, la inclinación no falsea la distancia entre planos", count({
			tilted("suelo", 0.1234, 0, "blanco"),
			tilted("capa", 0.1232, 0.141, "rojo"),
		}, nil, true) == 0)
	end
	check("un suelo enorme con un bloque encima se compara", count({
		box("terreno", 0, -1, 0, 4000, 1, 4000, "verde"),
		box("parche", 40, -1, 40, 5, 1, 5, "amarillo"),
	}, nil, true) == 1)
end

-- Mapas reales -------------------------------------------------------------------------------
local okHarness, TrackBuilder = pcall(require, "../../build/overlap-harness/TrackBuilder")
if not okHarness then
	error("Falta build/overlap-harness: ejecuta antes `python3 tools/gen_overlap_harness.py`\n" .. tostring(TrackBuilder))
end
local Scenery = require("../../build/overlap-harness/Scenery")
local BoatBuilder = require("../../build/overlap-harness/BoatBuilder")
local Mock = require("./roblox-mock")
local Maps = require("../../src/ReplicatedStorage/Shared/Maps")
local Config = require("../../src/ReplicatedStorage/Shared/Config")

local function pathOf(instance)
	local names = {}
	local node = instance
	while node and node.Parent do
		table.insert(names, 1, node.Name)
		node = node.Parent
	end
	return table.concat(names, "/")
end

local function collectBoxes(root)
	local boxes = {}
	for _, instance in root:GetDescendants() do
		local props = instance.Props
		-- Solo cajas: las cuñas, cilindros y esferas no tienen las seis caras planas que compara el detector.
		if instance.ClassName ~= "WedgePart" and props.Size and props.CFrame and props.Shape == Mock.Enum.PartType.Block and (props.Transparency or 0) < 0.99 then
			local cf = props.CFrame
			local m = cf.m
			local color = props.Color
			table.insert(boxes, {
				name = pathOf(instance),
				center = { cf.x, cf.y, cf.z },
				axes = { { m[1], m[4], m[7] }, { m[2], m[5], m[8] }, { m[3], m[6], m[9] } },
				half = { props.Size.X / 2, props.Size.Y / 2, props.Size.Z / 2 },
				opaque = (props.Transparency or 0) == 0,
				look = string.format(
					"%d,%d,%d|%s|%.2f",
					math.floor(color.R * 255 + 0.5),
					math.floor(color.G * 255 + 0.5),
					math.floor(color.B * 255 + 0.5),
					props.Material.Name,
					props.Transparency or 0
				),
			})
		end
	end
	return boxes
end

-- Agrupa por nombre de pieza (sin índices) para que el informe sea legible.
local function summarize(hits)
	local groups, order = {}, {}
	for _, hit in hits do
		local key = hit.a:gsub("%d+", "#") .. "  <->  " .. hit.b:gsub("%d+", "#")
		local g = groups[key]
		if not g then
			g = { count = 0, area = 0, example = hit }
			groups[key] = g
			table.insert(order, key)
		end
		g.count += 1
		g.area += hit.area
	end
	table.sort(order, function(x, y)
		return groups[x].count > groups[y].count
	end)
	return groups, order
end

local failures = {}
for _, map in Maps.List do
	for _, salt in { 0, 1, 2, 3, 4, 5 } do
		Mock.randomSalt = salt
		for _, child in Mock.workspace:GetChildren() do
			if child.ClassName ~= "Terrain" then
				child:Destroy()
			end
		end
		local t0 = os.clock()
		local yieldedParts = 0
		local track = TrackBuilder.build(Config.Boat, map, {
			yield = function()
				yieldedParts += 1
			end,
		})
		check("TrackBuilder ejecuta opts.yield para la generación incremental", yieldedParts > 0)
		Scenery.build(track)
		-- El servidor también construye el lobby, apartado.
		TrackBuilder.build(Config.Boat, Maps.Lobby, {
			name = "Lobby",
			offset = Mock.Vector3.new(Config.Lobby.OffsetX, 0, Config.Lobby.OffsetZ),
			spawn = false,
		})
		local boats = Mock.Instance.new("Folder")
		boats.Name = "Boats"
		boats.Parent = Mock.workspace
		BoatBuilder.create({ UserId = 1 }, track.Slots[1], Config.Boat, boats)

		local boxes = collectBoxes(Mock.workspace)
		local hits = {}
		for _, hit in Detector.find(boxes, { planeEpsilon = 0.03, minArea = 0.25 }) do
			if not hit.sameLook then
				table.insert(hits, hit)
			end
		end
		print(string.format("info: %s (variación %d): %d piezas, %d pares con z-fighting visible, %.1fs", map.id, salt, #boxes, #hits, os.clock() - t0))
		if #hits > 0 then
			local groups, order = summarize(hits)
			for i = 1, math.min(#order, 25) do
				local g = groups[order[i]]
				print(string.format("  %5d x  %s   (área %.0f, ej. hueco %.3f)", g.count, order[i], g.area, g.example.gap))
			end
		end
		if #hits == 0 then
			print(string.format("PASS sin z-fighting visible en %s (variación %d)", map.id, salt))
		else
			table.insert(failures, string.format("%s (variación %d): %d pares", map.id, salt, #hits))
		end
	end
end
if #failures > 0 then
	error("FAIL z-fighting visible en: " .. table.concat(failures, "; "), 0)
end
