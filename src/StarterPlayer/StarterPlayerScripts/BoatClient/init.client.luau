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
end, false, Enum.ContextActionPriority.High.Value, Enum.KeyCode.Space, Enum.KeyCode.ButtonA, Enum.PlayerActions.CharacterJump)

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
	local localSeatConfirmed = humanoid ~= nil
		and humanoid.SeatPart ~= nil
		and humanoid.SeatPart:IsDescendantOf(model)
	local serverSeatConfirmed = player:GetAttribute("BoatSeated") == true
	-- SeatPart puede llegar después por replicación; el atributo solo se activa tras verificación del servidor.
	if hull and humanoid and (localSeatConfirmed or serverSeatConfirmed) then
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
	local lobby = workspace:FindFirstChild("Lobby")
	local floors = {}
	for _, folder in { track, lobby } do
		local floor = folder and folder:FindFirstChild("Floor")
		if floor then
			table.insert(floors, floor)
		end
	end
	if #floors == 0 then
		return nil
	end
	rayParams.FilterDescendantsInstances = floors
	local limit = reach or P.GroundMaxDistance
	local result = workspace:Raycast(hull.Position + curUp * 2, -curUp * math.max(P.GroundRayLength, limit + 3), rayParams)
	if result and result.Distance < limit then
		return result
	end
	return nil
end

-- El suelo del circuito no choca con los botes: el bote flota a HoverHeight del suelo y lo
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

-- Rumbo del circuito bajo el bote (para limitar el volante y estabilizar la cámara). En el lobby
-- (a partir de Config.Lobby.BoundaryX) se usa el óvalo del lobby, desplazado a su zona del mundo.
local L = Config.Lobby
local lobbyLayout = Maps.layout(Maps.Lobby, TrackLayout)
local raceLayout = Maps.layout(Maps.byId(ReplicatedStorage:GetAttribute("CurrentMap")), TrackLayout)
local layout, layoutOffsetX, layoutOffsetZ = raceLayout, 0, 0
local trackIndex: number? = nil
ReplicatedStorage:GetAttributeChangedSignal("CurrentMap"):Connect(function()
	raceLayout = Maps.layout(Maps.byId(ReplicatedStorage:GetAttribute("CurrentMap")), TrackLayout)
	trackIndex = nil
end)
local headingErr = 0 -- ángulo del morro respecto al circuito (rad, + = a la derecha)
local trackDir = Vector3.new(0, 0, -1)

local function updateTrackHeading(hull: BasePart, flat: Vector3)
	local inLobby = hull.Position.X > L.BoundaryX
	local wanted = if inLobby then lobbyLayout else raceLayout
	if wanted ~= layout then
		layout = wanted
		trackIndex = nil
	end
	layoutOffsetX, layoutOffsetZ = if inLobby then L.OffsetX else 0, if inLobby then L.OffsetZ else 0
	trackIndex = TrackLayout.nearestIndex(layout, hull.Position.X - layoutOffsetX, hull.Position.Z - layoutOffsetZ, trackIndex)
	local sample = layout.samples[trackIndex]
	trackDir = Vector3.new(sample.dx, 0, sample.dz)
	headingErr = BoatPhysics.headingError(sample.dx, sample.dz, flat.X, flat.Z)
end

local readyRemote = ReplicatedStorage:WaitForChild("BoatReady")

-- Empujón de salida: el servidor manda cuántos segundos de turbo forzado le tocan a este jugador.
local forcedBoostUntil = 0
ReplicatedStorage:WaitForChild("RaceLaunch").OnClientEvent:Connect(function(seconds: number)
	forcedBoostUntil = os.clock() + seconds
end)
local announcedHull: BasePart? = nil
local lastGround: CFrame? = nil
local wasAnchored = false -- el servidor lo coloca anclado (parrilla, vuelta al lobby): al soltarlo se reinicia
local airTime = 0
-- Con StreamingEnabled el suelo puede no haber llegado aún a este cliente: el bote no se suelta ni se
-- mueve hasta que el rayo lo encuentra.
local readyPending = false -- falta avisar al servidor de que puede soltar el bote
local holdCFrame: CFrame? = nil -- donde se sujeta el bote mientras falta el suelo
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
		curUp = Vector3.yAxis
		readyPending = true
		holdCFrame = hull.CFrame
	end
	if readyPending and groundHit(hull) then
		readyPending = false
		readyRemote:FireServer() -- el servidor suelta el bote (nace anclado)
	end
	if hull.Anchored then
		wasAnchored = true
		-- Anclado en la parrilla o el lobby: la cámara ya debe mirar hacia donde va el circuito.
		local look = hull.CFrame.LookVector
		local flatLook = Vector3.new(look.X, 0, look.Z)
		if flatLook.Magnitude > 0.01 then
			updateTrackHeading(hull, flatLook.Unit)
		end
		return
	end
	if wasAnchored then
		wasAnchored = false
		lastGround = hull.CFrame -- el punto de recuperación es el sitio donde lo han soltado
		airTime = 0
		airborne = false
		prevVy = nil
		curUp = Vector3.yAxis
		trackIndex = nil
		forcedBoostUntil = 0
		holdCFrame = hull.CFrame
	end

	-- Recién colocado y suelto: pregunta si ya existe el suelo antes de dejarlo caer.
	if holdCFrame then
		if groundHit(hull) then
			holdCFrame = nil
		else
			hull.CFrame = holdCFrame
			hull.AssemblyLinearVelocity = Vector3.zero
			hull.AssemblyAngularVelocity = Vector3.zero
			return
		end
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
	local wantBoost = readBoost() or os.clock() < forcedBoostUntil
	boost += ((wantBoost and 1 or 0) - boost) * (1 - math.exp(-P.BoostBlendRate * dt))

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
		newYaw += BoatPhysics.redirectYaw(headingErr, P.RedirectStartAngle, P.RedirectFullAngle, P.RedirectRate)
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
	local cx, cz = BoatPhysics.limitedDirection(trackDir.X, trackDir.Z, headingErr, P.CameraMaxYaw)
	camLook = camLook:Lerp(Vector3.new(cx, 0, cz), 1 - math.exp(-5 * dt))
	if camLook.Magnitude < 0.05 then
		camLook = Vector3.new(cx, 0, cz)
	end

	local speed = Vector3.new(hull.AssemblyLinearVelocity.X, 0, hull.AssemblyLinearVelocity.Z).Magnitude
	local pos = hull.Position - camLook.Unit * P.CameraDistance + Vector3.new(0, P.CameraHeight, 0)
	camera.CameraType = Enum.CameraType.Scriptable
	camera.CFrame = CFrame.lookAt(pos, hull.Position + Vector3.new(0, 2, 0))
	camera.FieldOfView = 70 + 25 * math.clamp(speed / 100, 0, 1)
end)
