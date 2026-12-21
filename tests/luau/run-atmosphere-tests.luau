-- Pruebas del aspecto visual (ciclo día/atardecer), sin Roblox.
--   luau tests/luau/run-atmosphere-tests.luau
local Atmosphere = require("../../src/ReplicatedStorage/Shared/Atmosphere")

local function check(name, condition)
	if not condition then
		error("FAIL " .. name, 2)
	end
	print("PASS " .. name)
end

local function near(a, b, tolerance)
	return math.abs(a - b) <= (tolerance or 1e-9)
end

-- Las dos vistas tienen los mismos campos y todos son números (si no, no se pueden mezclar).
local function sameShape(a, b)
	if type(a) == "number" then
		return type(b) == "number"
	end
	if type(a) ~= "table" or type(b) ~= "table" then
		return false
	end
	for key, value in a do
		if not sameShape(value, b[key]) then
			return false
		end
	end
	for key in b do
		if a[key] == nil then
			return false
		end
	end
	return true
end

check("Day y Sunset tienen la misma forma", sameShape(Atmosphere.Looks.Day, Atmosphere.Looks.Sunset))

-- Ciclo
check("t=0 es día claro", near(Atmosphere.blendFactor(0), 0))
check("mitad del ciclo es atardecer", near(Atmosphere.blendFactor(Atmosphere.CycleSeconds / 2), 1))
check("el ciclo es periódico", near(Atmosphere.blendFactor(100), Atmosphere.blendFactor(100 + Atmosphere.CycleSeconds * 3)))

local inRange = true
for t = 0, Atmosphere.CycleSeconds * 2, 7 do
	local w = Atmosphere.blendFactor(t)
	if w < 0 or w > 1 then
		inRange = false
	end
end
check("la mezcla siempre está entre 0 y 1", inRange)
check("BlendStep es positivo y pequeño", Atmosphere.BlendStep > 0 and Atmosphere.BlendStep < 0.05)

-- Mezcla de valores
local day = Atmosphere.Looks.Day
local sunset = Atmosphere.Looks.Sunset
check("evaluate(0) devuelve el día", near(Atmosphere.evaluate(0).Lighting.ClockTime, day.Lighting.ClockTime))
check("evaluate(1) devuelve el atardecer", near(Atmosphere.evaluate(1).Lighting.ClockTime, sunset.Lighting.ClockTime))
check(
	"evaluate(0.5) mezcla números",
	near(Atmosphere.evaluate(0.5).Lighting.ClockTime, (day.Lighting.ClockTime + sunset.Lighting.ClockTime) / 2)
)
check(
	"evaluate(0.5) mezcla cada componente de un color",
	near(Atmosphere.evaluate(0.5).Atmosphere.Color[2], (day.Atmosphere.Color[2] + sunset.Atmosphere.Color[2]) / 2)
)
check("evaluate limita w fuera de rango", near(Atmosphere.evaluate(7).Boat.LightBrightness, sunset.Boat.LightBrightness))
check("de día los faros están apagados", near(Atmosphere.evaluate(0).Boat.LightBrightness, 0))
check("evaluate no modifica las vistas", day.Lighting.ClockTime == 10.5)

-- Es sutil: sin bloom ni rayos de sol, poca saturación
check("no hay bloom ni rayos de sol", day.Bloom == nil and day.SunRays == nil)
check("la saturación no sube", day.ColorCorrection.Saturation <= 0 and sunset.ColorCorrection.Saturation <= 0)
