-- Construye la pista de hielo: suelo de hielo (sin fricción), muros rebotantes y la parrilla de salida.
-- Dos rectángulos redondeados (exterior e interior) dejan un circuito cerrado de 90 studs de ancho.
local TrackBuilder = {}

local OUTER = { w = 420, d = 300, r = 110 }
local INNER = { w = 240, d = 120, r = 20 }
local WALL_HEIGHT = 10
local WALL_THICKNESS = 3
local CORNER_SEGMENTS = 10
local START_X = 0
-- Reflejo del hielo: suave, no espejo (el resto lo da EnvironmentSpecularScale, ver Shared/Atmosphere).
local ICE_REFLECTANCE = 0.06

local function roundedRect(w: number, d: number, r: number)
	local points = {}
	local hw, hd = w / 2 - r, d / 2 - r
	local corners = { { hw, hd, 0 }, { -hw, hd, 90 }, { -hw, -hd, 180 }, { hw, -hd, 270 } }
	for _, corner in corners do
		for i = 0, CORNER_SEGMENTS do
			local a = math.rad(corner[3] + 90 * i / CORNER_SEGMENTS)
			table.insert(points, Vector3.new(corner[1] + r * math.cos(a), 0, corner[2] + r * math.sin(a)))
		end
	end
	return points
end

local function newPart(name: string, size: Vector3, cframe: CFrame, color: Color3, parent: Instance)
	local part = Instance.new("Part")
	part.Name = name
	part.Anchored = true
	part.Size = size
	part.CFrame = cframe
	part.Color = color
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Parent = parent
	return part
end

function TrackBuilder.build(boatConfig)
	local folder = Instance.new("Folder")
	folder.Name = "Track"

	-- Sin fricción y con rebote: la elasticidad pesa mucho para que mande sobre la del bote.
	local iceProps = PhysicalProperties.new(1, 0, 0, 1, 1)
	local wallProps = PhysicalProperties.new(1, 0, boatConfig.Bounciness, 1, 100)

	local floor = newPart(
		"Ice",
		Vector3.new(OUTER.w + 80, 4, OUTER.d + 80),
		CFrame.new(0, -2, 0),
		Color3.fromRGB(165, 215, 245),
		folder
	)
	floor.Material = Enum.Material.Ice
	floor.Reflectance = ICE_REFLECTANCE
	floor.CustomPhysicalProperties = iceProps

	local walls = Instance.new("Folder")
	walls.Name = "Walls"
	walls.Parent = folder
	for _, shape in { OUTER, INNER } do
		local points = roundedRect(shape.w, shape.d, shape.r)
		for i, a in points do
			local b = points[i % #points + 1]
			local length = (b - a).Magnitude
			if length > 0.01 then
				local mid = (a + b) / 2 + Vector3.new(0, WALL_HEIGHT / 2, 0)
				local wall = newPart(
					"Wall",
					Vector3.new(WALL_THICKNESS, WALL_HEIGHT, length + 0.6),
					CFrame.lookAt(mid, mid + (b - a)),
					Color3.fromRGB(215, 235, 250),
					walls
				)
				wall.Material = Enum.Material.SmoothPlastic
				wall.CustomPhysicalProperties = wallProps
			end
		end
	end

	-- Corredor de salida: la mitad del circuito en z positivo. Los botes miran a +X.
	local laneZ = (OUTER.d / 2 + INNER.d / 2) / 2
	local corridorWidth = (OUTER.d - INNER.d) / 2
	local line = newPart(
		"StartLine",
		Vector3.new(3, 0.1, corridorWidth - WALL_THICKNESS),
		CFrame.new(START_X, 0.05, laneZ),
		Color3.fromRGB(30, 30, 30),
		folder
	)
	line.CanCollide = false

	-- Parrilla de 8 puestos: 2 columnas x 4 filas detrás de la línea.
	local slots = {}
	for row = 0, 3 do
		for col = -1, 1, 2 do
			local pos = Vector3.new(START_X - 22 - row * 18, 0, laneZ + col * 16)
			table.insert(slots, CFrame.lookAt(pos, pos + Vector3.xAxis))
		end
	end

	-- Punto de aparición del motor: el servidor igualmente coloca a cada jugador dentro de su bote.
	local spawn = Instance.new("SpawnLocation")
	spawn.Name = "Spawn"
	spawn.Anchored = true
	spawn.CanCollide = false
	spawn.Transparency = 1
	spawn.Neutral = true
	spawn.Size = Vector3.new(6, 1, 6)
	spawn.CFrame = CFrame.new(slots[1].Position + Vector3.new(0, 0.5, 0))
	spawn.Parent = folder

	folder.Parent = workspace
	return { Folder = folder, Slots = slots }
end

return TrackBuilder
