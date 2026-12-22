-- Física del bote de hielo (pura, sin servicios de Roblox): se prueba con
-- `luau tests/luau/run-boat-physics-tests.luau`.
--
-- Modelo (inspirado en el bote de hielo de Minecraft):
--  * Poca resistencia al avance: el bote sigue deslizando mucho tiempo al soltar el acelerador.
--  * Poco agarre lateral: al girar, la velocidad no sigue al morro de golpe, sino que se
--    "arrastra" y se alinea poco a poco (derrape).
--  * Inercia de giro: la velocidad de guiñada sube y baja suavemente (no gira de golpe).
--  * A más velocidad, el giro máximo baja (curvas amplias).
--  * Turbo (Shift, ilimitado): más empuje y más velocidad máxima, pero con menos giro, más
--    inercia de giro y menos agarre, así que complica las curvas.
-- Las colisiones y los rebotes (con muros y con otros botes) los resuelve el motor de Roblox.
-- Unidades: studs y segundos. El eje de avance es (fx, fz), unitario.

local BoatPhysics = {}

local function lerp(a: number, b: number, t: number): number
	return a + (b - a) * t
end

-- Factor de giro según velocidad: a baja velocidad gira a medias, el máximo está al 25 % de la
-- velocidad de referencia y baja hasta HighSpeedTurnScale a tope de velocidad.
local function turnScale(speed: number, p): number
	local t = math.clamp(speed / p.MaxSpeed, 0, 1)
	if t < 0.25 then
		return lerp(0.5, 1, t / 0.25)
	end
	return lerp(1, p.HighSpeedTurnScale, (t - 0.25) / 0.75)
end

-- Velocidad máxima real con el acelerador a fondo (equilibrio entre empuje y resistencia).
-- boost: 0 = sin turbo, 1 = turbo a fondo.
function BoatPhysics.topSpeed(p, boost: number?): number
	local b = boost or 0
	local accel = lerp(p.Acceleration, p.BoostAcceleration, b)
	local reference = lerp(p.MaxSpeed, p.BoostMaxSpeed, b)
	return accel / (accel / reference + p.RollingDrag)
end

-- Aceleración horizontal que produce la gravedad al rodar sobre una pendiente de normal (nx, ny, nz).
-- Sin fricción, el bote sube frenándose y baja acelerando; `factor` suaviza el efecto (1 = gravedad real).
function BoatPhysics.slopeAcceleration(nx: number, ny: number, nz: number, gravity: number, factor: number)
	local g = gravity * factor
	return g * nx * ny, g * nz * ny
end

-- Componente vertical que hace tangente al suelo una velocidad horizontal (vx, vz).
function BoatPhysics.tangentVertical(nx: number, ny: number, nz: number, vx: number, vz: number): number
	if ny < 0.2 then
		return 0
	end
	return -(nx * vx + nz * vz) / ny
end

-- Pad de impulso: empuja hacia delante hasta PadSpeed (nunca frena si ya se va más rápido) para que
-- las subidas no hagan perder el impulso. Devuelve vx, vz nuevos.
function BoatPhysics.padBoost(vx: number, vz: number, fx: number, fz: number, dt: number, p): (number, number)
	local vf = vx * fx + vz * fz
	if vf >= p.PadSpeed then
		return vx, vz
	end
	local gain = math.min(p.PadAcceleration * dt, p.PadSpeed - vf)
	return vx + fx * gain, vz + fz * gain
end

