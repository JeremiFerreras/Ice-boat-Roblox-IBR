-- Construye el circuito de hielo a partir de TrackLayout: suelo en tramos inclinados, muros
-- rebotantes a ambos lados (bajos a la vista, con la colisión de siempre), marcas de frenado antes de la horquilla y la parrilla de salida.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local TrackLayout = require(ReplicatedStorage.Shared.TrackLayout)
local Maps = require(ReplicatedStorage.Shared.Maps)

local TrackBuilder = {}

-- Los muros se ven bajos pero chocan como siempre: la colisión mide WALL_HEIGHT (invisible) y lo que se
-- ve mide WALL_VISIBLE_HEIGHT. Para cambiar el aspecto basta con tocar la segunda; la primera es la física.
local WALL_HEIGHT = 14
local WALL_VISIBLE_HEIGHT = 5
local WALL_THICKNESS = 3
local FLOOR_THICKNESS = 3
local GRID_ROWS = 4
local GRID_SPACING = 18
local GRID_OFFSET = 16
local STRIPE_RADIUS_LIMIT = 140 -- las curvas más cerradas llevan muro a rayas coral y blancas

local ICE = Color3.fromRGB(198, 234, 244) -- hielo claro y limpio (casi blanco azulado)
local ICE_FROST = Color3.fromRGB(222, 244, 250) -- franjas de escarcha, algo más blancas
local PAD = Color3.fromRGB(38, 40, 58)
local PAD_GLOW = Color3.fromRGB(255, 214, 64)
local WALL = Color3.fromRGB(240, 224, 186) -- muros de arena clara
local RED = Color3.fromRGB(240, 112, 72) -- coral (franjas de curva y de frenado)
local WHITE = Color3.fromRGB(250, 248, 240)

local pause: (() -> ())? -- reparte la construcción entre frames (opts.yield)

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
	if pause then
		pause()
	end
	return part
end

-- Marcas planas sobre el hielo (escarcha, grietas, rayas, señales, pads). Cada tipo tiene su propia franja
-- de altura (una lámina fina que no toca a las de otros tipos): así dos marcas que se pisan no comparten
-- ni la cara de arriba ni los cantos, y no hay z-fighting (el parpadeo de dos caras en el mismo sitio).
-- tests/luau/run-overlap-tests.luau comprueba que no haya caras coplanares solapadas.
local MARK_THICKNESS = 0.05
local LAYERS = { -- altura de la cara superior de cada tipo sobre el hielo (studs)
	Frost = 0.08,
	Crack = 0.15,
	Line = 0.22,
	Sign = 0.29,
	Pad = 0.36,
	PadArrow = 0.43,
}

-- `aim` tiene su origen sobre el hielo y su Z siguiendo el trazado (con la pendiente).
local function flatMark(name: string, width: number, length: number, aim: CFrame, x: number, z: number, yaw: number, layerName: string, color: Color3, parent: Instance)
	local top = LAYERS[layerName]
	local part = newPart(
		name,
		Vector3.new(width, MARK_THICKNESS, length),
		aim * CFrame.new(x, top - MARK_THICKNESS / 2, z) * CFrame.Angles(0, yaw, 0),
		color,
		parent
	)
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	return part
end

-- Orientación sobre el hielo en un punto del trazado, inclinada con la pendiente.
local function surfaceAim(frame): CFrame
	local at = Vector3.new(frame.x, frame.y, frame.z)
	return CFrame.lookAt(at, at + Vector3.new(frame.dx, frame.slope, frame.dz))
end

-- ¿Las muestras i-reach..i+reach son del mismo tramo recto y con la misma pendiente? (la escarcha ocupa
-- varias muestras y es plana: donde la pendiente cambia, el hielo la atravesaría)
local function inStraight(samples, i: number, reach: number): boolean
	local count = #samples
	local sector = samples[i].sector
	for k = -reach, reach do
		local other = samples[(i - 1 + k) % count + 1]
		if other.sector ~= sector or other.curvature ~= 0 or math.abs(other.slope - samples[i].slope) > 0.003 then
			return false
		end
	end
	return true
end

local function point(sample): Vector3
	return Vector3.new(sample.x, sample.y, sample.z)
end

-- Lado derecho del rumbo (+1) o izquierdo (-1) como vector horizontal.
local function sideVector(sample, side: number): Vector3
	return Vector3.new(-sample.dz, 0, sample.dx) * side
end

-- Giro entre dos muestras consecutivas (rad), para solapar las piezas en las curvas.
local function turnBetween(a, b): number
	local dot = math.clamp(a.dx * b.dx + a.dz * b.dz, -1, 1)
	return math.acos(dot)
end

