-- Aspecto visual del juego: luz, cielo, atmósfera y efectos de pantalla, con un ciclo automático
-- entre dos vistas (día claro y atardecer) y tres niveles de calidad gráfica.
--
-- Sin servicios de Roblox: se prueba con `luau tests/luau/run-atmosphere-tests.luau`.
-- Los colores son { r, g, b } de 0 a 255; el cliente los convierte (StarterPlayerScripts/AtmosphereClient).
-- Cada vista (Day, Sunset) debe tener exactamente los mismos campos y todos numéricos: así se pueden
-- mezclar. Para añadir una vista nueva, añádela a Looks y ajusta `evaluate`.
local Atmosphere = {}

-- Duración de un ciclo completo: día claro -> atardecer -> día claro (segundos).
Atmosphere.CycleSeconds = 480

local DAY = {
	Lighting = {
		ClockTime = 10.5,
		Brightness = 3,
		ExposureCompensation = 0,
		Ambient = { 88, 98, 112 },
		OutdoorAmbient = { 125, 140, 160 },
		ColorShiftTop = { 0, 0, 0 },
		EnvironmentDiffuseScale = 0.8,
		-- Reflejos del entorno sobre el hielo: suaves, no espejo.
		EnvironmentSpecularScale = 0.5,
		ShadowSoftness = 0.2,
	},
	Atmosphere = {
		Density = 0.3,
		Offset = 0.25,
		Color = { 199, 215, 235 },
		Decay = { 106, 112, 125 },
		Glare = 0.1,
		Haze = 1.2,
	},
	Bloom = { Intensity = 0.25, Size = 24, Threshold = 1.8 },
	ColorCorrection = { Brightness = 0, Contrast = 0.05, Saturation = 0.05, TintColor = { 255, 255, 255 } },
	SunRays = { Intensity = 0.05, Spread = 0.6 },
	-- Faros del bote: apagados de día, ligeros al atardecer.
	Boat = { LightBrightness = 0 },
}

local SUNSET = {
	Lighting = {
		ClockTime = 17.3,
		Brightness = 2.4,
		ExposureCompensation = 0.1,
		Ambient = { 96, 84, 92 },
		OutdoorAmbient = { 150, 112, 105 },
		ColorShiftTop = { 90, 45, 15 },
		EnvironmentDiffuseScale = 0.7,
		EnvironmentSpecularScale = 0.65,
		ShadowSoftness = 0.35,
	},
	Atmosphere = {
		Density = 0.38,
		Offset = 0.1,
		Color = { 255, 190, 150 },
		Decay = { 120, 80, 70 },
		Glare = 0.5,
		Haze = 1.8,
	},
	Bloom = { Intensity = 0.45, Size = 30, Threshold = 1.5 },
	ColorCorrection = { Brightness = 0, Contrast = 0.08, Saturation = 0.12, TintColor = { 255, 236, 215 } },
	SunRays = { Intensity = 0.18, Spread = 0.8 },
	Boat = { LightBrightness = 1.4 },
}

Atmosphere.Looks = { Day = DAY, Sunset = SUNSET }

-- Qué se activa en cada nivel. BlendStep es cuánto debe cambiar la mezcla para volver a aplicar
-- todas las propiedades (menos actualizaciones = menos trabajo en dispositivos flojos).
Atmosphere.Tiers = {
	low = {
		Shadows = false,
		Bloom = false,
		ColorCorrection = true,
		SunRays = false,
		BoatLights = false,
		TrailLifetime = 0.45,
		BlendStep = 0.01,
	},
	medium = {
		Shadows = true,
		Bloom = true,
		ColorCorrection = true,
		SunRays = false,
		BoatLights = true,
		TrailLifetime = 0.8,
		BlendStep = 0.004,
	},
	high = {
		Shadows = true,
		Bloom = true,
		ColorCorrection = true,
		SunRays = true,
		BoatLights = true,
		TrailLifetime = 1.1,
		BlendStep = 0.002,
	},
}

Atmosphere.TierLabels = { low = "Bajo", medium = "Medio", high = "Alto" }

-- Orden en el que el botón de gráficos recorre las opciones.
Atmosphere.Settings = { "auto", "low", "medium", "high" }

-- FPS medios por debajo de los cuales el modo Auto baja un nivel.
Atmosphere.MinFps = 40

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

-- Nivel inicial según el dispositivo. info = { touch, gamepad, qualityLevel }:
-- qualityLevel es el nivel gráfico de Roblox (1 a 10 en la práctica; 0 = automático).
function Atmosphere.pickTier(info): string
	local level = info.qualityLevel or 0
	if level > 0 then
		if level <= 4 then
			return "low"
		elseif level <= 8 then
			return "medium"
		end
		return "high"
	end
	if info.touch then
		return "low"
	end
	if info.gamepad then
		return "medium"
	end
	return "high"
end

function Atmosphere.lowerTier(tier: string): string?
	if tier == "high" then
		return "medium"
	elseif tier == "medium" then
		return "low"
	end
	return nil
end

function Atmosphere.shouldDowngrade(avgFps: number, tier: string): boolean
	return tier ~= "low" and avgFps < Atmosphere.MinFps
end

-- Ajuste elegido por el jugador: "auto" usa el nivel detectado; los demás lo fijan.
function Atmosphere.nextSetting(setting: string?): string
	for i, name in Atmosphere.Settings do
		if name == setting then
			return Atmosphere.Settings[i % #Atmosphere.Settings + 1]
		end
	end
	return Atmosphere.Settings[1]
end

function Atmosphere.resolveTier(setting: string?, autoTier: string): string
	if setting ~= nil and Atmosphere.Tiers[setting] then
		return setting
	end
	return autoTier
end

function Atmosphere.label(setting: string?, autoTier: string): string
	if setting ~= nil and Atmosphere.Tiers[setting] then
		return "Gráficos: " .. Atmosphere.TierLabels[setting]
	end
	return "Gráficos: Auto (" .. Atmosphere.TierLabels[autoTier] .. ")"
end

return Atmosphere
