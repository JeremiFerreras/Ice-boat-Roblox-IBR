-- Cliente: aplica el aspecto visual (luz, cielo, atmósfera y efectos) con el ciclo día/atardecer.
--
-- Todos los jugadores ven la misma hora porque el ciclo sale de workspace:GetServerTimeNow(): no se
-- replica nada y el servidor no hace trabajo. Las propiedades solo se reescriben cuando la mezcla ha
-- cambiado lo suficiente (BlendStep del nivel gráfico), no en cada fotograma.
--
-- Nivel gráfico: se detecta al entrar (nivel gráfico de Roblox, táctil, mando), el modo Auto baja un
-- nivel si los FPS son bajos, y el jugador puede fijarlo con el botón de GraphicsMenu.
-- Atributos del jugador (los lee GraphicsMenu y BoatEffects):
--   GraphicsSetting  "auto" | "low" | "medium" | "high"   lo elige el jugador
--   GraphicsAutoTier "low" | "medium" | "high"            el nivel detectado
--   GraphicsTier     "low" | "medium" | "high"            el que se aplica ahora
local CollectionService = game:GetService("CollectionService")
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Atmosphere = require(ReplicatedStorage.Shared.Atmosphere)

local player = Players.LocalPlayer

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

-- Cielo propio: se quitan las texturas del cielo por defecto de Roblox. El color del cielo lo da
-- Atmosphere (violeta y rosa), con un sol grande; sin estrellas porque solo hay día y atardecer.
local sky = ensure("Sky", "Sky")
for _, face in { "SkyboxBk", "SkyboxDn", "SkyboxFt", "SkyboxLf", "SkyboxRt", "SkyboxUp" } do
	sky[face] = ""
end
sky.StarCount = 0
sky.SunAngularSize = 30
local air = ensure("Atmosphere", "Atmosphere")
local bloom = ensure("BloomEffect", "IceBloom")
local grade = ensure("ColorCorrectionEffect", "IceColor")
local rays = ensure("SunRaysEffect", "IceSunRays")

-- Nubes de color (viven dentro de Terrain).
local clouds = workspace.Terrain:FindFirstChildOfClass("Clouds")
if not clouds then
	clouds = Instance.new("Clouds")
	clouds.Parent = workspace.Terrain
end

-- Destellos flotantes: un solo emisor dentro de una caja invisible que sigue a la cámara.
-- Solo existe en esta máquina (no se replica) y se apaga en calidad baja.
local sparkleBox = Instance.new("Part")
sparkleBox.Name = "FantasySparkles"
sparkleBox.Anchored = true
sparkleBox.CanCollide = false
sparkleBox.CanQuery = false
sparkleBox.CanTouch = false
sparkleBox.Transparency = 1
sparkleBox.Size = Vector3.new(90, 34, 90)
sparkleBox.Parent = workspace

local sparkles = Instance.new("ParticleEmitter")
sparkles.Name = "Sparkles"
sparkles.Lifetime = NumberRange.new(5, 8)
sparkles.Speed = NumberRange.new(0.5, 2)
sparkles.SpreadAngle = Vector2.new(180, 180)
sparkles.Acceleration = Vector3.new(0, 0.6, 0)
sparkles.LightEmission = 1
sparkles.LockedToPart = false
sparkles.Rate = 0
sparkles.Enabled = false
sparkles.Size = NumberSequence.new({
	NumberSequenceKeypoint.new(0, 0),
	NumberSequenceKeypoint.new(0.2, 0.45),
	NumberSequenceKeypoint.new(1, 0),
})
sparkles.Transparency = NumberSequence.new({
	NumberSequenceKeypoint.new(0, 1),
	NumberSequenceKeypoint.new(0.2, 0.25),
	NumberSequenceKeypoint.new(0.8, 0.25),
	NumberSequenceKeypoint.new(1, 1),
})
sparkles.Color = ColorSequence.new(Color3.fromRGB(170, 240, 255), Color3.fromRGB(255, 175, 235))
sparkles.Parent = sparkleBox

