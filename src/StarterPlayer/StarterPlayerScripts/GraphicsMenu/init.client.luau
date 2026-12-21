-- Cliente: botón de calidad gráfica (arriba a la derecha). Recorre Auto -> Bajo -> Medio -> Alto.
-- Solo escribe el atributo GraphicsSetting del jugador; AtmosphereClient hace el resto.
-- El ajuste dura lo que dura la sesión (no se guarda entre partidas).
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Atmosphere = require(ReplicatedStorage.Shared.Atmosphere)

local player = Players.LocalPlayer

local gui = Instance.new("ScreenGui")
gui.Name = "GraphicsMenu"
gui.ResetOnSpawn = false
gui.DisplayOrder = 10
gui.Parent = player:WaitForChild("PlayerGui")

local button = Instance.new("TextButton")
button.Name = "QualityButton"
button.AnchorPoint = Vector2.new(1, 0)
button.Position = UDim2.new(1, -12, 0, 12)
button.Size = UDim2.fromOffset(190, 36)
button.BackgroundColor3 = Color3.fromRGB(20, 30, 45)
button.BackgroundTransparency = 0.35
button.TextColor3 = Color3.fromRGB(235, 245, 255)
button.Font = Enum.Font.GothamMedium
button.TextSize = 14
button.AutoButtonColor = true
button.Parent = gui

local corner = Instance.new("UICorner")
corner.CornerRadius = UDim.new(0, 8)
corner.Parent = button

local function refreshLabel()
	local autoTier = player:GetAttribute("GraphicsAutoTier") or "medium"
	button.Text = Atmosphere.label(player:GetAttribute("GraphicsSetting"), autoTier)
end

button.Activated:Connect(function()
	player:SetAttribute("GraphicsSetting", Atmosphere.nextSetting(player:GetAttribute("GraphicsSetting")))
end)

player:GetAttributeChangedSignal("GraphicsSetting"):Connect(refreshLabel)
player:GetAttributeChangedSignal("GraphicsAutoTier"):Connect(refreshLabel)
refreshLabel()
