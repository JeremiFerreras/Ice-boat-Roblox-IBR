-- Pruebas de la lógica de carrera sin Roblox. Ejecutar: luau tests/luau/run-race-tests.luau
local Config = require("../../src/ReplicatedStorage/Shared/Config")
local Maps = require("../../src/ReplicatedStorage/Shared/Maps")
local TrackLayout = require("../../src/ReplicatedStorage/Shared/TrackLayout")
local RaceLogic = require("../../src/ReplicatedStorage/Shared/RaceLogic")
local Progress = require("../../src/ReplicatedStorage/Shared/Progress")
local RaceDirector = require("../../src/ReplicatedStorage/Shared/RaceDirector")

local R = Config.Race

local function check(name, condition)
	if not condition then
		error("FAIL " .. name, 2)
	end
	print("PASS " .. name)
end

-- Vueltas ----------------------------------------------------------------------------------------
local summer = Maps.layout(Maps.byId("verano"), TrackLayout)
local canyon = Maps.layout(Maps.byId("canon"), TrackLayout)
check("mapa de verano: 2 vueltas", RaceLogic.lapsFor(summer.length, R) == 2)
check("cañón (el doble de largo): 1 vuelta", RaceLogic.lapsFor(canyon.length, R) == 1)
check("un mapa muy corto no pasa de MaxLaps", RaceLogic.lapsFor(300, R) == R.MaxLaps)
check("override manda", RaceLogic.lapsFor(summer.length, R, 4) == 4)
check("mapa más grande no tiene más vueltas", RaceLogic.lapsFor(canyon.length, R) <= RaceLogic.lapsFor(summer.length, R))

-- Lobby ------------------------------------------------------------------------------------------
local lobby = Maps.layout(Maps.Lobby, TrackLayout)
check("el óvalo del lobby se cierra", lobby.closure < 1)
check("el lobby mide unos 1200 studs", lobby.length > 1100 and lobby.length < 1300)
check("el lobby no está en la rotación", Maps.byId("lobby") == Maps.List[1])
check("el lobby cabe en la zona del lobby", Config.Lobby.OffsetX > Config.Lobby.BoundaryX)

-- Parrilla y empujón -----------------------------------------------------------------------------
local list = { 1, 2, 3, 4, 5, 6, 7, 8 }
local shuffled = RaceLogic.shuffled(list)
local sum = 0
for _, v in shuffled do
	sum += v
