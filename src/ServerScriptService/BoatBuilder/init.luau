-- Construye el bote de un jugador con el aspecto del bote blanco del video: casco blanco angular,
-- costados inclinados, proa en punta y un respaldo alto con ranuras tras el asiento.
-- Solo el casco y la proa colisionan; el resto es decoración sin masa.
local CollectionService = game:GetService("CollectionService")

local BoatBuilder = {}

local WHITE = Color3.fromRGB(240, 240, 245)
local GREY = Color3.fromRGB(205, 208, 218)
local DARK = Color3.fromRGB(40, 40, 45)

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

-- Devuelve { Model, Hull, Seat }. `base` es la posición del casco sobre el hielo.
function BoatBuilder.create(player: Player, base: CFrame, boatConfig, parent: Instance)
	local model = Instance.new("Model")
	model.Name = "Boat_" .. player.UserId

	local props = PhysicalProperties.new(0.7, 0, boatConfig.Bounciness, 1, 100)
	local origin = base * CFrame.new(0, HULL_SIZE.Y / 2 + 0.05, 0)

	local hull = newPart("Hull", HULL_SIZE, origin, WHITE, model)
	hull.CustomPhysicalProperties = props

	local bow = newPart("Bow", Vector3.new(3.25, HULL_SIZE.Y, 3.25), origin * BOW_OFFSET, WHITE, model)
	bow.CustomPhysicalProperties = props

	local seat = Instance.new("Seat")
	seat.Name = "Seat"
	seat.Size = Vector3.new(2, 0.5, 2)
	seat.CFrame = origin * SEAT_OFFSET
	seat.Color = DARK
	seat.Material = Enum.Material.SmoothPlastic
	seat.CollisionGroup = "Boats"
	seat.CanCollide = false
	seat.Massless = true
	seat.Parent = model

	-- Faro ligero. Nace apagado: AtmosphereClient lo enciende y gradúa según la hora y la calidad gráfica.
	local headlight = Instance.new("SpotLight")
	headlight.Name = "Headlight"
	headlight.Face = Enum.NormalId.Front
	headlight.Angle = 60
	headlight.Range = 36
	headlight.Brightness = 0
	headlight.Color = Color3.fromRGB(205, 235, 255)
	headlight.Shadows = false
	headlight.Enabled = false
	headlight.Parent = hull
	CollectionService:AddTag(headlight, "BoatLight")

	local welded = { bow, seat }
	local function add(part: BasePart)
		table.insert(welded, part)
	end

	-- Costados inclinados hacia fuera, como la borda angular del bote.
	for _, side in { -1, 1 } do
		add(decor(
			"Side",
			Vector3.new(0.5, 1.6, 7.4),
			origin * CFrame.new(side * 2.45, 0.6, 0.2) * CFrame.Angles(0, 0, math.rad(-side * 22)),
			WHITE,
			model
		))
		add(decor("Rim", Vector3.new(0.35, 0.3, 6.6), origin * CFrame.new(side * 2.9, 1.3, 0.2), GREY, model))
	end

	-- Cubierta delantera elevada y borde de proa.
	add(decor("Deck", Vector3.new(3.8, 0.4, 3), origin * CFrame.new(0, 0.85, -2.6), GREY, model))

	-- Respaldo alto con ranuras, detrás del asiento y ligeramente inclinado.
	local back = origin * CFrame.new(0, 1.0, 3.3) * CFrame.Angles(math.rad(-12), 0, 0)
	add(decor("Backrest", Vector3.new(3.4, 3.4, 0.45), back * CFrame.new(0, 1.7, 0), WHITE, model))
	for i = 0, 3 do
		add(decor("Slat", Vector3.new(3.7, 0.22, 0.75), back * CFrame.new(0, 0.5 + i * 0.85, 0.1), GREY, model))
	end

	model.PrimaryPart = hull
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
