-- Pruebas del viñeteado de velocidad, sin Roblox.
--   luau tests/luau/run-speedfeel-tests.luau
local SpeedFeel = require("../../src/ReplicatedStorage/Shared/SpeedFeel")

local function check(name, condition)
	if not condition then
		error("FAIL " .. name, 2)
	end
	print("PASS " .. name)
end

local function near(a, b, tolerance)
	return math.abs(a - b) <= (tolerance or 1e-9)
end

check("parado no hay efecto", SpeedFeel.intensity(0) == 0)
check("bajo el umbral no hay efecto", SpeedFeel.intensity(SpeedFeel.SpeedStart) == 0)
check("a velocidad completa el efecto es 1", near(SpeedFeel.intensity(SpeedFeel.SpeedFull), 1))
check("más allá de la velocidad completa se queda en 1", near(SpeedFeel.intensity(500), 1))
check("marcha atrás no hay efecto", SpeedFeel.intensity(-30) == 0)

local rising = true
local previous = -1
for speed = 0, 140, 5 do
	local value = SpeedFeel.intensity(speed)
	if value < previous then
		rising = false
	end
	previous = value
end
check("el efecto nunca baja al subir la velocidad", rising)

check("el suavizado no se pasa del objetivo", SpeedFeel.smooth(0, 1, 0.016) < 1 and SpeedFeel.smooth(0, 1, 0.016) > 0)
check("el suavizado con dt=0 no se mueve", SpeedFeel.smooth(0.3, 1, 0) == 0.3)
check("el suavizado llega casi al objetivo con el tiempo", near(SpeedFeel.smooth(0, 1, 10), 1, 1e-6))
check(
	"el suavizado da lo mismo a 30 y a 60 FPS",
	near(SpeedFeel.smooth(SpeedFeel.smooth(0, 1, 1 / 60), 1, 1 / 60), SpeedFeel.smooth(0, 1, 1 / 30), 1e-9)
)

check("sin efecto el viñeteado es invisible", SpeedFeel.vignetteTransparency(0) == 1)
check("con efecto completo es sutil (nunca opaco)", SpeedFeel.vignetteTransparency(1) >= 0.5)
check("la transparencia queda entre 0 y 1", SpeedFeel.vignetteTransparency(5) >= 0 and SpeedFeel.vignetteTransparency(-5) <= 1)
