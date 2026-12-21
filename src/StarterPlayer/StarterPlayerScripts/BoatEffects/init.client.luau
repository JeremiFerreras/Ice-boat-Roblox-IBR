-- Cliente: marcas de derrape sobre el hielo (el propio bote y los de los demás).
--
-- Son cintas planas (Trail) que se quedan un par de segundos en el hielo y se desvanecen, como
-- arañazos. Se crean en el cliente y se calculan con la velocidad replicada del casco, así que no
-- cuestan nada al servidor ni al tráfico de red. Son iguales para todos los jugadores.
local RunService = game:GetService("RunService")

-- Derrape: velocidad lateral respecto al casco. Histéresis para que la estela no parpadee.
local SLIDE_ON = 7 -- studs/s de velocidad lateral para empezar la estela
local SLIDE_OFF = 4
local MIN_SPEED = 12 -- studs/s: parado o casi parado no hay estela

local MARK_SECONDS = 2.2 -- cuánto tarda en desvanecerse una marca
local TRAIL_COLOR = ColorSequence.new(Color3.fromRGB(225, 240, 252), Color3.fromRGB(175, 205, 230))
local TRAIL_ALPHA = NumberSequence.new({
	NumberSequenceKeypoint.new(0, 0.5),
	NumberSequenceKeypoint.new(1, 1),
})

type Tracked = { hull: BasePart, trails: { Trail }, active: boolean }
local tracked: { [Model]: Tracked } = {}

local function addTrails(hull: BasePart): { Trail }
	local trails = {}
	for _, side in { -1, 1 } do
		-- Dos puntos separados en horizontal: la estela es una cinta plana sobre el hielo.
		local a = Instance.new("Attachment")
		a.Name = "TrailA"
		a.Position = Vector3.new(side * 2.3 - 0.3, -0.7, 3.9)
		a.Parent = hull
		local b = Instance.new("Attachment")
		b.Name = "TrailB"
		b.Position = Vector3.new(side * 2.3 + 0.3, -0.7, 3.9)
		b.Parent = hull

		local trail = Instance.new("Trail")
		trail.Name = "DriftTrail"
		trail.Attachment0 = a
		trail.Attachment1 = b
		trail.Color = TRAIL_COLOR
		trail.Transparency = TRAIL_ALPHA
		trail.Lifetime = MARK_SECONDS
		trail.MinLength = 0.2
		trail.LightEmission = 0
		trail.FaceCamera = false
		trail.Enabled = false
		trail.Parent = hull
		table.insert(trails, trail)
	end
	return trails
end

local function track(model: Instance)
	if not model:IsA("Model") or not string.match(model.Name, "^Boat_") then
		return
	end
	local hull = model:WaitForChild("Hull", 10)
	if not hull or not hull:IsA("BasePart") or not model.Parent then
		return
	end
	tracked[model] = { hull = hull, trails = addTrails(hull), active = false }
	model.Destroying:Once(function()
		tracked[model] = nil
	end)
end

local boats = workspace:WaitForChild("Boats")
boats.ChildAdded:Connect(function(child)
	task.spawn(track, child)
end)
for _, child in boats:GetChildren() do
	task.spawn(track, child)
end

RunService.Heartbeat:Connect(function()
	for _, boat in tracked do
		local hull = boat.hull
		local velocity = hull.AssemblyLinearVelocity
		local planar = Vector3.new(velocity.X, 0, velocity.Z)
		local lateral = math.abs(planar:Dot(hull.CFrame.RightVector))
		local sliding
		if boat.active then
			sliding = lateral > SLIDE_OFF and planar.Magnitude > MIN_SPEED
		else
			sliding = lateral > SLIDE_ON and planar.Magnitude > MIN_SPEED
		end
		if sliding ~= boat.active then
			boat.active = sliding
			for _, trail in boat.trails do
				trail.Enabled = sliding
			end
		end
	end
end)
