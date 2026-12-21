-- Pruebas del aspecto visual (ciclo día/atardecer y niveles de calidad), sin Roblox.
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

-- Calidad
check("PC con calidad automática: alto", Atmosphere.pickTier({ touch = false, gamepad = false, qualityLevel = 0 }) == "high")
check("móvil con calidad automática: bajo", Atmosphere.pickTier({ touch = true, gamepad = false, qualityLevel = 0 }) == "low")
check("consola con calidad automática: medio", Atmosphere.pickTier({ touch = false, gamepad = true, qualityLevel = 0 }) == "medium")
check("nivel gráfico 3: bajo", Atmosphere.pickTier({ touch = false, qualityLevel = 3 }) == "low")
check("nivel gráfico 6: medio", Atmosphere.pickTier({ touch = false, qualityLevel = 6 }) == "medium")
check("nivel gráfico 10: alto", Atmosphere.pickTier({ touch = false, qualityLevel = 10 }) == "high")
check("el nivel gráfico manda sobre el táctil", Atmosphere.pickTier({ touch = true, qualityLevel = 10 }) == "high")

for name, tier in Atmosphere.Tiers do
	check("el nivel " .. name .. " está completo", tier.BlendStep > 0 and tier.TrailLifetime > 0 and Atmosphere.TierLabels[name] ~= nil and tier.SparkleRate >= 0 and type(tier.Clouds) == "boolean")
end
check("bajo no usa bloom, rayos ni faros", not Atmosphere.Tiers.low.Bloom and not Atmosphere.Tiers.low.SunRays and not Atmosphere.Tiers.low.BoatLights)
check("bajo no usa nubes ni destellos", not Atmosphere.Tiers.low.Clouds and Atmosphere.Tiers.low.SparkleRate == 0)
check("alto tiene más destellos que medio", Atmosphere.Tiers.high.SparkleRate > Atmosphere.Tiers.medium.SparkleRate)

-- Bajada automática
check("alto baja a medio", Atmosphere.lowerTier("high") == "medium")
check("medio baja a bajo", Atmosphere.lowerTier("medium") == "low")
check("bajo no baja más", Atmosphere.lowerTier("low") == nil)
check("30 FPS en alto: bajar", Atmosphere.shouldDowngrade(30, "high"))
check("58 FPS en alto: no bajar", not Atmosphere.shouldDowngrade(58, "high"))
check("20 FPS en bajo: no hay a dónde bajar", not Atmosphere.shouldDowngrade(20, "low"))

-- Ajuste del jugador
check("el botón recorre auto, bajo, medio, alto y vuelve", (function()
	local setting = "auto"
	local seen = {}
	for _ = 1, 4 do
		setting = Atmosphere.nextSetting(setting)
		table.insert(seen, setting)
	end
	return table.concat(seen, ",") == "low,medium,high,auto"
end)())
check("un ajuste desconocido empieza por auto", Atmosphere.nextSetting("nada") == "auto")
check("auto usa el nivel detectado", Atmosphere.resolveTier("auto", "medium") == "medium")
check("un ajuste fijo manda sobre el detectado", Atmosphere.resolveTier("high", "low") == "high")
check("etiqueta en auto", Atmosphere.label("auto", "medium") == "Gráficos: Auto (Medio)")
check("etiqueta fija", Atmosphere.label("high", "low") == "Gráficos: Alto")