end
check("mezclar conserva los elementos", #shuffled == 8 and sum == 36 and #list == 8 and list[1] == 1)
check("el primero no lleva empujón", RaceLogic.startBoostSeconds(1, 8, R) == 0)
check("el último lleva el máximo", math.abs(RaceLogic.startBoostSeconds(8, 8, R) - R.MaxStartBoostSeconds) < 1e-9)
check("el empujón crece hacia atrás", RaceLogic.startBoostSeconds(3, 8, R) < RaceLogic.startBoostSeconds(6, 8, R))
check("solo no lleva empujón", RaceLogic.startBoostSeconds(1, 1, R) == 0)

-- Clasificación ----------------------------------------------------------------------------------
local ranked = RaceLogic.ranking({
	{ id = 1, progress = 5000 },
	{ id = 2, progress = 100, finishTime = 130 },
	{ id = 3, progress = 8200, finishTime = 120 },
	{ id = 4, progress = 6000 },
})
check("terminados primero por tiempo", ranked[1].id == 3 and ranked[2].id == 2)
check("el resto por progreso", ranked[3].id == 4 and ranked[4].id == 1)
check("asigna puestos", ranked[1].place == 1 and ranked[4].place == 4)
check("formato de tiempo", RaceLogic.formatTime(83.44) == "1:23.4")

-- Progreso ---------------------------------------------------------------------------------------
local start = Maps.byId("verano").startDistance
local L = summer.length
local function at(distance)
	local f = TrackLayout.frameAt(summer, distance)
	return f.x, f.z
end

local p = Progress.new(summer, start, R.MaxProgressJump, TrackLayout)
local x, z = at(start - 60)
check("la parrilla empieza detrás de la salida", math.abs(p:update(x, z) + 60) < 6)

-- Recorre 2 vueltas completas en pasos de 12 studs.
local d, last = start - 60, nil
while d < start + 2 * L + 50 do
	d += 12
	x, z = at(d)
	last = p:update(x, z)
end
check("no da la vuelta: dos vueltas ≈ 2 x largo", math.abs(last - (d - start)) < 8)
check("termina 2 vueltas", p:finished(2))

local q = Progress.new(summer, start, R.MaxProgressJump, TrackLayout)
x, z = at(start - 30)
q:update(x, z)
for step = 1, 40 do
	x, z = at(start - 30 + step * 12)
	q:update(x, z)
end
check("en la primera vuelta aún no termina", not q:finished(2) and not q:finished(1))
check("cruza la línea de salida con progreso ≈ 0", q.total > 0 and q.total < 460)

-- Ir hacia atrás resta; un salto enorme se ignora.
local before = q.total
x, z = at(start - 30 + 40 * 12 - 36)
check("ir hacia atrás resta", q:update(x, z) < before)
local keep = q.total
local fx, fz = at(start + 2000) -- salto de ~2000 studs
check("un salto enorme se ignora", q:update(fx, fz) == keep)

-- Director ---------------------------------------------------------------------------------------
local D = RaceDirector.new(R)
local function stepDirector(director, now, lobby, racers, unfinished, any)
	return director:step(now, {
		lobbyCount = lobby,
		racers = racers,
		unfinished = unfinished,
		anyFinished = any,
	})
end
local function step(now, lobby, racers, unfinished, any)
	return stepDirector(D, now, lobby, racers, unfinished, any)
end
check("sin jugadores se queda esperando", step(0, 0, 0, 0, false) == nil and D.state == "Waiting")
check("entra el primero: empieza la cuenta", step(5, 1, 0, 0, false) == "countdown" and D.endsAt == 5 + R.CountdownSeconds)
check("se cancela si se vacía el lobby", step(10, 0, 0, 0, false) == "cancel" and D.state == "Waiting")
step(30, 2, 0, 0, false)
check("a mitad de cuenta no pasa nada", step(40, 3, 0, 0, false) == nil)
check("termina la cuenta: parrilla", step(30 + R.CountdownSeconds, 3, 0, 0, false) == "launch" and D.state == "Launch")
check("3-2-1 y se sueltan", step(30 + R.CountdownSeconds + R.LaunchSeconds, 0, 3, 3, false) == "go" and D.state == "Racing")
check("carrera sigue sin ganador", step(100, 0, 3, 3, false) == nil)
check("el primero llega: margen de gracia", step(150, 0, 3, 2, true) == "ending" and D.endsAt == 150 + R.GraceSeconds)
check("sigue durante el margen", step(160, 0, 3, 2, true) == nil)
check("fin por tiempo", step(150 + R.GraceSeconds, 0, 3, 2, true) == "finish" and D.state == "Waiting")
check("tras la carrera, con gente en el lobby, nueva cuenta", step(176, 2, 0, 0, false) == "countdown")

local E = RaceDirector.new(R)
stepDirector(E, 0, 1, 0, 0, false)
stepDirector(E, R.CountdownSeconds, 1, 0, 0, false)
stepDirector(E, R.CountdownSeconds + R.LaunchSeconds, 0, 1, 1, false)
check("un solo corredor: al terminar acaba sin margen", stepDirector(E, 200, 0, 1, 0, true) == "finish")

local F = RaceDirector.new(R)
stepDirector(F, 0, 1, 0, 0, false)
stepDirector(F, R.CountdownSeconds, 1, 0, 0, false)
stepDirector(F, R.CountdownSeconds + R.LaunchSeconds, 0, 2, 2, false)
check("si todos se van, la carrera termina", stepDirector(F, 60, 0, 0, 0, false) == "finish")
