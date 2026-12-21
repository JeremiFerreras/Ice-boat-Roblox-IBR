-- Cliente: aplica el aspecto visual (luz, cielo y atmósfera) con el ciclo día/atardecer.
--
-- Es igual para todos los jugadores. La hora sale de workspace:GetServerTimeNow(): no se replica
-- nada y el servidor no hace trabajo. Las propiedades solo se reescriben cuando la mezcla ha
-- cambiado lo suficiente (Atmosphere.BlendStep), no en cada fotograma.
-- Los valores están en ReplicatedStorage/Shared/Atmosphere.
local CollectionService = game:GetService("CollectionService")
local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Atmosphere = require(ReplicatedStorage.Shared.Atmosphere)

local function color(rgb: { number }): Color3
	return Color3.fromRGB(rgb[1], rgb[2], rgb[3])
end

-- Instancias de Lighting: se reutilizan si el lugar ya las trae.
local function ensure(className: string, name: string): any
	local existing = Lighting:FindFirstChild(name)
	if existing and existing.ClassName == className then
		return existing
	end
	local instance = Instance.new(className)
	instance.Name = name
	instance.Parent = Lighting
	return instance
end

local sky = ensure("Sky", "Sky")
sky.StarCount = 0 -- solo hay día y atardecer
local air = ensure("Atmosphere", "Atmosphere")
local grade = ensure("ColorCorrectionEffect", "IceColor")

Lighting.GlobalShadows = true

local look = Atmosphere.evaluate(Atmosphere.blendFactor(workspace:GetServerTimeNow()))
local lastBlend = Atmosphere.blendFactor(workspace:GetServerTimeNow())

-- Faros de los botes (los crea el servidor con la etiqueta BoatLight, apagados).
local function applyLight(light: Instance)
	if not light:IsA("Light") then
		return
	end
	local brightness = look.Boat.LightBrightness
	light.Brightness = brightness
	light.Enabled = brightness > 0.05
end

local function applyLook()
	local l = look.Lighting
	Lighting.ClockTime = l.ClockTime
	Lighting.Brightness = l.Brightness
	Lighting.ExposureCompensation = l.ExposureCompensation
	Lighting.Ambient = color(l.Ambient)
	Lighting.OutdoorAmbient = color(l.OutdoorAmbient)
	Lighting.ColorShift_Top = color(l.ColorShiftTop)
	Lighting.EnvironmentDiffuseScale = l.EnvironmentDiffuseScale
	Lighting.EnvironmentSpecularScale = l.EnvironmentSpecularScale
	Lighting.ShadowSoftness = l.ShadowSoftness

	local a = look.Atmosphere
	air.Density = a.Density
	air.Offset = a.Offset
	air.Color = color(a.Color)
	air.Decay = color(a.Decay)
	air.Glare = a.Glare
	air.Haze = a.Haze

	local c = look.ColorCorrection
	grade.Brightness = c.Brightness
	grade.Contrast = c.Contrast
	grade.Saturation = c.Saturation
	grade.TintColor = color(c.TintColor)

	for _, light in CollectionService:GetTagged("BoatLight") do
		applyLight(light)
	end
end

CollectionService:GetInstanceAddedSignal("BoatLight"):Connect(applyLight)
applyLook()

-- Una cuenta por fotograma; las propiedades solo se reescriben cuando la mezcla ha cambiado.
RunService.Heartbeat:Connect(function()
	local w = Atmosphere.blendFactor(workspace:GetServerTimeNow())
	if math.abs(w - lastBlend) >= Atmosphere.BlendStep then
		lastBlend = w
		look = Atmosphere.evaluate(w)
		applyLook()
	end
end)
