-- Pruebas de la física del bote sin Roblox. Ejecutar: luau tests/luau/run-boat-physics-tests.luau
local BoatPhysics = require("../../src/ReplicatedStorage/Shared/BoatPhysics")
local Config = require("../../src/ReplicatedStorage/Shared/Config")

local P = Config.Boat
local DT = 1 / 60

local function check(name, condition)
	if not condition then
		error("FAIL " .. name, 2)
	end
	print("PASS " .. name)
end

-- Simula `seconds` con el bote apuntando por ahora a +X y actualizando el morro con el giro.
local function simulate(seconds, throttle, steer, brake, start, boost)
	local s = start or { vx = 0, vz = 0, yaw = 0, rate = 0 }
	local steps = math.floor(seconds / DT)
	for _ = 1, steps do
		-- Morro: yaw = 0 apunta a +X (convención propia de la prueba).
		local fx, fz = math.cos(s.yaw), -math.sin(s.yaw)
		s.vx, s.vz, s.rate = BoatPhysics.step(s.vx, s.vz, s.rate, fx, fz, throttle, steer, brake, boost or 0, DT, P)
		s.yaw += s.rate * DT
	end
	return s
end

local function speed(s)
	return math.sqrt(s.vx * s.vx + s.vz * s.vz)
end

local top = BoatPhysics.topSpeed(P)
check("velocidad máxima normal entre 55 y 70 studs/s", top > 55 and top < 70)
local boostTop = BoatPhysics.topSpeed(P, 1)
check("con turbo la velocidad máxima es al menos 50 % mayor", boostTop > top * 1.5 and boostTop < 115)

local s = simulate(10, 1, 0, false)
check("acelerador a fondo llega cerca de la velocidad máxima", speed(s) > top * 0.97 and speed(s) <= top * 1.01)

local early = simulate(1, 1, 0, false)
check("en 1 s ya va rápido pero no al máximo", speed(early) > 15 and speed(early) < top * 0.6)

-- Inercia: al soltar el acelerador sigue deslizando.
local coast = simulate(3, 0, 0, false, simulate(10, 1, 0, false))
check("tras 3 s sin acelerar conserva más del 55 % de la velocidad", speed(coast) > top * 0.55)

-- Freno.
local cruising = simulate(10, 1, 0, false)
local braked = simulate(1, -1, 0, false, { vx = cruising.vx, vz = cruising.vz, yaw = cruising.yaw, rate = 0 })
local brakedForward = braked.vx * math.cos(braked.yaw) - braked.vz * math.sin(braked.yaw)
check("S frena con calma: en 1 s pierde entre 20 % y 50 % y sigue avanzando", brakedForward > 0 and speed(braked) < speed(cruising) * 0.8 and speed(braked) > speed(cruising) * 0.5)
local held = simulate(6, -1, 0, false, { vx = cruising.vx, vz = cruising.vz, yaw = cruising.yaw, rate = 0 })
local heldForward = held.vx * math.cos(held.yaw) - held.vz * math.sin(held.yaw)
check("manteniendo S tras detenerse entra en marcha atrás", heldForward < -5)
local handbrake = simulate(4, 0, 0, true, simulate(10, 1, 0, false))
check("el freno de mano detiene el bote", speed(handbrake) < 1)

-- Marcha atrás limitada.
local reverse = simulate(8, -1, 0, false)
check("la marcha atrás no pasa de su máximo", speed(reverse) <= P.MaxReverseSpeed + 0.5 and speed(reverse) > 5)

-- Inercia de giro: no gira de golpe y sigue girando un rato al soltar.
local fast = simulate(8, 1, 0, false)
local turning = simulate(0.1, 1, 1, false, fast)
check("el giro no es instantáneo", math.abs(turning.rate) < P.MaxYawRate * 0.6)
local steady = simulate(2, 1, 1, false, fast)
check("girando se acerca al máximo de giro de esa velocidad", math.abs(steady.rate) > P.MaxYawRate * 0.4)
local released = simulate(0.2, 1, 0, false, steady)
check("al soltar la dirección sigue girando un momento", math.abs(released.rate) > 0.05)