local function detectInfo()
	local qualityLevel = 0
	pcall(function()
		qualityLevel = settings().Rendering.QualityLevel.Value
	end)
	return {
		touch = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled,
		gamepad = UserInputService.GamepadEnabled and not UserInputService.KeyboardEnabled,
		qualityLevel = qualityLevel,
	}
end

local autoTier = Atmosphere.pickTier(detectInfo())
player:SetAttribute("GraphicsSetting", "auto")
player:SetAttribute("GraphicsAutoTier", autoTier)

local tierName = autoTier
local tier = Atmosphere.Tiers[tierName]
local look = Atmosphere.evaluate(0)
local lastBlend = 0

-- Faros de los botes (los crea el servidor con la etiqueta BoatLight, apagados).
local function applyLight(light: Instance)
	if not light:IsA("Light") then
		return
	end
	local brightness = look.Boat.LightBrightness
	light.Brightness = brightness
	light.Enabled = tier.BoatLights and brightness > 0.05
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

	bloom.Intensity = look.Bloom.Intensity
	bloom.Size = look.Bloom.Size
	bloom.Threshold = look.Bloom.Threshold

	local c = look.ColorCorrection
	grade.Brightness = c.Brightness
	grade.Contrast = c.Contrast
	grade.Saturation = c.Saturation
	grade.TintColor = color(c.TintColor)

	rays.Intensity = look.SunRays.Intensity
	rays.Spread = look.SunRays.Spread

	clouds.Cover = look.Clouds.Cover
	clouds.Density = look.Clouds.Density
	clouds.Color = color(look.Clouds.Color)

	for _, light in CollectionService:GetTagged("BoatLight") do
		applyLight(light)
	end
end

-- Aplica el nivel gráfico activo (activar o apagar efectos) y vuelve a aplicar la vista.
local function refresh()
	tierName = Atmosphere.resolveTier(player:GetAttribute("GraphicsSetting"), autoTier)
	tier = Atmosphere.Tiers[tierName]
	player:SetAttribute("GraphicsTier", tierName)

	Lighting.GlobalShadows = tier.Shadows
	bloom.Enabled = tier.Bloom
	grade.Enabled = tier.ColorCorrection
	rays.Enabled = tier.SunRays
	clouds.Enabled = tier.Clouds
	sparkles.Rate = tier.SparkleRate
	sparkles.Enabled = tier.SparkleRate > 0

	look = Atmosphere.evaluate(Atmosphere.blendFactor(workspace:GetServerTimeNow()))
	applyLook()
end

player:GetAttributeChangedSignal("GraphicsSetting"):Connect(refresh)
CollectionService:GetInstanceAddedSignal("BoatLight"):Connect(applyLight)

refresh()
lastBlend = Atmosphere.blendFactor(workspace:GetServerTimeNow())

-- Bucle: una cuenta por fotograma; las propiedades solo se reescriben cuando la mezcla ha cambiado.
-- Además mide los FPS: tras 10 s de arranque, en ventanas de 5 s, el modo Auto baja un nivel si van mal.
local WARMUP = 10
local WINDOW = 5
local age = 0
local windowTime = 0
local windowFrames = 0

RunService.Heartbeat:Connect(function(dt)
	if sparkles.Enabled then
		local camera = workspace.CurrentCamera
		if camera then
			sparkleBox.CFrame = CFrame.new(camera.CFrame.Position + Vector3.new(0, 8, 0))
		end
	end

	local w = Atmosphere.blendFactor(workspace:GetServerTimeNow())
	if math.abs(w - lastBlend) >= tier.BlendStep then
		lastBlend = w
		look = Atmosphere.evaluate(w)
		applyLook()
	end

	age += dt
	if age < WARMUP then
		return
	end
	windowTime += dt
	windowFrames += 1
	if windowTime >= WINDOW then
		local fps = windowFrames / windowTime
		windowTime = 0
		windowFrames = 0
		if player:GetAttribute("GraphicsSetting") == "auto" and Atmosphere.shouldDowngrade(fps, tierName) then
			local lower = Atmosphere.lowerTier(autoTier)
			if lower then
				autoTier = lower
				player:SetAttribute("GraphicsAutoTier", autoTier)
				refresh()
			end
		end
	end
end)
