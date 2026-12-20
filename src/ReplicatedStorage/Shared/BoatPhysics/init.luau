-- Física del bote de hielo (pura, sin servicios de Roblox): se prueba con
-- `luau tests/luau/run-boat-physics-tests.luau`.
--
-- Modelo (inspirado en el bote de hielo de Minecraft):
--  * Poca resistencia al avance: el bote sigue deslizando mucho tiempo al soltar el acelerador.
--  * Poco agarre lateral: al girar, la velocidad no sigue al morro de golpe, sino que se
--    "arrastra" y se alinea poco a poco (derrape).
--  * Inercia de giro: la velocidad de guiñada sube y baja suavemente (no gira de golpe).
--  * A más velocidad, el giro máximo baja (curvas amplias).
-- Las colisiones y los rebotes los resuelve el motor de Roblox (elasticidad de bote y paredes).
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
function BoatPhysics.topSpeed(p): number
	return p.Acceleration / (p.Acceleration / p.MaxSpeed + p.RollingDrag)
end

-- Un paso de simulación.
--   vx, vz     velocidad horizontal actual del bote
--   yawRate    velocidad de giro actual (rad/s, positivo = antihorario visto desde arriba)
--   fx, fz     vector unitario hacia donde apunta el morro
--   throttle   -1..1 (adelante / marcha atrás o freno)
--   steer      -1..1 (positivo = derecha)
--   brake      true = freno de mano (frena también el deslizamiento lateral)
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
	dt: number,
	p
): (number, number, number)
	throttle = math.clamp(throttle, -1, 1)
	steer = math.clamp(steer, -1, 1)

	-- Eje lateral (perpendicular al morro).
	local sx, sz = -fz, fx
	local vf = vx * fx + vz * fz -- velocidad hacia delante
	local vs = vx * sx + vz * sz -- velocidad lateral (derrape)

	-- Empuje.
	if throttle > 0 then
		local headroom = math.clamp(1 - vf / p.MaxSpeed, 0, 1)
		vf += p.Acceleration * throttle * headroom * dt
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
	vs *= math.exp(-p.LateralGrip * dt)

	-- Giro con inercia.
	local speed = math.sqrt(vf * vf + vs * vs)
	local target = -steer * p.MaxYawRate * turnScale(speed, p)
	local response = if steer ~= 0 then p.YawResponse else p.YawRelease
	yawRate += (target - yawRate) * (1 - math.exp(-response * dt))

	-- Tope suave de velocidad total.
	local limit = p.MaxSpeed * 1.1
	if speed > limit then
		local k = limit / speed
		vf *= k
		vs *= k
	end

	return vf * fx + vs * sx, vf * fz + vs * sz, yawRate
end

return BoatPhysics