-- Derrape: con el bote girado, la velocidad todavía apunta casi hacia donde iba.
local before = simulate(8, 1, 0, false)
local slide = simulate(0.4, 0, 1, false, before)
local heading = math.atan2(-math.sin(slide.yaw), math.cos(slide.yaw))
local travel = math.atan2(slide.vz, slide.vx)
local drift = math.abs(math.atan2(math.sin(heading - travel), math.cos(heading - travel)))
check("derrapa: el rumbo de la velocidad queda detrás del morro", drift > 0.1)
local regrip = simulate(3, 0, 0, false, slide)
local heading2 = math.atan2(-math.sin(regrip.yaw), math.cos(regrip.yaw))
local travel2 = math.atan2(regrip.vz, regrip.vx)
local drift2 = math.abs(math.atan2(math.sin(heading2 - travel2), math.cos(heading2 - travel2)))
check("recupera agarre: el derrape baja con el tiempo", drift2 < drift)

-- El giro máximo es el mayor a velocidad media y baja a tope de velocidad.
local midTurn = simulate(0.6, 0, 1, false, { vx = P.MaxSpeed * 0.25, vz = 0, yaw = 0, rate = 0 })
local fastTurn = simulate(0.6, 0, 1, false, simulate(10, 1, 0, false))
check("a tope de velocidad el giro máximo es menor que a velocidad media", math.abs(fastTurn.rate) < math.abs(midTurn.rate))

-- Robustez: dt grande o entradas fuera de rango no producen NaN ni velocidades absurdas.
local vx, vz, rate = BoatPhysics.step(500, -500, 50, 1, 0, 5, -9, false, 7, 1, P)
check("entradas extremas no producen NaN", vx == vx and vz == vz and rate == rate)
check("tope de velocidad", math.sqrt(vx * vx + vz * vz) <= P.BoostMaxSpeed * 1.1 + 0.001)

-- Turbo: más rápido, pero complica los giros.
local boosted = simulate(14, 1, 0, false, nil, 1)
check("con turbo supera claramente la velocidad normal", speed(boosted) > top * 1.4)

local normalTurn = simulate(0.8, 0, 1, false, { vx = 60, vz = 0, yaw = 0, rate = 0 }, 0)
local boostTurn = simulate(0.8, 0, 1, false, { vx = 60, vz = 0, yaw = 0, rate = 0 }, 1)
check("con turbo gira menos a la misma velocidad", math.abs(boostTurn.rate) < math.abs(normalTurn.rate) * 0.8)

local function retainedAfterRelease(boost)
	local turning = simulate(1.5, 0, 1, false, { vx = 60, vz = 0, yaw = 0, rate = 0 }, boost)
	local before = math.abs(turning.rate)
	local after = math.abs(simulate(0.3, 0, 0, false, turning, boost).rate)
	return after / before
end
check("con turbo el giro tarda más en apagarse al soltar", retainedAfterRelease(1) > retainedAfterRelease(0))

local function lateralSpeed(state)
	local fx, fz = math.cos(state.yaw), -math.sin(state.yaw)
	return math.abs(state.vx * -fz + state.vz * fx)
end
local function lateralRetained(boost)
	local turning = simulate(1.2, 0, 1, false, { vx = 60, vz = 0, yaw = 0, rate = 0 }, boost)
	local before = lateralSpeed(turning)
	turning.rate = 0
	return lateralSpeed(simulate(0.5, 0, 0, false, turning, boost)) / before
end
check("con turbo el derrape dura más (menos agarre lateral)", lateralRetained(1) > lateralRetained(0))
local driftNormal, driftBoost = lateralRetained(0), lateralRetained(1)
print(string.format("info: deriva normal %.2f, turbo %.2f, retiene normal %.2f, turbo %.2f;", driftNormal, driftBoost, retainedAfterRelease(0), retainedAfterRelease(1)))
print(string.format("info: top normal %.1f, top turbo %.1f, giro normal %.2f, giro turbo %.2f", top, boostTop, normalTurn.rate, boostTurn.rate))

-- Pendientes: sin fricción el bote frena al subir, acelera al bajar y no se mueve en plano.
local flatAx, flatAz = BoatPhysics.slopeAcceleration(0, 1, 0, 196.2, P.SlopeGravity)
check("en plano la gravedad no empuja", flatAx == 0 and flatAz == 0)
local angle = math.rad(10)
-- Rampa que sube hacia +X: la normal se inclina hacia -X.
local upAx = BoatPhysics.slopeAcceleration(-math.sin(angle), math.cos(angle), 0, 196.2, P.SlopeGravity)
check("subiendo una rampa de 10° frena (entre 5 y 12 studs/s²)", upAx < -5 and upAx > -12)
local downAx = BoatPhysics.slopeAcceleration(math.sin(angle), math.cos(angle), 0, 196.2, P.SlopeGravity)
check("bajando acelera lo mismo", math.abs(downAx + upAx) < 1e-9)
local vy = BoatPhysics.tangentVertical(-math.sin(angle), math.cos(angle), 0, 50, 0)
check("la velocidad se hace tangente a la rampa (sube ~tan 10°)", math.abs(vy - 50 * math.tan(angle)) < 0.01)

