-- Cliente: viñeteado sutil en los bordes de la pantalla que crece con la velocidad del bote propio.
-- Son cuatro marcos con degradado (sin imágenes). Solo se toca una propiedad por marco y solo cuando
-- el valor ha cambiado de verdad, así que casi no cuesta nada.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local SpeedFeel = require(ReplicatedStorage.Shared.SpeedFeel)

local player = Players.LocalPlayer

local gui = Instance.new("ScreenGui")
gui.Name = "SpeedFeel"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.DisplayOrder = -1 -- por debajo del resto de la interfaz
gui.Parent = player:WaitForChild("PlayerGui")

local EDGE = 0.16 -- fracción de la pantalla que ocupa cada borde

-- rotación del degradado: 0 = opaco a la izquierda; 180 = a la derecha; 90 = arriba; 270 = abajo
local edges = {
	{ position = UDim2.fromScale(0, 0), size = UDim2.fromScale(EDGE, 1), rotation = 0 },
	{ position = UDim2.fromScale(1 - EDGE, 0), size = UDim2.fromScale(EDGE, 1), rotation = 180 },
	{ position = UDim2.fromScale(0, 0), size = UDim2.fromScale(1, EDGE), rotation = 90 },
	{ position = UDim2.fromScale(0, 1 - EDGE), size = UDim2.fromScale(1, EDGE), rotation = 270 },
}

local frames = {}
for _, edge in edges do
	local frame = Instance.new("Frame")
	frame.Name = "Edge"
	frame.Position = edge.position
	frame.Size = edge.size
	frame.BorderSizePixel = 0
	frame.BackgroundColor3 = Color3.fromRGB(8, 14, 24)
	frame.BackgroundTransparency = 1
	frame.Active = false
	frame.Parent = gui

	local gradient = Instance.new("UIGradient")
	gradient.Rotation = edge.rotation
	gradient.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0),
		NumberSequenceKeypoint.new(1, 1),
	})
	gradient.Parent = frame
	table.insert(frames, frame)
end

local current = 0
local shown = 1

RunService.RenderStepped:Connect(function(dt)
	local boats = workspace:FindFirstChild("Boats")
	local model = boats and boats:FindFirstChild("Boat_" .. player.UserId)
	local hull = model and model.PrimaryPart
	local speed = hull and hull.AssemblyLinearVelocity.Magnitude or 0

	current = SpeedFeel.smooth(current, SpeedFeel.intensity(speed), dt)
	local transparency = SpeedFeel.vignetteTransparency(current)
	if math.abs(transparency - shown) >= 0.004 then
		shown = transparency
		for _, frame in frames do
			frame.BackgroundTransparency = transparency
		end
	end
end)
