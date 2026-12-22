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
local TrackLayout = require(ReplicatedStorage.Shared.TrackLayout)
local Maps = require(ReplicatedStorage.Shared.Maps)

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
local function groundHit(hull: BasePart, reach: number?): RaycastResult?
	local track = workspace:FindFirstChild("Track")
	local floor = track and track:FindFirstChild("Floor")
	if not floor then
		return nil
	end
	rayParams.FilterDescendantsInstances = { floor }
	local limit = reach or P.GroundMaxDistance
	local result = workspace:Raycast(hull.Position + curUp * 2, -curUp * math.max(P.GroundRayLength, limit + 3), rayParams)
	if result and result.Distance < limit then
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

-- Rumbo del circuito bajo el bote (para limitar el volante y estabilizar la cámara).
local layout = Maps.layout(Maps.byId(ReplicatedStorage:GetAttribute("CurrentMap")), TrackLayout)
local trackIndex: number? = nil
ReplicatedStorage:GetAttributeChangedSignal("CurrentMap"):Connect(function()
	layout = Maps.layout(Maps.byId(ReplicatedStorage:GetAttribute("CurrentMap")), TrackLayout)
	trackIndex = nil
end)
local headingErr = 0 -- ángulo del morro respecto al circuito (rad, + = a la derecha)
local trackDir = Vector3.new(0, 0, -1)

local function updateTrackHeading(hull: BasePart, flat: Vector3)
	trackIndex = TrackLayout.nearestIndex(layout, hull.Position.X, hull.Position.Z, trackIndex)
	local sample = layout.samples[trackIndex]
	trackDir = Vector3.new(sample.dx, 0, sample.dz)
	headingErr = BoatPhysics.headingError(sample.dx, sample.dz, flat.X, flat.Z)
end

local readyRemote = ReplicatedStorage:WaitForChild("BoatReady")
local announcedHull: BasePart? = nil
local lastGround: CFrame? = nil
local airTime = 0
local airborne = false -- en vuelo tras el labio de una rampa de salto
local prevVy: number? = nil -- velocidad vertical tangente al suelo del frame anterior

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
		airborne = false
		prevVy = nil
		readyRemote:FireServer() -- el servidor suelta el bote (nace anclado)
	end
	if hull.Anchored then
		return
	end

	local cf = hull.CFrame
	local velocity = hull.AssemblyLinearVelocity

	-- En el aire de una rampa se mira más lejos para encontrar el suelo del aterrizaje.
	local hit = groundHit(hull, if airborne then P.AirLandingReach else nil)
	if airborne and hit then
		local height = (hull.Position - hit.Position):Dot(hit.Normal)
		if BoatPhysics.landed(height, velocity.Y, P) then
			airborne = false
			prevVy = nil -- ya en el suelo, la referencia vuelve a ser la pendiente
		end
	end
	local normal = if hit and not airborne then hit.Normal else nil
	local alignTo = if hit then hit.Normal else Vector3.yAxis
	local alignRate = if normal then P.AlignRate elseif airborne and hit then 6 else 2
	curUp = curUp:Lerp(alignTo, 1 - math.exp(-alignRate * dt)).Unit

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

	local yawRate = hull.AssemblyAngularVelocity:Dot(curUp)
	local throttle, steer = readInput()
	updateTrackHeading(hull, flat)
	steer = BoatPhysics.limitSteer(steer, headingErr, P.SteerSoftAngle, P.SteerHardAngle)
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
		if prevVy and BoatPhysics.launched(prevVy, vy, P) then
			-- Labio de una rampa de salto: el suelo se va y el bote sigue con la velocidad que llevaba.
			airborne = true
			airTime = 0
			hull.AssemblyLinearVelocity = Vector3.new(vx, prevVy, vz)
			hull.AssemblyAngularVelocity = curUp * newYaw
		else
			prevVy = vy
			-- Muelle hacia la altura de flotación: la velocidad vertical corrige el error de altura.
			local height = (hull.Position - hit.Position):Dot(normal)
			local lift = math.clamp((P.HoverHeight - height) * P.HoverStiffness, -P.HoverMaxSpeed, P.HoverMaxSpeed)
			hull.AssemblyLinearVelocity = Vector3.new(vx, vy, vz) + normal * lift
			hull.AssemblyAngularVelocity = curUp * newYaw
			lastGround = CFrame.new(hit.Position + normal * P.HoverHeight) * (cf - cf.Position)
			airTime = 0
		end
	else
		airTime += dt
		if not airborne then
			prevVy = nil -- fuera del circuito: al volver a tocar suelo no cuenta como despegue
		else
			-- Vuelo de rampa: el motor aplica la gravedad completa; se le devuelve una parte para que el
			-- bote flote más. Sin volante en el aire (el giro se apaga) y los choques siguen funcionando.
			hull.AssemblyLinearVelocity = velocity + Vector3.new(0, BoatPhysics.airLift(workspace.Gravity, dt, P), 0)
			hull.AssemblyAngularVelocity = curUp * (yawRate * math.exp(-3 * dt))
		end
		-- Si tarda demasiado en el aire (se salió del circuito), vuelve al último punto del suelo.
		if airTime > P.AirRecoverTime and lastGround then
			hull.AssemblyLinearVelocity = Vector3.zero
			hull.AssemblyAngularVelocity = Vector3.zero
			hull.CFrame = lastGround + Vector3.new(0, 2, 0)
			airTime = 0
			airborne = false
			prevVy = nil
		end
	end

	-- Los choques no deben volcar el bote: se mantiene alineado con el suelo.
	if cf.UpVector:Dot(curUp) < 0.99995 then
		hull.CFrame = CFrame.fromMatrix(cf.Position, heading:Cross(curUp), curUp, -heading)
	end