-- Subir con empuje normal es más lento que con turbo; una subida larga no lo detiene.
local function climb(boostAmount)
	local vx, vz, rate = 40, 0, 0
	for _ = 1, 60 * 10 do
		local ax = BoatPhysics.slopeAcceleration(-math.sin(angle), math.cos(angle), 0, 196.2, P.SlopeGravity)
		vx, vz, rate = BoatPhysics.step(vx + ax * DT, vz, rate, 1, 0, 1, 0, false, boostAmount, DT, P)
	end
	return vx
end
check("subiendo 10 s a 10° el bote sigue avanzando con y sin turbo", climb(0) > 15 and climb(1) > climb(0))

-- Subir la rampa más empinada del circuito (~11°) NO exige ir a tope: desde casi parado, con empuje
-- normal y sin turbo, el bote avanza y va ganando velocidad.
do
	local steep = math.rad(11)
	local nx, ny = -math.sin(steep), math.cos(steep)
	local vx, vz, rate = 5, 0, 0
	local minSpeed = math.huge
	for _ = 1, 60 * 12 do
		local ax, az = BoatPhysics.slopeAcceleration(nx, ny, 0, 196.2, P.SlopeGravity)
		vx, vz, rate = BoatPhysics.step(vx + ax * DT, vz + az * DT, rate, 1, 0, 1, 0, false, 0, DT, P)
		minSpeed = math.min(minSpeed, vx)
	end
	check("desde casi parado sube la rampa de 11° sin turbo y sin retroceder", minSpeed >= 5 and vx > 25)

	local standing = 0
	local sx = 0
	for _ = 1, 60 * 3 do
		local ax = BoatPhysics.slopeAcceleration(nx, ny, 0, 196.2, P.SlopeGravity)
		sx = BoatPhysics.step(sx + ax * DT, 0, 0, 1, 0, 1, 0, false, 0, DT, P)
		standing = sx
	end
	check("parado en la rampa, al acelerar arranca hacia arriba", standing > 10)
	print(string.format("info: velocidad subiendo 12 s a 11° desde 5 studs/s: %.1f", vx))
end

-- Pads de impulso: empujan hasta PadSpeed y nunca frenan.
do
	local vx, vz = 50, 0
	for _ = 1, 60 * 0.3 do
		vx, vz = BoatPhysics.padBoost(vx, vz, 1, 0, DT, P)
	end
	check("un pad sube la velocidad de 50 a más de 65 en 0,3 s", vx > 65 and vx <= P.PadSpeed + 1e-9)
	local fx, fz = BoatPhysics.padBoost(90, 0, 1, 0, DT, P)
	check("un pad no frena si ya se va más rápido que PadSpeed", fx == 90 and fz == 0)
	local gx, gz = BoatPhysics.padBoost(30, 30, 0.7071, 0.7071, DT, P)
	check("el pad empuja en la dirección del morro", gx > 30 and gz > 30 and math.abs((gx - 30) - (gz - 30)) < 0.01)
end

-- Subida con pads: en la subida más larga (sin turbo) el bote mantiene el impulso de la bajada.
do
	local angle = math.rad(7.1) -- pendiente máxima de la Subida
	local nx, ny = -math.sin(angle), math.cos(angle)
	local function climbWithPads(withPads)
		local vx, vz, rate = 62, 0, 0
		local lowest = math.huge
		for frame = 1, 60 * 8 do
			local ax, az = BoatPhysics.slopeAcceleration(nx, ny, 0, 196.2, P.SlopeGravity)
			vx, vz, rate = BoatPhysics.step(vx + ax * DT, vz + az * DT, rate, 1, 0, 1, 0, false, 0, DT, P)
			-- un pad cada 1,6 s (unos 100 studs) durante 0,25 s
			if withPads and (frame % 96) < 15 then
				vx, vz = BoatPhysics.padBoost(vx, vz, 1, 0, DT, P)
			end
			lowest = math.min(lowest, vx)
		end
		return lowest
	end
	check("con pads la velocidad mínima en la subida es mayor que sin ellos", climbWithPads(true) > climbWithPads(false))
	check("la subida suave no frena por debajo de 50 studs/s con pads", climbWithPads(true) > 50)
