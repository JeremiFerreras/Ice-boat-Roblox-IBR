-- Pruebas del trazado del circuito sin Roblox. Ejecutar: luau tests/luau/run-track-layout-tests.luau
local TrackLayout = require("../../src/ReplicatedStorage/Shared/TrackLayout")

local function check(name, condition)
	if not condition then
		error("FAIL " .. name, 2)
	end
	print("PASS " .. name)
end

local layout = TrackLayout.generate()
local samples = layout.samples
local n = #samples

check("el circuito cierra (menos de 1 stud de error)", layout.closure < 1)
check("termina a la misma altura que empieza", math.abs(layout.closureHeight) < 0.01)
check("es largo: entre 3800 y 4400 studs", layout.length > 3800 and layout.length < 4400)

local maxSlope, minRadius, minWidth, maxWidth = 0, math.huge, math.huge, 0
local maxSlopeStep = 0
for i, sample in samples do
	maxSlope = math.max(maxSlope, math.abs(sample.slope))
	if sample.curvature ~= 0 then
		minRadius = math.min(minRadius, 1 / math.abs(sample.curvature))
	end
	minWidth = math.min(minWidth, sample.width)
	maxWidth = math.max(maxWidth, sample.width)
	local nextSample = samples[i % n + 1]
	maxSlopeStep = math.max(maxSlopeStep, math.abs(nextSample.slope - sample.slope))
end
check("pendiente máxima menor de 11,5 grados", math.deg(math.atan(maxSlope)) < 11.5)
check("hay subidas y bajadas de verdad (más de 8 grados)", math.deg(math.atan(maxSlope)) > 8)
check("el cambio de pendiente entre muestras es suave", maxSlopeStep < 0.02)
check("radio mínimo de 50 studs", minRadius >= 50)
check("ancho entre 40 y 78 studs", minWidth >= 40 and maxWidth <= 78)

-- Ninguna parte alejada del recorrido se acerca a otra (borde a borde) a menos de 30 studs.
local minGap = math.huge
for i = 1, n, 2 do
	local a = samples[i]
	for j = i + 1, n, 2 do
		local b = samples[j]
		local along = math.min(math.abs(b.s - a.s), layout.length - math.abs(b.s - a.s))
		if along > 220 then
			local gap = math.sqrt((a.x - b.x) ^ 2 + (a.z - b.z) ^ 2) - a.width / 2 - b.width / 2
			minGap = math.min(minGap, gap)
		end
	end
end
check("el circuito no se acerca a sí mismo a menos de 30 studs", minGap >= 30)

-- Rectas largas antes de las curvas difíciles (se ven venir).
local function sectorLength(name)
	for _, sector in TrackLayout.Sectors do
		if sector.name == name then
			return sector.length
		end
	end
end
check("la horquilla viene tras una recta de 300 studs o más", sectorLength("Descenso") >= 300)
check("hay un tramo estrecho de 40 studs", minWidth == 40)

-- Marco de salida: recto y plano.
local start = TrackLayout.frameAt(layout, 250)
check("la parrilla de salida es plana y recta", math.abs(start.y) < 0.001 and math.abs(start.dz) < 0.001)

-- Bancos de nieve: nunca llegan a menos de 10 studs de otra parte del circuito.
local WALL = 3
local shoulders = TrackLayout.shoulderWidths(layout, 90, 12, WALL)
local widest, covered, worst = 0, 0, math.huge
for i, a in samples do
	for _, side in { { -1, shoulders.left }, { 1, shoulders.right } } do
		local width = side[2][i]
		widest = math.max(widest, width)
		if width > 0 then
			covered += 1
			local offset = a.width / 2 + WALL + width
			local ex = a.x + -a.dz * side[1] * offset
			local ez = a.z + a.dx * side[1] * offset
			for j, b in samples do
				local along = math.abs(b.s - a.s)
				along = math.min(along, layout.length - along)
				if along > 100 then
					worst = math.min(worst, math.sqrt((ex - b.x) ^ 2 + (ez - b.z) ^ 2) - b.width / 2 - WALL)
				end
			end
		end
	end
end
check("hay sitio para decorar la mayor parte del recorrido", covered > n * 1.2)
check("los bancos de nieve no invaden otras partes del circuito", worst >= 10)
check("los bancos no pasan del ancho máximo", widest <= 90)

-- Subidas suaves (la gravedad de rampa frenaba demasiado): ninguna subida pasa de 7,5 grados; las
-- bajadas sí llegan a ~11 para que den velocidad.
local maxUp, maxDown = 0, 0
for _, sample in samples do
	maxUp = math.max(maxUp, sample.slope)
	maxDown = math.max(maxDown, -sample.slope)
end
check("las subidas no pasan de 7,5 grados", math.deg(math.atan(maxUp)) <= 7.5)
check("las bajadas siguen llegando a más de 10 grados", math.deg(math.atan(maxDown)) > 10)

-- Los pads de impulso están en subidas y dentro de rectas.
local pads = TrackLayout.padDistances(layout)
check("hay 6 pads de impulso", #pads == 6)
for _, distance in pads do
	local frame = TrackLayout.frameAt(layout, distance)
	check(string.format("el pad a %.0f studs está en una subida", distance), frame.slope > 0.03)
end

print(string.format("info: banco mínimo a otras partes %.0f, tramos con banco %d de %d", worst, covered, n * 2))
print(string.format("info: largo %.0f, pendiente max %.1f°, radio min %.0f, hueco min %.0f", layout.length, math.deg(math.atan(maxSlope)), minRadius, minGap))

do
	local layout = TrackLayout.generate()
	local n = #layout.samples
	check("nearestIndex encuentra la muestra exacta", TrackLayout.nearestIndex(layout, layout.samples[100].x, layout.samples[100].z) == 100)
	check("con pista cerca de la muestra anterior usa la ventana", TrackLayout.nearestIndex(layout, layout.samples[120].x, layout.samples[120].z, 100) == 120)
	check("con pista lejos de la ventana repite la búsqueda completa", TrackLayout.nearestIndex(layout, layout.samples[600].x, layout.samples[600].z, 100) == 600)
	check("la ventana da la vuelta al llegar a la meta", TrackLayout.nearestIndex(layout, layout.samples[3].x, layout.samples[3].z, n - 5) == 3)
end