end)

-- Cámara de persecución con más campo de visión a más velocidad.
local camLook = Vector3.new(0, 0, -1)
local wrongWayFade = 1 -- 0 = aviso visible, 1 = oculto

local gui = Instance.new("ScreenGui")
gui.Name = "IceBoatHud"
gui.ResetOnSpawn = false
gui.Parent = player:WaitForChild("PlayerGui")
local wrongWay = Instance.new("TextLabel")
wrongWay.Name = "WrongWay"
wrongWay.AnchorPoint = Vector2.new(0.5, 0)
wrongWay.Position = UDim2.fromScale(0.5, 0.14)
wrongWay.Size = UDim2.fromOffset(320, 44)
wrongWay.BackgroundColor3 = Color3.fromRGB(200, 40, 40)
wrongWay.BackgroundTransparency = 0.15
wrongWay.TextColor3 = Color3.new(1, 1, 1)
wrongWay.Font = Enum.Font.GothamBold
wrongWay.TextSize = 24
wrongWay.Text = "SENTIDO CONTRARIO"
wrongWay.Visible = true
wrongWay.BackgroundTransparency = 1
wrongWay.TextTransparency = 1
wrongWay.Parent = gui
Instance.new("UICorner").Parent = wrongWay

-- Mapa actual y tiempo hasta el siguiente.
local mapLabel = Instance.new("TextLabel")
mapLabel.Name = "MapInfo"
mapLabel.Position = UDim2.new(0, 16, 0, 16)
mapLabel.Size = UDim2.fromOffset(300, 48)
mapLabel.BackgroundColor3 = Color3.fromRGB(20, 28, 44)
mapLabel.BackgroundTransparency = 0.35
mapLabel.TextColor3 = Color3.new(1, 1, 1)
mapLabel.Font = Enum.Font.GothamMedium
mapLabel.TextSize = 16
mapLabel.TextXAlignment = Enum.TextXAlignment.Left
mapLabel.Parent = gui
Instance.new("UICorner").Parent = mapLabel
local mapPadding = Instance.new("UIPadding")
mapPadding.PaddingLeft = UDim.new(0, 12)
mapPadding.Parent = mapLabel
task.spawn(function()
	while true do
		local name = ReplicatedStorage:GetAttribute("CurrentMapName") or ""
		local endsAt = ReplicatedStorage:GetAttribute("MapEndsAt")
		local text = "Mapa: " .. name
		if endsAt then
			local left = math.max(0, math.ceil(endsAt - workspace:GetServerTimeNow()))
			text ..= string.format("\nCambia en %d:%02d", left // 60, left % 60)
		end
		mapLabel.Text = text
		task.wait(0.5)
	end
end)
RunService:BindToRenderStep("IceBoatCamera", Enum.RenderPriority.Camera.Value + 1, function(dt)
	local hull = getHull()
	if not hull then
		if camera.CameraType == Enum.CameraType.Scriptable then
			camera.CameraType = Enum.CameraType.Custom
			camera.FieldOfView = 70
		end
		return
	end

	-- La cámara sigue el rumbo del circuito (limitado), no el del morro: si el bote se gira por un
	-- choque o apunta hacia atrás, la vista no se da la vuelta.
	local cx, cz = BoatPhysics.cameraDirection(trackDir.X, trackDir.Z, headingErr, P.CameraFollowAngle, P.CameraForwardAngle)
	camLook = camLook:Lerp(Vector3.new(cx, 0, cz), 1 - math.exp(-3 * dt))
	if camLook.Magnitude < 0.05 then
		camLook = Vector3.new(cx, 0, cz)
	end
	-- El aviso entra y sale con un fundido suave, sin saltos.
	local wantWrong = if math.abs(headingErr) > P.WrongWayAngle then 0 else 1
	wrongWayFade += (wantWrong - wrongWayFade) * (1 - math.exp(-6 * dt))
	wrongWay.BackgroundTransparency = 0.15 + 0.85 * wrongWayFade
	wrongWay.TextTransparency = wrongWayFade

	local speed = Vector3.new(hull.AssemblyLinearVelocity.X, 0, hull.AssemblyLinearVelocity.Z).Magnitude
	local pos = hull.Position - camLook.Unit * P.CameraDistance + Vector3.new(0, P.CameraHeight, 0)
	camera.CameraType = Enum.CameraType.Scriptable
	camera.CFrame = CFrame.lookAt(pos, hull.Position + Vector3.new(0, 2, 0))
	camera.FieldOfView = 70 + 25 * math.clamp(speed / 100, 0, 1)
end)
