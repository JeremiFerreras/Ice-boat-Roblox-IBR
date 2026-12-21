-- Aspecto visual del juego: luz, cielo y atmósfera, con un ciclo automático entre dos vistas
-- (día claro y atardecer). Es sutil y frío a propósito: sin bloom ni rayos de sol, poca saturación,
-- algo más de contraste y niebla fina en la distancia. Es igual para todos los jugadores.
--
-- Sin servicios de Roblox: se prueba con `luau tests/luau/run-atmosphere-tests.luau`.
-- Los colores son { r, g, b } de 0 a 255; el cliente los convierte (StarterPlayerScripts/AtmosphereClient).
-- Cada vista (Day, Sunset) debe tener exactamente los mismos campos y todos numéricos: así se pueden
-- mezclar. Para añadir una vista nueva, añádela a Looks y ajusta `evaluate`.
local Atmosphere = {}

-- Duración de un ciclo completo: día claro -> atardecer -> día claro (segundos).
Atmosphere.CycleSeconds = 480

-- Cuánto debe cambiar la mezcla para volver a aplicar todas las propiedades (menos trabajo por fotograma).
Atmosphere.BlendStep = 0.003

local DAY = {
	Lighting = {
		ClockTime = 10.5,
		Brightness = 2.4,
		ExposureCompensation = -0.15,
		Ambient = { 68, 76, 90 },
		OutdoorAmbient = { 100, 114, 132 },
		ColorShiftTop = { 0, 0, 0 },
		EnvironmentDiffuseScale = 0.6,
		EnvironmentSpecularScale = 0.4,
		ShadowSoftness = 0.3,
	},
	Atmosphere = {
		Density = 0.32,
		Offset = 0.2,
		Color = { 185, 200, 220 },
		Decay = { 95, 105, 120 },
		Glare = 0,
		Haze = 1.0,
	},
	ColorCorrection = { Brightness = 0, Contrast = 0.12, Saturation = -0.1, TintColor = { 240, 246, 255 } },
	-- Faros del bote: apagados de día, ligeros al atardecer.
	Boat = { LightBrightness = 0 },
}

local SUNSET = {
	Lighting = {
		ClockTime = 17.3,
		Brightness = 1.9,
		ExposureCompensation = -0.1,
		Ambient = { 78, 72, 82 },
		OutdoorAmbient = { 122, 104, 104 },
		ColorShiftTop = { 45, 25, 10 },
		EnvironmentDiffuseScale = 0.55,
		EnvironmentSpecularScale = 0.5,
		ShadowSoftness = 0.4,
	},
	Atmosphere = {
		Density = 0.36,
		Offset = 0.1,
		Color = { 225, 185, 160 },
		Decay = { 110, 85, 80 },
		Glare = 0.2,
		Haze = 1.5,
	},
	ColorCorrection = { Brightness = 0, Contrast = 0.14, Saturation = -0.05, TintColor = { 255, 242, 230 } },
	Boat = { LightBrightness = 1.4 },
}

Atmosphere.Looks = { Day = DAY, Sunset = SUNSET }

local function blend(a: any, b: any, t: number): any
	if type(a) == "number" then
		return a + (b - a) * t
	end
	local out = {}
	for key, value in a do
		out[key] = blend(value, b[key], t)
	end
	return out
end

-- Mezcla entre vistas a partir del tiempo del servidor (todos los jugadores ven lo mismo, sin
-- replicar nada): 0 = día claro, 1 = atardecer. Se queda un rato en cada extremo para poder jugar.
function Atmosphere.blendFactor(serverTime: number): number
	local t = (serverTime % Atmosphere.CycleSeconds) / Atmosphere.CycleSeconds
	local w = 0.5 - 0.5 * math.cos(2 * math.pi * t)
	return w * w * (3 - 2 * w)
end

-- Vista completa para una mezcla w (0 = día, 1 = atardecer).
function Atmosphere.evaluate(w: number)
	return blend(DAY, SUNSET, math.clamp(w, 0, 1))
end

return Atmosphere
