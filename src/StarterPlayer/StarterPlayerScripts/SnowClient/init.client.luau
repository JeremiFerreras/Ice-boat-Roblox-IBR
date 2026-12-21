-- Nieve cayendo alrededor de la cámara (solo en el cliente: no cuesta nada al servidor).
local RunService = game:GetService("RunService")

local camera = workspace.CurrentCamera

local emitterPart = Instance.new("Part")
emitterPart.Name = "SnowEmitter"
emitterPart.Anchored = true
emitterPart.CanCollide = false
emitterPart.CanQuery = false
emitterPart.CanTouch = false
emitterPart.CastShadow = false
emitterPart.Transparency = 1
emitterPart.Size = Vector3.new(180, 1, 180)
emitterPart.Parent = camera

local snow = Instance.new("ParticleEmitter")
snow.Name = "Snow"
snow.Rate = 260
snow.Lifetime = NumberRange.new(5, 7)
snow.Speed = NumberRange.new(9, 14)
snow.EmissionDirection = Enum.NormalId.Bottom
snow.SpreadAngle = Vector2.new(12, 12)
snow.Size = NumberSequence.new(0.35)
snow.Color = ColorSequence.new(Color3.fromRGB(255, 255, 255))
snow.Transparency = NumberSequence.new({
	NumberSequenceKeypoint.new(0, 1),
	NumberSequenceKeypoint.new(0.1, 0.15),
	NumberSequenceKeypoint.new(0.9, 0.15),
	NumberSequenceKeypoint.new(1, 1),
})
snow.LightEmission = 0.35
snow.RotSpeed = NumberRange.new(-60, 60)
snow.Acceleration = Vector3.new(3, 0, 1) -- brisa suave
snow.Parent = emitterPart

RunService.RenderStepped:Connect(function()
	emitterPart.CFrame = CFrame.new(camera.CFrame.Position + Vector3.new(0, 38, 0))
end)
