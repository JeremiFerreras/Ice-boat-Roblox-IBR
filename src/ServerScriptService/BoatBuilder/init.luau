-- Construye el bote de un jugador: barco negro de bloques con mástil y vela triangular en otros tonos de negro.
-- Solo Hull y Bow colisionan (invisibles); el aspecto es decoración sin masa (ver BoatModel).
local BoatBuilder = {}

local BoatModel = require(game:GetService("ReplicatedStorage").Shared.BoatModel)

local HULL = Color3.fromRGB(35, 35, 35)
local SAIL = Color3.fromRGB(80, 80, 80) -- más claro para distinguir la vela del casco
local MAST = Color3.fromRGB(15, 15, 15)
local COLORS = { hull = HULL, sail = SAIL, mast = MAST }
local PANEL_THICKNESS = 0.14

local function vec(t): Vector3
	return Vector3.new(t[1], t[2], t[3])
end

local HULL_SIZE = Vector3.new(4.6, 1.4, 8.4)
local SEAT_OFFSET = CFrame.new(0, 0.95, 0.8)
local BOW_OFFSET = CFrame.new(0, 0, -HULL_SIZE.Z / 2) * CFrame.Angles(0, math.rad(45), 0)

local function newPart(name: string, size: Vector3, cframe: CFrame, color: Color3, parent: Instance)
	local part = Instance.new("Part")
	part.CollisionGroup = "Boats"
	part.Name = name
	part.Size = size
	part.CFrame = cframe
	part.Color = color
	part.Material = Enum.Material.SmoothPlastic
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Parent = parent
	return part
end

-- Pieza decorativa: sin colisión, sin masa y sin interferir con raycasts.
local function decor(name: string, size: Vector3, cframe: CFrame, color: Color3, parent: Instance)
	local part = newPart(name, size, cframe, color, parent)
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.Massless = true
	return part
end

-- Devuelve { Model, Hull, Seat }. base es la posición del casco sobre el hielo.
function BoatBuilder.create(player: Player, base: CFrame, boatConfig, parent: Instance)
	local model = Instance.new("Model")
	model.Name = "Boat_" .. player.UserId

	local props = PhysicalProperties.new(0.7, 0, boatConfig.Bounciness, 1, 100)
	local origin = base * CFrame.new(0, HULL_SIZE.Y / 2 + 0.05, 0)

	local hull = newPart("Hull", HULL_SIZE, origin, HULL, model)
	hull.Transparency = 1
	hull.CustomPhysicalProperties = props

	local bow = newPart("Bow", Vector3.new(3.25, HULL_SIZE.Y, 3.25), origin * BOW_OFFSET, HULL, model)
	bow.Transparency = 1
	bow.CustomPhysicalProperties = props

	local seat = Instance.new("Seat")
	seat.Name = "Seat"
	seat.Size = Vector3.new(2, 0.5, 2)
	seat.CFrame = origin * SEAT_OFFSET
	seat.Color = HULL
	seat.Material = Enum.Material.SmoothPlastic
	seat.CollisionGroup = "Boats"
	seat.Disabled = false
	seat.CanCollide = false
	seat.CanTouch = true
	seat.Massless = true
	seat.Parent = model

	local welded = { bow, seat }
	local function add(part: BasePart)
		table.insert(welded, part)
	end

	for _, triangle in BoatModel.triangles do
		for _, w in BoatModel.wedges(triangle[1], triangle[2], triangle[3], PANEL_THICKNESS) do
			local wedge = Instance.new("WedgePart")
			wedge.Name = "Panel"
			wedge.Size = vec(w.size)
			wedge.CFrame = origin * CFrame.fromMatrix(vec(w.pos), vec(w.right), vec(w.up), vec(w.back))
			wedge.Color = COLORS[triangle.color]
			wedge.Material = Enum.Material.SmoothPlastic
			wedge.CollisionGroup = "Boats"
			wedge.CanCollide = false
			wedge.CanQuery = false
			wedge.CanTouch = false
			wedge.Massless = true
			wedge.Parent = model
			add(wedge)
		end
	end

	for _, box in BoatModel.boxes do
		add(decor(box.name, vec(box.size), origin * CFrame.new(vec(box.pos)), COLORS[box.color], model))
	end

	for _, stud in BoatModel.studs do
		local part = decor("Stud", Vector3.new(0.2, 0.55, 0.55), origin, COLORS[stud.color], model)
		part.Shape = Enum.PartType.Cylinder -- el eje del cilindro es X
		part.CastShadow = false -- sombra casi invisible, pero hay 30 por bote
		part.Size = Vector3.new(0.2, 0.55, 0.55)
		local turn = if stud.axis == "y" then CFrame.Angles(0, 0, math.rad(90)) else CFrame.identity
		part.CFrame = origin * CFrame.new(vec(stud.pos)) * turn
		add(part)
	end

	model.PrimaryPart = hull
	-- Con streaming, los botes lejanos deben seguir llegando a todos (minimapa) y completos.
	model.ModelStreamingMode = Enum.ModelStreamingMode.Persistent
	model.Parent = parent

	for _, part in welded do
		local weld = Instance.new("WeldConstraint")
		weld.Part0 = hull
		weld.Part1 = part
		weld.Parent = part
	end

	return { Model = model, Hull = hull, Seat = seat }
end

return BoatBuilder
