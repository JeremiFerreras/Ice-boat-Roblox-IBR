-- Geometría visual del barco negro. Sin servicios de Roblox (se prueba con
-- tests/luau/run-boat-model-tests.luau). Coordenadas relativas al centro del casco: +Y arriba, -Z proa.
-- Es solo aspecto: el hitbox sigue siendo Hull y Bow (BoatBuilder).
local BoatModel = {}

local TOP, FLOOR, BOTTOM = 1.8, 0.75, -0.7
local FRONT, BACK = -3.7, 2.6 -- extremos de la cabina
local BOW_TIP = { 0, 1.1, -6.4 }
local STERN_TIP = { 0, 1.1, 4.6 }
local TOP_HALF, BOTTOM_HALF = 3.0, 2.3
local MAST_Z = 2.2 -- detrás del asiento: el jugador navega de espaldas a la vela

BoatModel.triangles = {} -- { {x,y,z}, {x,y,z}, {x,y,z}, color = "hull" | "sail" }
BoatModel.boxes = {} -- { name, size, pos, color }
BoatModel.studs = {} -- { pos, axis = "x" | "y" }

local function tri(a, b, c, color)
	table.insert(BoatModel.triangles, { a, b, c, color = color or "hull" })
end
local function quad(a, b, c, d)
	tri(a, b, c)
	tri(a, c, d)
end
local function corners(z)
	return { -TOP_HALF, TOP, z }, { TOP_HALF, TOP, z }, { BOTTOM_HALF, BOTTOM, z }, { -BOTTOM_HALF, BOTTOM, z }
end

local ftl, ftr, fbr, fbl = corners(FRONT)
local btl, btr, bbr, bbl = corners(BACK)
quad(ftl, btl, bbl, fbl) -- costado izquierdo
quad(ftr, btr, bbr, fbr) -- costado derecho
quad(fbl, fbr, bbr, bbl) -- fondo
for _, finish in { { ftl, ftr, fbr, fbl, BOW_TIP }, { btl, btr, bbr, bbl, STERN_TIP } } do
	local tl, tr, br, bl, tip = table.unpack(finish)
	quad(tl, tr, br, bl) -- mamparo de la cabina
	tri(tl, tr, tip) -- tapa
	tri(tr, br, tip)
	tri(br, bl, tip)
	tri(bl, tl, tip)
end
-- Vela: triángulo rectángulo pegado al mástil, apuntando a popa.
tri({ 0, 5.6, MAST_Z + 0.3 }, { 0, 2.5, MAST_Z + 0.3 }, { 0, 2.5, MAST_Z + 2.5 }, "sail")

local function box(name, size, pos, color)
	table.insert(BoatModel.boxes, { name = name, size = size, pos = pos, color = color })
end
box("Floor", { 4.9, 0.1, BACK - FRONT }, { 0, FLOOR - 0.05, (FRONT + BACK) / 2 }, "hull")
box("Mast", { 0.6, 4.9, 0.6 }, { 0, FLOOR + 2.45, MAST_Z }, "mast")

local function stud(x, y, z, axis, color)
	table.insert(BoatModel.studs, { pos = { x, y, z }, axis = axis, color = color or "hull" })
end
for _, x in { -1.8, -0.6, 0.6, 1.8 } do
	for i = 0, 5 do
		local z = FRONT + 0.5 + i * 1.1
		-- se dejan libres el hueco del mástil y el del asiento (z = 0.8)
		if not (math.abs(x) < 1 and (math.abs(z - MAST_Z) < 0.7 or math.abs(z - 0.8) < 1.2)) then
			stud(x, FLOOR + 0.1, z, "y")
		end
	end
end
for _, p in { { 3.0, 0.7 }, { 3.0, 1.3 }, { 3.0, 1.9 }, { 3.9, 0.7 }, { 3.9, 1.3 }, { 4.8, 0.7 } } do
	stud(-0.12, p[1], MAST_Z + p[2], "x", "sail")
	stud(0.12, p[1], MAST_Z + p[2], "x", "sail")
end

-- Descompone un triángulo en dos cuñas (WedgePart). Cada una: size, pos, right, up, back.
local function sub(a, b)
	return { a[1] - b[1], a[2] - b[2], a[3] - b[3] }
end
local function dot(a, b)
	return a[1] * b[1] + a[2] * b[2] + a[3] * b[3]
end
local function cross(a, b)
	return { a[2] * b[3] - a[3] * b[2], a[3] * b[1] - a[1] * b[3], a[1] * b[2] - a[2] * b[1] }
end
local function unit(a)
	local m = math.sqrt(dot(a, a))
	return { a[1] / m, a[2] / m, a[3] / m }
end
local function neg(a)
	return { -a[1], -a[2], -a[3] }
end
local function mid(a, b)
	return { (a[1] + b[1]) / 2, (a[2] + b[2]) / 2, (a[3] + b[3]) / 2 }
end

function BoatModel.wedges(a, b, c, thickness)
	local ab, ac, bc = sub(b, a), sub(c, a), sub(c, b)
	local abd, acd, bcd = dot(ab, ab), dot(ac, ac), dot(bc, bc)
	-- el lado más largo debe quedar como b-c
	if abd > acd and abd > bcd then
		a, c = c, a
	elseif acd > bcd and acd > abd then
		a, b = b, a
	end
	ab, ac, bc = sub(b, a), sub(c, a), sub(c, b)
	local right = unit(cross(ac, ab))
	local up = unit(cross(bc, right))
	local back = unit(bc)
	local height = math.abs(dot(ab, up))
	local result = {}
	local function push(size, pos, r, bk)
		if size[3] > 0.01 then
			table.insert(result, { size = size, pos = pos, right = r, up = up, back = bk })
		end
	end
	push({ thickness, height, math.abs(dot(ab, back)) }, mid(a, b), right, back)
	push({ thickness, height, math.abs(dot(ac, back)) }, mid(a, c), neg(right), neg(back))
	return result
end

return BoatModel
