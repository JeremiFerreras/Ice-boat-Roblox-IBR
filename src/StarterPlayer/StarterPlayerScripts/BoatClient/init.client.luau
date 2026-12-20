-- Cliente: controla el bote propio (el cliente dueño del bote simula su física) y mueve la cámara.
--   W/S o stick: acelerar / frenar y marcha atrás    A/D o stick: girar
--   Espacio: freno de mano    Shift (R2 en gamepad): turbo, ilimitado pero complica los giros
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ContextActionService = game:GetService("ContextActionService")
local UserInputService = game:GetService("UserInputService")

local Config = require(ReplicatedStorage.Shared.Config)
local BoatPhysics = require(ReplicatedStorage.Shared.BoatPhysics)

local P = Config.Boat
local player = Players.LocalPlayer
local camera = workspace.CurrentCamera

-- Controles de Roblox (teclado, gamepad y joystick táctil) con respaldo a teclado.
local controls
task.spawn(function()
	local ok, result = pcall(function()
		return require(player:WaitForChild("PlayerScripts"):WaitForChild("PlayerModule")):GetControls()
	end)
	if ok then
		controls = result
	end
end)

local braking = false
ContextActionService:BindActionAtPriority("IceBoatBrake", function(_, state)
	braking = state == Enum.UserInputState.Begin
	return Enum.ContextActionResult.Sink -- evita que Espacio haga saltar y bajarse
end, false, Enum.ContextActionPriority.High.Value, Enum.KeyCode.Space, Enum.KeyCode.ButtonA)

local function readBoost(): boolean
	return UserInputService:IsKeyDown(Enum.KeyCode.LeftShift)
		or UserInputService:IsKeyDown(Enum.KeyCode.RightShift)
		or UserInputService:IsGamepadButtonDown(Enum.UserInputType.Gamepad1, Enum.KeyCode.ButtonR2)
end

local boost = 0 -- 0..1, suavizado para que el turbo entre y salga con progresividad

local function readInput(): (number, number)
	if controls then
		local move = controls:GetMoveVector()
		return -move.Z, move.X
	end
	local function key(k)
		return UserInputService:IsKeyDown(k) and 1 or 0
	end
	return key(Enum.KeyCode.W) + key(Enum.KeyCode.Up) - key(Enum.KeyCode.S) - key(Enum.KeyCode.Down),
		key(Enum.KeyCode.D) + key(Enum.KeyCode.Right) - key(Enum.KeyCode.A) - key(Enum.KeyCode.Left)
end

-- Casco del bote propio, solo si el jugador está sentado en él.
local function getHull(): BasePart?
	local boats = workspace:FindFirstChild("Boats")
	local model = boats and boats:FindFirstChild("Boat_" .. player.UserId)
	local hull = model and model.PrimaryPart
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if hull and humanoid and humanoid.SeatPart and humanoid.SeatPart:IsDescendantOf(model) then
		return hull
	end
	return nil
end

RunService.Heartbeat:Connect(function(dt)
	local hull = getHull()
	if not hull then
		return
	end
	dt = math.min(dt, 1 / 20)

	local cf = hull.CFrame
	local look = cf.LookVector
	local flat = Vector3.new(look.X, 0, look.Z)
	if flat.Magnitude < 0.01 then
		return
	end
	flat = flat.Unit

	local velocity = hull.AssemblyLinearVelocity
	local throttle, steer = readInput()
	boost += ((readBoost() and 1 or 0) - boost) * (1 - math.exp(-P.BoostBlendRate * dt))
	local vx, vz, yawRate = BoatPhysics.step(
		velocity.X,
		velocity.Z,
		hull.AssemblyAngularVelocity.Y,
		flat.X,
		flat.Z,
		throttle,
		steer,
		braking,
		boost,
		dt,
		P
	)
	hull.AssemblyLinearVelocity = Vector3.new(vx, velocity.Y, vz)
	hull.AssemblyAngularVelocity = Vector3.new(0, yawRate, 0)

	-- Los choques no deben volcar el bote: se mantiene siempre derecho.
	if cf.UpVector.Y < 0.9995 then
		hull.CFrame = CFrame.new(cf.Position) * CFrame.Angles(0, math.atan2(-flat.X, -flat.Z), 0)
	end
end)

-- Cámara de persecución con más campo de visión a más velocidad.
local camLook = Vector3.new(0, 0, -1)
RunService:BindToRenderStep("IceBoatCamera", Enum.RenderPriority.Camera.Value + 1, function(dt)
	local hull = getHull()
	if not hull then
		if camera.CameraType == Enum.CameraType.Scriptable then
			camera.CameraType = Enum.CameraType.Custom
			camera.FieldOfView = 70
		end
		return
	end

	local look = hull.CFrame.LookVector
	local flat = Vector3.new(look.X, 0, look.Z)
	if flat.Magnitude > 0.01 then
		camLook = camLook:Lerp(flat.Unit, 1 - math.exp(-5 * dt))
		if camLook.Magnitude < 0.05 then
			camLook = flat.Unit
		end
	end

	local speed = Vector3.new(hull.AssemblyLinearVelocity.X, 0, hull.AssemblyLinearVelocity.Z).Magnitude
	local pos = hull.Position - camLook.Unit * P.CameraDistance + Vector3.new(0, P.CameraHeight, 0)
	camera.CameraType = Enum.CameraType.Scriptable
	camera.CFrame = CFrame.lookAt(pos, hull.Position + Vector3.new(0, 2, 0))
	camera.FieldOfView = 70 + 25 * math.clamp(speed / 100, 0, 1)
end)