-- Un paso de simulación.
--   vx, vz     velocidad horizontal actual del bote
--   yawRate    velocidad de giro actual (rad/s, positivo = antihorario visto desde arriba)
--   fx, fz     vector unitario hacia donde apunta el morro
--   throttle   -1..1 (adelante / marcha atrás o freno)
--   steer      -1..1 (positivo = derecha)
--   brake      true = freno de mano (frena también el deslizamiento lateral)
--   boost      0..1 intensidad del turbo (el cliente lo suaviza al pulsar/soltar Shift)
-- Devuelve vx, vz, yawRate nuevos.
function BoatPhysics.step(
	vx: number,
	vz: number,
	yawRate: number,
	fx: number,
	fz: number,
	throttle: number,
	steer: number,
	brake: boolean,
	boost: number,
	dt: number,
	p
): (number, number, number)
	throttle = math.clamp(throttle, -1, 1)
	steer = math.clamp(steer, -1, 1)
	boost = math.clamp(boost, 0, 1)

	local accel = lerp(p.Acceleration, p.BoostAcceleration, boost)
	local reference = lerp(p.MaxSpeed, p.BoostMaxSpeed, boost)
	local grip = p.LateralGrip * lerp(1, p.BoostGripScale, boost)

	-- Eje lateral (perpendicular al morro).
	local sx, sz = -fz, fx
	local vf = vx * fx + vz * fz -- velocidad hacia delante
	local vs = vx * sx + vz * sz -- velocidad lateral (derrape)

	-- Empuje.
	if throttle > 0 then
		local headroom = math.clamp(1 - vf / reference, 0, 1)
		vf += accel * throttle * headroom * dt
	elseif throttle < 0 then
		if vf > 0.5 then
			-- Primero frena, sin pasar a marcha atrás en el mismo paso.
			vf = math.max(vf - p.BrakeDecel * -throttle * dt, 0)
		else
			local headroom = math.clamp(1 - -vf / p.MaxReverseSpeed, 0, 1)
			vf -= p.ReverseAcceleration * -throttle * headroom * dt
		end
	end

	if brake then
		local cut = p.BrakeDecel * dt
		vf = if vf > 0 then math.max(vf - cut, 0) else math.min(vf + cut, 0)
		vs = if vs > 0 then math.max(vs - cut, 0) else math.min(vs + cut, 0)
	end

	-- Resistencia al avance y agarre lateral (exponenciales: no dependen del dt).
	vf *= math.exp(-p.RollingDrag * dt)
	vs *= math.exp(-grip * dt)

	-- Giro con inercia (el turbo reduce el giro máximo y lo hace más lento de iniciar y de quitar).
	local speed = math.sqrt(vf * vf + vs * vs)
	local maxRate = p.MaxYawRate * lerp(1, p.BoostTurnScale, boost)
	local target = -steer * maxRate * turnScale(speed, p)
	local response = if steer ~= 0 then p.YawResponse else p.YawRelease
	response *= lerp(1, p.BoostYawInertia, boost)
	yawRate += (target - yawRate) * (1 - math.exp(-response * dt))

	-- Tope suave de velocidad total (sobre la velocidad máxima con turbo, para no frenar en seco
	-- al soltar Shift: el bote pierde la velocidad extra solo por la resistencia).
	local limit = p.BoostMaxSpeed * 1.1
	if speed > limit then
		local k = limit / speed
		vf *= k
		vs *= k
	end

	return vf * fx + vs * sx, vf * fz + vs * sz, yawRate
end

-- Ángulo con signo (rad) entre el rumbo del circuito (dx, dz) y el morro (lx, lz).
-- Positivo = el morro apunta a la derecha del circuito (el mismo sentido que girar con D).
function BoatPhysics.headingError(dx: number, dz: number, lx: number, lz: number): number
	return math.atan2(dx * lz - dz * lx, dx * lx + dz * lz)
end

-- Limita el giro del jugador para que no pueda apuntar el bote contra el sentido del circuito.
-- Girar hacia donde ya se desvía se va apagando entre `soft` y `hard` (rad); girar de vuelta hacia
-- delante siempre se permite. Los choques giran el bote con normalidad: esto solo filtra el volante.
function BoatPhysics.limitSteer(steer: number, err: number, soft: number, hard: number): number
	if steer * err <= 0 then
		return steer
	end
	local factor = math.clamp((hard - math.abs(err)) / (hard - soft), 0, 1)
	return steer * factor
end

-- Dirección (x, z) del circuito girada hasta `err` rad, con `err` limitado a ±maxAngle.
-- La cámara la usa para no darse la vuelta con el bote: se queda como siempre, fija al circuito.
function BoatPhysics.limitedDirection(dx: number, dz: number, err: number, maxAngle: number): (number, number)
	local theta = math.atan2(dz, dx) + math.clamp(err, -maxAngle, maxAngle)
	return math.cos(theta), math.sin(theta)
end

-- Ayuda de giro (rad/s, + = antihorario) que reorienta el BOTE hacia delante cuando se desvía mucho del
-- circuito: nada hasta `start`, y sube suavemente hasta `rate` en `full`. Es el margen del jugador.
function BoatPhysics.redirectYaw(err: number, start: number, full: number, rate: number): number
	local t = math.clamp((math.abs(err) - start) / (full - start), 0, 1)
	return math.sign(err) * rate * t * t * (3 - 2 * t)
end

-- Despegue: el bote iba subiendo (`prevVy`, velocidad vertical tangente al suelo del frame anterior) y
-- el suelo de ahora cae o sube mucho menos (`tangentVy`). En una cresta suave la diferencia es pequeña;
-- en el labio de una rampa de salto supera el umbral.
function BoatPhysics.launched(prevVy: number, tangentVy: number, p): boolean
	return prevVy - tangentVy > p.LaunchThreshold
end

-- Velocidad vertical a sumar cada frame en el aire para que el motor (que aplica la gravedad completa)
-- deje una gravedad efectiva de AirGravityScale * g.
function BoatPhysics.airLift(gravity: number, dt: number, p): number
	return gravity * (1 - p.AirGravityScale) * dt
end

-- Aterrizaje: cerca del suelo (altura sobre él <= flotación + margen) y sin subir.
function BoatPhysics.landed(heightAboveGround: number, vy: number, p): boolean
	return heightAboveGround <= p.HoverHeight + p.LandingMargin and vy <= 0
end

return BoatPhysics