end

-- Sentido del circuito: el volante no puede apuntar el bote hacia atrás.
do
	local soft, hard = P.SteerSoftAngle, P.SteerHardAngle
	-- circuito hacia +x; morro a 30° a la derecha (+z)
	local err = BoatPhysics.headingError(1, 0, math.cos(math.rad(30)), math.sin(math.rad(30)))
	check("morro a la derecha del circuito da error positivo", math.abs(err - math.rad(30)) < 1e-6)
	check("de frente el volante pasa entero", BoatPhysics.limitSteer(1, 0, soft, hard) == 1)
	check("girar hacia delante siempre se permite", BoatPhysics.limitSteer(-1, math.rad(150), soft, hard) == -1)
	check("pasado el límite duro no se puede girar más hacia atrás", BoatPhysics.limitSteer(1, hard + 0.1, soft, hard) == 0)
	check("entre el límite suave y el duro el volante se apaga", BoatPhysics.limitSteer(1, (soft + hard) / 2, soft, hard) == 0.5)
	check("lo mismo hacia la izquierda", BoatPhysics.limitSteer(-1, -(hard + 0.1), soft, hard) == 0)

	-- Simulación: mantener D a máxima velocidad nunca deja el morro más allá del límite duro (+ margen).
	local vx, vz, yaw, fx, fz = 60, 0, 0, 1, 0
	local worst = 0
	for _ = 1, 60 * 12 do
		local e = BoatPhysics.headingError(1, 0, fx, fz)
		local steer = BoatPhysics.limitSteer(1, e, soft, hard)
		vx, vz, yaw = BoatPhysics.step(vx, vz, yaw, fx, fz, 1, steer, false, 0, DT, P)
		local a = math.atan2(fz, fx) - yaw * DT -- yaw + = antihorario; theta + = derecha
		fx, fz = math.cos(a), math.sin(a)
		worst = math.max(worst, math.abs(BoatPhysics.headingError(1, 0, fx, fz)))
	end
	check("mantener D no deja el morro más allá de ~100°", worst < hard + math.rad(8))
	check("el volante limitado nunca da la vuelta completa", worst < math.rad(120))

	-- Cámara: nunca se aparta más de CameraMaxYaw del rumbo del circuito.
	local cx, cz = BoatPhysics.limitedDirection(1, 0, math.rad(170), P.CameraMaxYaw)
	check("la cámara se queda a ≤70° aunque el bote mire hacia atrás", math.abs(math.atan2(cz, cx) - P.CameraMaxYaw) < 1e-6)
	cx, cz = BoatPhysics.limitedDirection(0, 1, -0.3, P.CameraMaxYaw)
	check("dentro del rango la cámara sigue al morro", math.abs(math.atan2(cz, cx) - (math.pi / 2 - 0.3)) < 1e-6)

	-- Ayuda de giro: sin efecto dentro del margen, empuja hacia delante fuera de él.
	local rs, rf, rr = P.RedirectStartAngle, P.RedirectFullAngle, P.RedirectRate
	check("dentro del margen no hay ayuda", BoatPhysics.redirectYaw(rs - 0.1, rs, rf, rr) == 0)
	check("bote a la derecha: la ayuda gira a la izquierda (+)", BoatPhysics.redirectYaw(rf, rs, rf, rr) == rr)
	check("bote a la izquierda: la ayuda gira a la derecha (-)", BoatPhysics.redirectYaw(-rf, rs, rf, rr) == -rr)
	check("la ayuda crece de forma continua", BoatPhysics.redirectYaw((rs + rf) / 2, rs, rf, rr) == rr / 2)

	-- Un bote de espaldas (170°) vuelve solo hacia delante.
	vx, vz, yaw, fx, fz = 30, 0, 0, math.cos(math.rad(170)), math.sin(math.rad(170))
	for _ = 1, 60 * 8 do
		local e = BoatPhysics.headingError(1, 0, fx, fz)
		local steer = BoatPhysics.limitSteer(0, e, soft, hard)
		vx, vz, yaw = BoatPhysics.step(vx, vz, yaw, fx, fz, 0, steer, false, 0, DT, P)
		yaw += BoatPhysics.redirectYaw(e, rs, rf, rr)
		local a = math.atan2(fz, fx) - yaw * DT
		fx, fz = math.cos(a), math.sin(a)
	end
	check("un bote de espaldas se reorienta solo a menos de 90° en 8 s", math.abs(BoatPhysics.headingError(1, 0, fx, fz)) < math.rad(90))
end
