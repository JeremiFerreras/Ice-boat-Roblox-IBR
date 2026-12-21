-- Sensación de velocidad: cuánto se nota el viñeteado de los bordes de la pantalla según la velocidad.
-- (El campo de visión ya lo abre BoatClient con la velocidad.)
--
-- Sin servicios de Roblox: se prueba con `luau tests/luau/run-speedfeel-tests.luau`.
local SpeedFeel = {}

SpeedFeel.SpeedStart = 25 -- studs/s a partir de los cuales empieza a notarse
SpeedFeel.SpeedFull = 100 -- studs/s con el efecto completo (turbo a fondo)
SpeedFeel.MaxAlpha = 0.4 -- opacidad máxima de los bordes: sutil
SpeedFeel.Response = 4 -- rapidez del suavizado (mayor = reacciona antes)

-- 0..1 según la velocidad, con arranque suave.
function SpeedFeel.intensity(speed: number): number
	local x = math.clamp((speed - SpeedFeel.SpeedStart) / (SpeedFeel.SpeedFull - SpeedFeel.SpeedStart), 0, 1)
	return x * x * (3 - 2 * x)
end

-- Acerca `current` a `target` sin depender de los FPS.
function SpeedFeel.smooth(current: number, target: number, dt: number): number
	return current + (target - current) * (1 - math.exp(-SpeedFeel.Response * dt))
end

-- Transparencia del viñeteado (1 = invisible).
function SpeedFeel.vignetteTransparency(intensity: number): number
	return 1 - SpeedFeel.MaxAlpha * math.clamp(intensity, 0, 1)
end

return SpeedFeel