-- Colores de muros por tema (el hielo es igual en todos los mapas).
local THEMES = {
	verano = { wall = Color3.fromRGB(240, 224, 186), stripe = Color3.fromRGB(240, 112, 72) },
	atardecer = { wall = Color3.fromRGB(222, 156, 118), stripe = Color3.fromRGB(150, 48, 62) },
}
local WARNING = Color3.fromRGB(255, 214, 40) -- amarillo de aviso de la rampa de salto

-- opts (opcional): { name = "Track", offset = Vector3 (desplaza todo), spawn = true, parent = true,
-- yield = función llamada tras cada pieza, parts = "physics" (servidor) | "looks" (cliente) | nil (todo) }
function TrackBuilder.build(boatConfig, map, opts)
	opts = opts or {}
	pause = opts.yield
	map = map or Maps.List[1]
	local theme = THEMES[map.theme] or THEMES.verano
	WALL, RED = theme.wall, theme.stripe
	local START_DISTANCE = map.startDistance
	local layout = Maps.layout(map, TrackLayout)
	local samples = layout.samples
	local count = #samples

	local folder = Instance.new("Folder")
	folder.Name = opts.name or "Track"
	local floors = Instance.new("Folder")
	floors.Name = "Floor" -- el cliente lanza rayos solo contra esta carpeta para medir la pendiente
	floors.Parent = folder
	local walls = Instance.new("Folder")
	walls.Name = "Walls" -- colisión de los muros (invisible)
	walls.Parent = folder
	local wallLooks = Instance.new("Folder")
	wallLooks.Name = "WallLooks" -- lo que se ve de los muros: solo decoración, sin colisión
	wallLooks.Parent = folder
	local marks = Instance.new("Folder")
	marks.Name = "Marks"
	marks.Parent = folder

	-- Sin fricción. La elasticidad del suelo pesa mucho para que el bote no rebote al caer o al cambiar
	-- de pendiente; las paredes sí rebotan.
	local iceProps = PhysicalProperties.new(1, 0, 0, 1, 100)
	local wallProps = PhysicalProperties.new(1, 0, boatConfig.Bounciness, 1, 100)

	local iceRng = Random.new(777)
	local minY, minX, maxX, minZ, maxZ = math.huge, math.huge, -math.huge, math.huge, -math.huge

	for i, a in samples do
		local b = samples[i % count + 1]
		local pa, pb = point(a), point(b)
		local direction = (pb - pa).Unit
		local length = (pb - pa).Magnitude
		local overlap = 0.5 + a.width / 2 * math.tan(turnBetween(a, b) / 2 + 0.001)
		minY = math.min(minY, a.y)
		minX, maxX = math.min(minX, a.x), math.max(maxX, a.x)
		minZ, maxZ = math.min(minZ, a.z), math.max(maxZ, a.z)

		-- Suelo: la cara superior pasa por la línea central del trazado.
		local mid = (pa + pb) / 2
		local aim = CFrame.lookAt(mid, mid + direction)
		local floor = newPart(
			"Ice",
			Vector3.new((a.width + b.width) / 2 + WALL_THICKNESS, FLOOR_THICKNESS, length + overlap * 2),
			aim * CFrame.new(0, -FLOOR_THICKNESS / 2, 0),
			ICE,
			floors
		)
		floor.Material = Enum.Material.Ice
		floor.CollisionGroup = "TrackFloor" -- los botes no chocan con el suelo: lo siguen con rayos (sin falsos choques en las juntas)
		floor.CustomPhysicalProperties = iceProps
		floor.Reflectance = 0.08 -- brillo suave de hielo pulido

		-- Hielo "limpio": base clara y uniforme (el color no varía entre piezas: se solapan) con franjas
		-- de escarcha translúcidas y grietas finas encima, repartidas sin patrón visible.
		-- La escarcha va solo en rectas: en curvas con pendiente las losas del suelo se cruzan un poco y
		-- una mancha grande quedaría a medias bajo el hielo.
		if i % 5 == 0 and a.curvature == 0 and inStraight(samples, i, 4) then
			local frostWidth = a.width * iceRng:NextNumber(0.2, 0.5)
			local lateral = iceRng:NextNumber(-0.5, 0.5) * (a.width - frostWidth)
			local frost = flatMark("Frost", frostWidth, iceRng:NextNumber(6, 12), aim, lateral, 0, 0, "Frost", ICE_FROST, marks)
			frost.Transparency = 0.55
			frost.Material = Enum.Material.Glass
		end
		if i % 6 == 0 then
			local crackX = iceRng:NextNumber(-0.42, 0.42) * a.width
			local crackYaw = math.rad(iceRng:NextNumber(-40, 40))
			local crack = flatMark("Crack", 0.16, iceRng:NextNumber(7, 16), aim, crackX, 0, crackYaw, "Crack", Color3.fromRGB(245, 253, 255), marks)
			crack.Transparency = 0.2
		end

		-- Líneas de borde discontinuas (cada dos muestras) y raya central (cada cuatro): dan referencia de
		-- velocidad y de por dónde va la trazada.
		if i % 2 == 0 then
			for _, side in { -1, 1 } do
				flatMark("EdgeLine", 1.2, 4.6, aim, side * (a.width / 2 - 2), 0, 0, "Line", Color3.fromRGB(245, 250, 255), marks)
			end
		end
		if i % 4 == 0 then
			flatMark("CenterLine", 0.8, 5.4, aim, 0, 0, 0, "Line", Color3.fromRGB(255, 240, 200), marks)
		end

		-- Muros a ambos lados, con rayas en el lado exterior de las curvas cerradas.
		for _, side in { -1, 1 } do
			local ea = pa + sideVector(a, side) * (a.width / 2 + WALL_THICKNESS / 2)
			local eb = pb + sideVector(b, side) * (b.width / 2 + WALL_THICKNESS / 2)
			local wallMid = (ea + eb) / 2 + Vector3.new(0, WALL_HEIGHT / 2 - 1, 0)
			local color = WALL
			if a.curvature ~= 0 and 1 / math.abs(a.curvature) <= STRIPE_RADIUS_LIMIT then
				local outer = if a.curvature > 0 then -1 else 1
				if side == outer then
					color = if math.floor(i / 3) % 2 == 0 then RED else WHITE
				end
			end
			local length = (eb - ea).Magnitude + WALL_THICKNESS

			-- Colisión: misma forma y altura de siempre, pero invisible.
			local wall = newPart(
				"Wall",
				Vector3.new(WALL_THICKNESS, WALL_HEIGHT, length),
				CFrame.lookAt(wallMid, wallMid + (eb - ea)),
				color,
				walls
			)
			wall.Transparency = 1
			wall.CastShadow = false
			wall.CustomPhysicalProperties = wallProps

			-- Lo que se ve: mismo trazado y misma base, mucho más bajo, sin colisión. Los tramos de distinto
			-- color se solapan en las juntas de las curvas, así que cada color sobresale un poco más que el
			-- anterior (nivel 0 arena, 1 blanco, 2 rojo): sus caras nunca coinciden en el mismo plano.
			local level = if color == WALL then 0 elseif color == WHITE then 1 else 2
			local lookMid = (ea + eb) / 2 + Vector3.new(0, WALL_VISIBLE_HEIGHT / 2 - 1, 0)
			local look = newPart(
				"WallLook",
				Vector3.new(WALL_THICKNESS + 0.3 * level, WALL_VISIBLE_HEIGHT + 0.3 * level, length),
				CFrame.lookAt(lookMid, lookMid + (eb - ea)),
				color,
				wallLooks
			)
			look.Material = if color == WALL then Enum.Material.Sandstone else Enum.Material.SmoothPlastic
			look.CanCollide = false
			look.CanQuery = false
			look.CanTouch = false
		end
	end

	-- Marcas de frenado antes de las curvas duras: 1, 2 y 3 franjas a 150, 100 y 50 studs.
	for _, brake in map.brakeMarks do
		local curveStart = TrackLayout.sectorStart(layout, brake.sector)
		if curveStart then
			for index, before in brake.before do
				local stripes = index
				for k = 0, stripes - 1 do
					local frame = TrackLayout.frameAt(layout, curveStart - before + k * 5)
					flatMark("BrakeMark", frame.width, 2, surfaceAim(frame), 0, 0, 0, "Sign", RED, marks)
				end
			end
		end
	end

	-- Rampas de salto: franjas amarillas de aviso en la aproximación (cada vez más juntas) y flechas
	-- amarillas sobre la rampa; el aterrizaje lleva una franja verde de "zona segura".
	for _, name in map.jumps do
		local jumpStart, jumpLength = TrackLayout.sectorRange(layout, name)
		if jumpStart and jumpLength and map.jump then
			local function strip(distance: number, depth: number, color: Color3)
				local frame = TrackLayout.frameAt(layout, distance)
				local mark = flatMark("JumpMark", frame.width, depth, surfaceAim(frame), 0, 0, 0, "Sign", color, marks)
				mark.Material = Enum.Material.Neon
			end
			for k = 1, 4 do
				strip(jumpStart - 40 * k, 3, WARNING)
			end
			local rampStart = jumpStart + map.jump.lipAt - Maps.JumpShape.ramp
			for d = 0, Maps.JumpShape.ramp - 5, 10 do
				strip(rampStart + d, 2, WARNING)
			end
			strip(jumpStart + map.jump.lipAt - 1, 2.5, Color3.fromRGB(255, 255, 255))
			strip(jumpStart + map.jump.lipAt + Maps.JumpShape.land * 0.55, 6, Color3.fromRGB(70, 214, 120))
		end
	end

	-- Pads de impulso (solo en subidas): base oscura con tres flechas luminosas hacia delante. La base es
	-- la única pieza que "ve" el cliente para saber si está encima (CanQuery); no tiene colisión.
	local pads = Instance.new("Folder")
	pads.Name = "Pads"
	pads.Parent = folder
	local chevronAngle = math.rad(45)
	for _, distance in TrackLayout.padDistances(layout) do
		local frame = TrackLayout.frameAt(layout, distance)
		local aim = surfaceAim(frame)
		local base = flatMark("Pad", frame.width * boatConfig.PadWidthScale, boatConfig.PadLength, aim, 0, 0, 0, "Pad", PAD, pads)
		base.CanQuery = true -- el cliente la usa para saber si el bote está encima
		for _, zOffset in { 4.5, 0, -4.5 } do
			for _, side in { -1, 1 } do
				local barLength = 5
				local x = side * math.sin(chevronAngle) * barLength / 2
				local z = zOffset - 1.5 + math.cos(chevronAngle) * barLength / 2
				local bar = flatMark("PadArrow", 0.9, barLength, aim, x, z, side * chevronAngle, "PadArrow", PAD_GLOW, pads)
				bar.Material = Enum.Material.Neon
			end
		end
	end

	-- Línea de salida y parrilla de 8 puestos (2 columnas x 4 filas) detrás de ella.
	local startFrame = TrackLayout.frameAt(layout, START_DISTANCE)
	flatMark("StartLine", startFrame.width - WALL_THICKNESS, 3, surfaceAim(startFrame), 0, 0, 0, "Sign", Color3.fromRGB(30, 30, 30), marks)

	local slots = {}
	for row = 0, GRID_ROWS - 1 do
		local frame = TrackLayout.frameAt(layout, START_DISTANCE - 25 - row * GRID_SPACING)
		local forward = Vector3.new(frame.dx, 0, frame.dz)
		local right = Vector3.new(-frame.dz, 0, frame.dx)
		for _, column in { -1, 1 } do
			local position = Vector3.new(frame.x, frame.y, frame.z) + right * column * GRID_OFFSET
			table.insert(slots, CFrame.lookAt(position, position + forward))
		end
	end

	local spawn = Instance.new("SpawnLocation")
	spawn.Name = "Spawn"
	spawn.Enabled = opts.spawn ~= false
	spawn.Anchored = true
	spawn.CanCollide = false
	spawn.Transparency = 1
	spawn.Neutral = true
	spawn.Size = Vector3.new(6, 1, 6)
	spawn.CFrame = CFrame.new(slots[1].Position + Vector3.new(0, 0.5, 0))
	spawn.Parent = folder

	-- Suelo de fondo (hierba) muy por debajo del circuito: referencia visual y red de seguridad.
	local ground = newPart(
		"Ground",
		Vector3.new(maxX - minX + 1600, 4, maxZ - minZ + 1600),
		CFrame.new((minX + maxX) / 2, minY - 32, (minZ + maxZ) / 2),
		Color3.fromRGB(96, 168, 80),
		folder
	)
	ground.Material = Enum.Material.Grass

	-- Desplazamiento (el lobby se construye con el mismo código pero lejos del mapa de carrera).
	local offset = opts.offset
	if offset then
		for _, descendant in folder:GetDescendants() do
			if descendant:IsA("BasePart") then
				descendant.CFrame += offset
			end
		end
		for i, slot in slots do
			slots[i] = slot + offset
		end
		minX, maxX = minX + offset.X, maxX + offset.X
		minZ, maxZ = minZ + offset.Z, maxZ + offset.Z
		minY += offset.Y
	end

	pause = nil
	-- Muros visibles y marcas no tienen colisión: los crea cada cliente y el servidor no los replica.
	if opts.parts == "physics" then
		wallLooks:Destroy()
		marks:Destroy()
	elseif opts.parts == "looks" then
		for _, child in { floors, walls, pads, spawn, ground } do
			child:Destroy()
		end
	end
	if opts.parent ~= false then
		folder.Parent = workspace
	end
	return {
		Folder = folder,
		Slots = slots,
		Layout = layout,
		Map = map,
		StartDistance = START_DISTANCE,
		WallThickness = WALL_THICKNESS,
		FloorThickness = FLOOR_THICKNESS,
		Bounds = { minX = minX, maxX = maxX, minZ = minZ, maxZ = maxZ, minY = minY, groundY = minY - 30 },
	}
end

return TrackBuilder
