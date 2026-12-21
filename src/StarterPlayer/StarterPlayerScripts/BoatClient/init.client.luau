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

-- Inclinación del bote: sigue la pendiente del suelo (suavizada) y vuelve a la vertical en el aire.
local curUp = Vector3.yAxis
local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Include
rayParams.CollisionGroup = "TrackFloor" -- un rayo solo ve piezas que colisionan con su grupo

-- Suelo bajo el bote (resultado del rayo), o nil si está en el aire.
local function groundHit(hull: BasePart): RaycastResult?
	local track = workspace:FindFirstChild("Track")
	local floor = track and track:FindFirstChild("Floor")
	if not floor then
		return nil
	end
	rayParams.FilterDescendantsInstances = { floor }
	local result = workspace:Raycast(hull.Position + curUp * 2, -curUp * P.GroundRayLength, rayParams)
	if result and result.Distance < P.GroundMaxDistance then
		return result
	end
	return nil
end

-- El suelo del circuito no tiene colisión con los botes: el bote flota a HoverHeight del suelo y lo
-- sigue con rayos. Así no hay falsos choques en las juntas entre piezas del suelo.
local padParams = OverlapParams.new()
padParams.FilterType = Enum.RaycastFilterType.Include

-- ¿Está el bote encima de un pad de impulso?
local function onPad(hull: BasePart): boolean
	local track = workspace:FindFirstChild("Track")
	local pads = track and track:FindFirstChild("Pads")
	if not pads then
		return false
	end
	padParams.FilterDescendantsInstances = { pads }
	return #workspace:GetPartBoundsInBox(hull.CFrame, Vector3.new(3, 8, 6), padParams) > 0
end

local readyRemote = ReplicatedStorage:WaitForChild("BoatReady")
local announcedHull: BasePart? = nil
local lastGround: CFrame? = nil
local airTime = 0

RunService.Heartbeat:Connect(function(dt)
	local hull = getHull()
	if not hull then
		return
	end
	dt = math.min(dt, 1 / 20)

	if announcedHull ~= hull then
		announcedHull = hull
		lastGround = hull.CFrame -- punto de recuperación inicial (la parrilla)
		airTime = 0
		readyRemote:FireServer() -- el servidor suelta el bote (nace anclado)
	end
	if hull.Anchored then
		return
	end

	local cf = hull.CFrame
	local hit = groundHit(hull)
	local normal = if hit then hit.Normal else nil
	local targetUp = normal or Vector3.yAxis
	curUp = curUp:Lerp(targetUp, 1 - math.exp(-(if normal then P.AlignRate else 2) * dt)).Unit

	-- Rumbo: el morro proyectado sobre el plano del suelo.
	local look = cf.LookVector
	local heading = look - curUp * look:Dot(curUp)
	if heading.Magnitude < 0.01 then
		return
	end
	heading = heading.Unit
	local flat = Vector3.new(heading.X, 0, heading.Z)
	if flat.Magnitude < 0.01 then
		return
	end
	flat = flat.Unit

	local velocity = hull.AssemblyLinearVelocity
	local yawRate = hull.AssemblyAngularVelocity:Dot(curUp)
	local throttle, steer = readInput()
	boost += ((readBoost() and 1 or 0) - boost) * (1 - math.exp(-P.BoostBlendRate * dt))

	if normal then
		-- En el suelo: la gravedad en la rampa acelera o frena, y el resto lo hace BoatPhysics.
		local ax, az = BoatPhysics.slopeAcceleration(normal.X, normal.Y, normal.Z, workspace.Gravity, P.SlopeGravity)
		local vx, vz, newYaw = BoatPhysics.step(
			velocity.X + ax * dt,
			velocity.Z + az * dt,
			yawRate,
			flat.X,
			flat.Z,
			throttle,
			steer,
			braking,
			boost,
			dt,
			P
		)
		if onPad(hull) then
			vx, vz = BoatPhysics.padBoost(vx, vz, flat.X, flat.Z, dt, P)
		end
		local vy = BoatPhysics.tangentVertical(normal.X, normal.Y, normal.Z, vx, vz)
		-- Muelle hacia la altura de flotación: la velocidad vertical corrige el error de altura.
		local height = (hull.Position - hit.Position):Dot(normal)
		local lift = math.clamp((P.HoverHeight - height) * P.HoverStiffness, -P.HoverMaxSpeed, P.HoverMaxSpeed)
		hull.AssemblyLinearVelocity = Vector3.new(vx, vy, vz) + normal * lift
		hull.AssemblyAngularVelocity = curUp * newYaw
		lastGround = CFrame.new(hit.Position + normal * P.HoverHeight) * (cf - cf.Position)
		airTime = 0
	else
		-- En el aire cae con la gravedad normal; si tarda demasiado (se salió del circuito), vuelve al
		-- último punto del suelo.
		airTime += dt
		if airTime > P.AirRecoverTime and lastGround then
			hull.AssemblyLinearVelocity = Vector3.zero
			hull.AssemblyAngularVelocity = Vector3.zero
			hull.CFrame = lastGround + Vector3.new(0, 2, 0)
			airTime = 0
		end
	end

	-- Los choques no deben volcar el bote: se mantiene alineado con el suelo.
	if cf.UpVector:Dot(curUp) < 0.99995 then
		hull.CFrame = CFrame.fromMatrix(cf.Position, heading:Cross(curUp), curUp, -heading)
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
