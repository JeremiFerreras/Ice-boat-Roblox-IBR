-- Pruebas de la geometría visual del bote sin Roblox.
-- Ejecutar: luau tests/luau/run-boat-model-tests.luau
local BoatModel = require("../../src/ReplicatedStorage/Shared/BoatModel")

local function check(name, condition)
	if not condition then
		error("FAIL " .. name, 2)
	end
	print("PASS " .. name)
end

local function finite(value)
	return type(value) == "number" and value == value and math.abs(value) < math.huge
end

local function vector3(t)
	return type(t) == "table"
		and #t == 3
		and finite(t[1])
		and finite(t[2])
		and finite(t[3])
end

local function near(a, b, epsilon)
	return math.abs(a - b) <= (epsilon or 1e-6)
end

check("hay geometría triangular para el casco y la vela", #BoatModel.triangles >= 19)
check("hay dos cajas decorativas (suelo y mástil)", #BoatModel.boxes == 2)
check("hay studs decorativos", #BoatModel.studs >= 24)

local colorCounts = { hull = 0, sail = 0 }
for index, triangle in BoatModel.triangles do
	check("triángulo " .. index .. " tiene tres vértices", vector3(triangle[1]) and vector3(triangle[2]) and vector3(triangle[3]))
	check("triángulo " .. index .. " usa un color conocido", triangle.color == "hull" or triangle.color == "sail")
	colorCounts[triangle.color] += 1
end
check("los paneles del casco usan su color", colorCounts.hull > 0)
check("la vela tiene un panel independiente", colorCounts.sail == 1)

local boxesByName = {}
for _, box in BoatModel.boxes do
	check("caja " .. box.name .. " tiene tamaño y posición finitos", vector3(box.size) and vector3(box.pos))
	check("caja " .. box.name .. " tiene color conocido", box.color == "hull" or box.color == "mast")
	boxesByName[box.name] = box
end
check("la caja Floor tiene el ancho esperado", boxesByName.Floor ~= nil and near(boxesByName.Floor.size[1], 4.9))
check("el mástil tiene color propio", boxesByName.Mast ~= nil and boxesByName.Mast.color == "mast")
check("el mástil se coloca detrás del asiento", boxesByName.Mast ~= nil and boxesByName.Mast.pos[3] > 0.8)

local studColors = { hull = 0, sail = 0 }
for index, stud in BoatModel.studs do
	check("stud " .. index .. " tiene posición finita", vector3(stud.pos))
	check("stud " .. index .. " tiene eje válido", stud.axis == "x" or stud.axis == "y")
	check("stud " .. index .. " tiene color conocido", stud.color == "hull" or stud.color == "sail")
	studColors[stud.color] += 1
end
check("hay studs del casco", studColors.hull > 0)
check("hay studs de la vela", studColors.sail > 0)

local totalWedges = 0
for index, triangle in BoatModel.triangles do
	local wedges = BoatModel.wedges(triangle[1], triangle[2], triangle[3], 0.14)
	check("triángulo " .. index .. " se convierte en al menos una cuña", #wedges >= 1)
	for _, wedge in wedges do
		totalWedges += 1
		check("cuña tiene tamaño y posición finitos", vector3(wedge.size) and vector3(wedge.pos))
		check("cuña tiene dimensiones positivas", wedge.size[1] > 0 and wedge.size[2] > 0 and wedge.size[3] > 0)
		check("base right/up/back es finita", vector3(wedge.right) and vector3(wedge.up) and vector3(wedge.back))
		check("base right/up/back es unitaria", near(math.sqrt(wedge.right[1]^2 + wedge.right[2]^2 + wedge.right[3]^2), 1, 1e-5)
			and near(math.sqrt(wedge.up[1]^2 + wedge.up[2]^2 + wedge.up[3]^2), 1, 1e-5)
			and near(math.sqrt(wedge.back[1]^2 + wedge.back[2]^2 + wedge.back[3]^2), 1, 1e-5))
	end
end
check("se generan cuñas para toda la geometría", totalWedges >= #BoatModel.triangles)

local sampleWedges = BoatModel.wedges({0, 0, 0}, {2, 0, 0}, {0, 3, 0}, 0.14)
check("triángulo de referencia genera dos cuñas", #sampleWedges == 2)
check("el grosor solicitado se conserva", #sampleWedges == 2 and near(sampleWedges[1].size[1], 0.14) and near(sampleWedges[2].size[1], 0.14))

print(string.format("info: %d triángulos, %d cuñas y %d studs", #BoatModel.triangles, totalWedges, #BoatModel.studs))
