-- Pruebas del catálogo de mapas y de la rampa de salto sin Roblox. Ejecutar: luau tests/luau/run-maps-tests.luau
local Maps = require("../../src/ReplicatedStorage/Shared/Maps")
local TrackLayout = require("../../src/ReplicatedStorage/Shared/TrackLayout")
local BoatPhysics = require("../../src/ReplicatedStorage/Shared/BoatPhysics")
local Config = require("../../src/ReplicatedStorage/Shared/Config")

local P = Config.Boat

local function check(name, condition)
	if not condition then
		error("FAIL " .. name, 2)
	end
	print("PASS " .. name)
end

check("hay al menos dos mapas en la rotación", #Maps.List >= 2)
check("la rotación da la vuelta", Maps.nextAfter(Maps.List[#Maps.List].id).id == Maps.List[1].id)
check("id desconocido cae al primer mapa", Maps.byId("nope").id == Maps.List[1].id)

local ids = {}
for _, map in Maps.List do
	check("id único " .. map.id, not ids[map.id])
	ids[map.id] = true
end

local first = Maps.layout(Maps.List[1], TrackLayout)
local second = Maps.layout(Maps.byId("canon"), TrackLayout)
check("el mapa nuevo mide ~2x el original", second.length > first.length * 1.9 and second.length < first.length * 2.3)
check("el mapa nuevo cierra la vuelta", second.closure < 1 and math.abs(second.closureHeight) < 0.01)
check("el layout se guarda", Maps.layout(Maps.byId("canon"), TrackLayout) == second)

-- Geometría del mapa nuevo: pendientes, radios, anchos, huecos.
do
	local samples = second.samples
	local n = #samples
	local maxClimb, maxDescent = 0, 0
	for _, s in samples do
		if s.sector ~= nil and second.sectors[s.sector].profile == nil then
			maxClimb = math.max(maxClimb, s.slope)
			maxDescent = math.min(maxDescent, s.slope)
		end
	end
	check("las subidas normales no pasan de 7,5°", math.deg(math.atan(maxClimb)) <= 7.5)
	check("las bajadas son más fuertes que las subidas", math.deg(math.atan(-maxDescent)) > 7.5)
	local minRadius, minWidth, maxWidth = math.huge, math.huge, 0
	for _, sector in second.sectors do
		if sector.kind == "arc" then
			minRadius = math.min(minRadius, sector.radius)
		end
		minWidth = math.min(minWidth, sector.width)
		maxWidth = math.max(maxWidth, sector.width)
	end
	check("radio mínimo ≥ 80", minRadius >= 80)
	check("anchos entre 40 y 80", minWidth >= 40 and maxWidth <= 80)

	local minGap = math.huge
	for i = 1, n, 2 do
		local a = samples[i]
		for j = 1, n, 2 do
			local b = samples[j]
			local along = math.abs(a.s - b.s)
			along = math.min(along, second.length - along)
			if along > 260 then
				local gap = math.sqrt((a.x - b.x) ^ 2 + (a.z - b.z) ^ 2) - a.width / 2 - b.width / 2
				minGap = math.min(minGap, gap)
			end
		end
	end
	check("el circuito no se cruza ni se roza (≥ 60 studs libres)", minGap >= 60)
	print(string.format("info: mapa 2 largo %.0f, hueco min %.0f, pendiente max %.1f°", second.length, minGap, math.deg(math.atan(maxClimb))))
end

-- Pads: todos sobre subidas (incluida la rampa del salto).
do
	local distances = TrackLayout.padDistances(second)
	check("el mapa nuevo tiene 8 pads", #distances == 8)
	for _, d in distances do
		check("pad en subida a " .. math.floor(d), TrackLayout.frameAt(second, d).slope > 0.03)
	end
end

-- Rampa de salto: simulación 2D del bote sobre el suelo muestreado cada 5 studs.
local function flight(speed: number)
	local jump = Maps.byId("canon").jump
	local step = TrackLayout.Step
	local heights = {}
	for i = 0, math.floor(jump.length / step) do
		heights[i] = jump.profile(i * step)
	end
	local function ground(x: number): (number, number) -- altura y pendiente del tramo
		local i = math.clamp(math.floor(x / step), 0, #heights - 1)
		local a, b = heights[i], heights[i + 1]
		return a + (b - a) * (x / step - i), (b - a) / step
	end
	local dt = 1 / 60
	local x = 5
	local y = ground(x) + P.HoverHeight
	local airborne, airTime, launches = false, 0, 0
	local prevVy = 0
	local vy = 0
	local gravity = workspace_gravity or 196.2
	local landedAt
	while x < jump.length - 5 do
		x += speed * dt
		local g, slope = ground(x)
		if airborne then
			airTime += dt
			vy -= gravity * P.AirGravityScale * dt
			y += vy * dt
			if BoatPhysics.landed(y - g, vy, P) then
				airborne = false
				landedAt = x
				prevVy = speed * slope -- ya está en el suelo: la referencia vuelve a ser la pendiente
			end
		else
			local tangentVy = speed * slope
			if BoatPhysics.launched(prevVy, tangentVy, P) then
				airborne = true
				launches += 1
				vy = prevVy
				y = g + P.HoverHeight + vy * dt
			else
				y = g + P.HoverHeight
				prevVy = tangentVy
			end
		end
	end
	return airTime, launches, landedAt, airborne
end

do
	local jump = Maps.byId("canon").jump
	local t62, n62, landed62, still62 = flight(62)
	local t78, n78 = flight(78)
	local t100, n100, landed100, still100 = flight(100)
	local t30, n30 = flight(30)
	print(string.format("info: salto aire %.2fs a 62, %.2fs a 78 (pad), %.2fs a 100 (turbo), %.2fs a 30", t62, t78, t100, t30))
	check("a velocidad normal despega una sola vez", n62 == 1)
	check("con turbo despega una sola vez", n100 == 1)
	check("a velocidad normal queda en el aire entre 0,5 y 1,1 s", t62 >= 0.5 and t62 <= 1.1)
	check("con pad queda en el aire entre 0,6 y 1,3 s", t78 >= 0.6 and t78 <= 1.3)
	check("con turbo queda en el aire entre 0,8 y 1,6 s (no tanto)", t100 >= 0.8 and t100 <= 1.6)
	check("más velocidad, más vuelo", t100 > t78 and t78 > t62)
	check("despacio solo da un saltito, no un vuelo", t30 < 0.5)
	check("aterriza dentro del tramo de aterrizaje (normal)", landed62 ~= nil and not still62 and landed62 < jump.length - 20)
	check("aterriza dentro del tramo de aterrizaje (turbo)", landed100 ~= nil and not still100 and landed100 < jump.length - 20)

	-- La rampa no es una pared: con 62 studs/s la gravedad de la pendiente no la frena de más.
	local speed = 62
	local gravity = 196.2
	local lost = 0
	local d = jump.lipAt
	local peakSlope = 0
	for x = 0, d, 1 do
		local s = (jump.profile(x + 0.5) - jump.profile(x - 0.5))
		peakSlope = math.max(peakSlope, s)
		lost += gravity * P.SlopeGravity * math.max(s, 0) / math.max(speed, 1)
	end
	check("la rampa pierde menos de 12 studs/s de velocidad", lost < 12)
end

-- Despegue: una cresta suave no lanza al bote (ninguna del mapa 1 ni del 2 fuera del salto).
do
	for _, map in Maps.List do
		local layout = Maps.layout(map, TrackLayout)
		local samples = layout.samples
		local launches = 0
		for i = 2, #samples do
			local a, b = samples[i - 1], samples[i]
			local sectorA = layout.sectors[b.sector]
			if sectorA.profile == nil then
				for _, speed in { 62, 100 } do
					if BoatPhysics.launched(speed * a.slope, speed * b.slope, P) then
						launches += 1
					end
				end
			end
		end
		check("sin despegues accidentales en " .. map.id, launches == 0)
	end
end
