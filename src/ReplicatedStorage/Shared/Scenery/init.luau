-- Entorno del circuito (estética de verano): bancos de arena junto a los muros con palmeras, árboles,
-- rocas con musgo, sombrillas y toallas, tablas de surf y castillos de arena; pilares de piedra bajo la
-- pista; lagunas turquesa y bosque abajo; colinas verdes al fondo; arco de salida con banderines de
-- colores; y luz de sol alto con atmósfera cálida. Todo con materiales de Roblox (sin assets externos).
-- La colocación usa un generador con semilla fija: el paisaje es igual en cada partida.
local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local TrackLayout = require(ReplicatedStorage.Shared.TrackLayout)

local Scenery = {}

local SHOULDER_MAX = 90
local SHOULDER_MARGIN = 12
local PILLAR_EVERY = 12 -- muestras entre pilares (12 x 5 = 60 studs)

local SAND = Color3.fromRGB(236, 216, 168)
local SAND_LIGHT = Color3.fromRGB(244, 228, 186)
local GRASS = Color3.fromRGB(104, 172, 84)
local LEAF = Color3.fromRGB(52, 156, 76)
local LEAF_LIGHT = Color3.fromRGB(86, 182, 88)
local TRUNK = Color3.fromRGB(128, 92, 58)
local ROCK = Color3.fromRGB(168, 156, 138)
local MOSS = Color3.fromRGB(96, 150, 82)
local WHITE = Color3.fromRGB(250, 248, 240)
local CORAL = Color3.fromRGB(240, 112, 72)
local SUN = Color3.fromRGB(255, 204, 72)
local TURQUOISE = Color3.fromRGB(46, 190, 204)
local WARM_STONE = Color3.fromRGB(226, 204, 160)

local FLOWER_COLORS, BOARD_COLORS

-- Temas: cada mapa elige uno. `applyTheme` reasigna la paleta de arriba (las funciones de dibujo la leen
-- al construir), así que el mismo código hace un mapa de verano o de atardecer.
local THEMES = {
	verano = {
		colors = {
			SAND = Color3.fromRGB(236, 216, 168), SAND_LIGHT = Color3.fromRGB(244, 228, 186), GRASS = Color3.fromRGB(104, 172, 84),
			LEAF = Color3.fromRGB(52, 156, 76), LEAF_LIGHT = Color3.fromRGB(86, 182, 88), TRUNK = Color3.fromRGB(128, 92, 58),
			ROCK = Color3.fromRGB(168, 156, 138), MOSS = Color3.fromRGB(96, 150, 82), CORAL = Color3.fromRGB(240, 112, 72),
			SUN = Color3.fromRGB(255, 204, 72), TURQUOISE = Color3.fromRGB(46, 190, 204), WARM_STONE = Color3.fromRGB(226, 204, 160),
		},
		light = {
			-- Tarde luminosa pero suave: menos exposición y reflejo para que el hielo conserve detalle.
			clock = 14.9, brightness = 2.0, exposure = -0.25,
			ambient = Color3.fromRGB(116, 123, 126), outdoorAmbient = Color3.fromRGB(143, 150, 151),
			diffuse = 0.42, specular = 0.32,
			atmColor = Color3.fromRGB(214, 219, 212), atmDecay = Color3.fromRGB(145, 151, 150),
			density = 0.27, glare = 0.08, haze = 1.35, tint = Color3.fromRGB(246, 242, 232),
			saturation = 0.06, contrast = 0.10,
			bloomIntensity = 0.12, bloomSize = 20, bloomThreshold = 1.85,
			rays = 0.025, cloudCover = 0.42, cloudDensity = 0.48, cloudColor = Color3.fromRGB(229, 232, 227),
		},
	},
	atardecer = {
		colors = {
			SAND = Color3.fromRGB(214, 150, 104), SAND_LIGHT = Color3.fromRGB(232, 178, 130), GRASS = Color3.fromRGB(138, 128, 70),
			LEAF = Color3.fromRGB(176, 108, 48), LEAF_LIGHT = Color3.fromRGB(216, 150, 62), TRUNK = Color3.fromRGB(96, 62, 44),
			ROCK = Color3.fromRGB(150, 100, 86), MOSS = Color3.fromRGB(128, 112, 60), CORAL = Color3.fromRGB(204, 72, 72),
			SUN = Color3.fromRGB(255, 170, 60), TURQUOISE = Color3.fromRGB(78, 120, 190), WARM_STONE = Color3.fromRGB(190, 120, 92),
		},
		light = {
			-- Atardecer cálido, sin quemar los blancos ni teñir todo de naranja.
			clock = 17.7, brightness = 2.0, exposure = -0.18,
			ambient = Color3.fromRGB(112, 94, 90), outdoorAmbient = Color3.fromRGB(153, 125, 117),
			diffuse = 0.40, specular = 0.32,
			atmColor = Color3.fromRGB(238, 183, 148), atmDecay = Color3.fromRGB(173, 111, 97),
			density = 0.30, glare = 0.12, haze = 1.7, tint = Color3.fromRGB(248, 233, 219),
			saturation = 0.10, contrast = 0.11,
			bloomIntensity = 0.13, bloomSize = 22, bloomThreshold = 1.85,
			rays = 0.06, cloudCover = 0.55, cloudDensity = 0.50, cloudColor = Color3.fromRGB(236, 210, 190),
		},
	},
}
local light = THEMES.verano.light

local function applyTheme(name: string?)
	local theme = THEMES[name or "verano"] or THEMES.verano
	local c = theme.colors
	SAND, SAND_LIGHT, GRASS, LEAF, LEAF_LIGHT, TRUNK = c.SAND, c.SAND_LIGHT, c.GRASS, c.LEAF, c.LEAF_LIGHT, c.TRUNK
	ROCK, MOSS, CORAL, SUN, TURQUOISE, WARM_STONE = c.ROCK, c.MOSS, c.CORAL, c.SUN, c.TURQUOISE, c.WARM_STONE
	FLOWER_COLORS = { CORAL, SUN, WHITE, Color3.fromRGB(236, 120, 170), Color3.fromRGB(150, 110, 220) }
	BOARD_COLORS = { TURQUOISE, CORAL, SUN, Color3.fromRGB(120, 210, 150) }
	light = theme.light
end

local pause: (() -> ())? -- reparte la construcción entre frames (ver Scenery.build)

local function part(name: string, size: Vector3, cframe: CFrame, color: Color3, material: Enum.Material, parent: Instance)
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Size = size
	p.CFrame = cframe
	p.Color = color
	p.Material = material
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = parent
	if pause then
		pause()
	end
	return p
end

-- Cilindro vertical (el eje de un cilindro de Roblox es X: se gira para ponerlo de pie).
local function column(name: string, height: number, diameter: number, center: Vector3, color: Color3, material: Enum.Material, parent: Instance)
	local p = part(name, Vector3.new(height, diameter, diameter), CFrame.new(center) * CFrame.Angles(0, 0, math.rad(90)), color, material, parent)
	p.Shape = Enum.PartType.Cylinder
	return p
end

local function ball(name: string, diameter: number, center: Vector3, color: Color3, material: Enum.Material, parent: Instance)
	local p = part(name, Vector3.new(diameter, diameter, diameter), CFrame.new(center), color, material, parent)
	p.Shape = Enum.PartType.Ball
	return p
end

local function folder(name: string, parent: Instance)
	local f = Instance.new("Folder")
	f.Name = name
	f.Parent = parent
	return f
end

-- Mallas de la palmera (una por color). size y center son los de cada .obj a escala 1.
local PALM_MESHES = {
	trunk = { id = 81524506412267, size = Vector3.new(2.05, 9.6, 1.2), center = Vector3.new(0.425, 4.8, 0) },
	leaf = { id = 137185971829194, size = Vector3.new(11.411, 3.487, 12.679), center = Vector3.new(-0.797, -1.631, -0.487) },
	leafLight = { id = 114037419295679, size = Vector3.new(13.31, 3.487, 12.679), center = Vector3.new(0.153, -1.631, 0.487) },
	coconuts = { id = 95682469869848, size = Vector3.new(1.9, 0.9, 1.3), center = Vector3.new(0, -0.8, 0) },
}
local palmTemplates: { [string]: MeshPart }? = nil

-- Descarga las mallas (cede). Si alguna falla, las palmeras se arman con piezas como antes.
function Scenery.loadMeshes()
	local AssetService = game:GetService("AssetService")
	local loaded = {}
	for key, mesh in PALM_MESHES do
		local ok, result = pcall(function()
			return AssetService:CreateMeshPartAsync(Content.fromAssetId(mesh.id), {
				CollisionFidelity = Enum.CollisionFidelity.Box,
				RenderFidelity = Enum.RenderFidelity.Precise,
			})
		end)
		if not ok then
			warn("No se pudo cargar la malla de palmera " .. key .. ": " .. tostring(result))
			return
		end
		loaded[key] = result
	end
	palmTemplates = loaded
end

local function meshPart(name: string, key: string, scale: number, frame: CFrame, color: Color3, material: Enum.Material, parent: Instance)
	local mesh = PALM_MESHES[key]
	local p = (palmTemplates :: any)[key]:Clone()
	p.Name = name
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Size = mesh.size * scale
	p.CFrame = frame * CFrame.new(mesh.center * scale)
	p.Color = color
	p.Material = material
	p.Parent = parent
	if pause then
		pause()
	end
end

-- Palmera: tronco que se curva un poco (tramos algo desplazados) y copa de hojas largas que cuelgan.
local function palm(position: Vector3, scale: number, parent: Instance)
	local yaw = (position.X * 7 + position.Z * 13) % 6.28
	local lean = Vector3.new(math.cos(yaw), 0, math.sin(yaw))
	local segmentHeight = 3.2 * scale
	local top = position
	if palmTemplates then
		top = position + Vector3.new(0, 3 * segmentHeight, 0) + lean * (2.1 * scale)
		meshPart("Trunk", "trunk", scale, CFrame.new(position) * CFrame.Angles(0, -yaw, 0), TRUNK, Enum.Material.Wood, parent)
		local crown = CFrame.new(top) * CFrame.Angles(0, yaw, 0)
		meshPart("Frond", "leaf", scale, crown, LEAF, Enum.Material.Grass, parent)
		meshPart("Frond", "leafLight", scale, crown, LEAF_LIGHT, Enum.Material.Grass, parent)
		meshPart("Coconut", "coconuts", scale, CFrame.new(top), Color3.fromRGB(92, 64, 40), Enum.Material.SmoothPlastic, parent)
		return
	end
	for step = 1, 3 do
		local center = top + Vector3.new(0, segmentHeight / 2, 0)
		column("Trunk", segmentHeight, (1.4 - step * 0.2) * scale, center, TRUNK, Enum.Material.Wood, parent)
		top = top + Vector3.new(0, segmentHeight, 0) + lean * (0.35 * step * scale)
	end
	for k = 1, 7 do
		local length = 7.5 * scale
		local frond = part(
			"Frond",
			Vector3.new(length, 0.25 * scale, 1.7 * scale),
			CFrame.new(top) * CFrame.Angles(0, yaw + k / 7 * math.pi * 2, 0) * CFrame.Angles(0, 0, -0.45) * CFrame.new(length / 2, 0, 0),
			if k % 2 == 0 then LEAF else LEAF_LIGHT,
			Enum.Material.Grass,
			parent
		)
		frond.Name = "Frond"
	end
	for k = 1, 2 do
		ball("Coconut", 0.9 * scale, top + Vector3.new(k - 1.5, -0.8 * scale, 0.4 * k - 0.6), Color3.fromRGB(92, 64, 40), Enum.Material.SmoothPlastic, parent)
	end
end

-- Árbol redondo y frondoso (tronco con tres copas de hojas).
local function bushyTree(position: Vector3, scale: number, parent: Instance)
	local trunkHeight = 5 * scale
	column("Trunk", trunkHeight, 1.6 * scale, position + Vector3.new(0, trunkHeight / 2, 0), TRUNK, Enum.Material.Wood, parent)
	local crown = position + Vector3.new(0, trunkHeight + 2.2 * scale, 0)
	ball("Leaves", 8 * scale, crown, LEAF, Enum.Material.Grass, parent)
	ball("Leaves", 6 * scale, crown + Vector3.new(2.6 * scale, 1.2 * scale, 0.8 * scale), LEAF_LIGHT, Enum.Material.Grass, parent)
	ball("Leaves", 5.5 * scale, crown + Vector3.new(-2.2 * scale, 0.6 * scale, -1.4 * scale), LEAF, Enum.Material.Grass, parent)
end

FLOWER_COLORS = { CORAL, SUN, WHITE, Color3.fromRGB(236, 120, 170), Color3.fromRGB(150, 110, 220) }

-- Mancha de césped con unas flores alrededor del pie de un árbol (la posición decide los colores).
local function grassPatch(position: Vector3, scale: number, parent: Instance)
	column("GrassPatch", 0.2, 7.5 * scale, position + Vector3.new(0, 0.1, 0), GRASS, Enum.Material.Grass, parent)
	for k = 1, 5 do
		local angle = (position.X * 3 + position.Z * 5 + k * 1.26) % 6.28
		local distance = (2.2 + (k % 3) * 0.9) * scale
		ball(
			"Flower",
			0.55,
			position + Vector3.new(math.cos(angle) * distance, 0.45, math.sin(angle) * distance),
			FLOWER_COLORS[(math.floor(position.X + position.Z) + k) % #FLOWER_COLORS + 1],
			Enum.Material.SmoothPlastic,
			parent
		)
	end
end

-- Palmeras y árboles frondosos (2 de cada 3 son palmeras; se reparte por la posición, sin azar).
-- `detailed` añade césped y flores al pie (solo para los árboles cercanos a la pista).
local function tree(position: Vector3, scale: number, parent: Instance, detailed: boolean?)
	if detailed then
		grassPatch(position, scale, parent)
	end
	if math.floor(position.X + position.Z) % 3 == 0 then
		bushyTree(position, scale, parent)
	else
		palm(position, scale, parent)
	end
end

local function rock(position: Vector3, scale: number, rng: Random, parent: Instance)
	local base = part(
		"Rock",
		Vector3.new(6 * scale, 3.5 * scale, 5 * scale),
		CFrame.new(position + Vector3.new(0, 1 * scale, 0)) * CFrame.Angles(rng:NextNumber(-0.2, 0.2), rng:NextNumber(0, 6.28), rng:NextNumber(-0.2, 0.2)),
		ROCK,
		Enum.Material.Slate,
		parent
	)
	part("RockMoss", Vector3.new(4.6 * scale, 0.8 * scale, 3.8 * scale), base.CFrame * CFrame.new(0, 1.8 * scale, 0), MOSS, Enum.Material.Grass, parent)
end

local UMBRELLA_COLORS = { CORAL, SUN, TURQUOISE }

-- Sombrilla de playa con toalla.
local function umbrella(position: Vector3, scale: number, rng: Random, parent: Instance)
	local color = UMBRELLA_COLORS[rng:NextInteger(1, #UMBRELLA_COLORS)]
	local height = 7 * scale
	column("Pole", height, 0.3 * scale, position + Vector3.new(0, height / 2, 0), WHITE, Enum.Material.SmoothPlastic, parent)
	column("Canopy", 0.5 * scale, 9 * scale, position + Vector3.new(0, height + 0.1, 0), color, Enum.Material.SmoothPlastic, parent)
	column("CanopyTop", 0.6 * scale, 3 * scale, position + Vector3.new(0, height + 0.5 * scale, 0), WHITE, Enum.Material.SmoothPlastic, parent)
	part("Towel", Vector3.new(3 * scale, 0.12, 6 * scale), CFrame.new(position + Vector3.new(2.5 * scale, 0.1, 0)) * CFrame.Angles(0, rng:NextNumber(0, 6.28), 0), color, Enum.Material.Fabric, parent)
end

BOARD_COLORS = { TURQUOISE, CORAL, SUN, Color3.fromRGB(120, 210, 150) }

-- Tabla de surf clavada en la arena, algo inclinada, mirando hacia `facing`.
local function surfboard(position: Vector3, facing: Vector3, parent: Instance)
	local at = CFrame.lookAt(position, position + facing)
	local color = BOARD_COLORS[math.floor(position.X + position.Z) % #BOARD_COLORS + 1]
	local board = part("Board", Vector3.new(2.2, 7.5, 0.35), at * CFrame.new(0, 3.5, 0) * CFrame.Angles(math.rad(-6), 0, 0), color, Enum.Material.SmoothPlastic, parent)
	part("BoardStripe", Vector3.new(0.5, 7.3, 0.5), board.CFrame, WHITE, Enum.Material.SmoothPlastic, parent)
end

-- Castillo de arena con cuatro torres, torreón y bandera.
local function sandcastle(position: Vector3, facing: Vector3, parent: Instance)
	local at = CFrame.lookAt(position, position + facing)
	part("CastleBase", Vector3.new(7, 2.4, 7), at * CFrame.new(0, 1.2, 0), SAND_LIGHT, Enum.Material.Sand, parent)
	for _, sx in { -1, 1 } do
		for _, sz in { -1, 1 } do
			column("Tower", 4.2, 2, (at * CFrame.new(sx * 3, 4.5, sz * 3)).Position, SAND_LIGHT, Enum.Material.Sand, parent)
		end
	end
	column("Keep", 6, 3, (at * CFrame.new(0, 5.4, 0)).Position, SAND_LIGHT, Enum.Material.Sand, parent)
	column("Flagpole", 3, 0.2, (at * CFrame.new(0, 9.9, 0)).Position, WHITE, Enum.Material.SmoothPlastic, parent)
	part("Flag", Vector3.new(1.8, 1.1, 0.15), at * CFrame.new(1, 10.6, 0), CORAL, Enum.Material.Fabric, parent)
end

-- Arco de salida con texto, sobre la línea de salida.
local function startArch(track, parent: Instance)
	local frame = TrackLayout.frameAt(track.Layout, track.StartDistance)
	local forward = Vector3.new(frame.dx, 0, frame.dz)
	local right = Vector3.new(-frame.dz, 0, frame.dx)
	local half = frame.width / 2 + track.WallThickness + 2
	local center = Vector3.new(frame.x, frame.y, frame.z)
	local aim = CFrame.lookAt(center, center + forward)

	for _, side in { -1, 1 } do
		part("ArchPost", Vector3.new(3, 22, 3), CFrame.new(center + right * side * half + Vector3.new(0, 11, 0)) * (aim - aim.Position), CORAL, Enum.Material.SmoothPlastic, parent)
	end
	local beam = part("ArchBeam", Vector3.new(half * 2 + 3.6, 5, 3.6), aim * CFrame.new(0, 21, 0), Color3.fromRGB(245, 245, 250), Enum.Material.SmoothPlastic, parent)
	for _, face in { Enum.NormalId.Front, Enum.NormalId.Back } do
		local gui = Instance.new("SurfaceGui")
		gui.Face = face
		gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		gui.PixelsPerStud = 40
		local label = Instance.new("TextLabel")
		label.Size = UDim2.fromScale(1, 1)
		label.BackgroundTransparency = 1
		label.Text = "ICE BOAT RACE  ·  SALIDA"
		label.TextScaled = true
		label.Font = Enum.Font.GothamBlack
		label.TextColor3 = Color3.fromRGB(30, 80, 150)
		label.Parent = gui
		gui.Parent = beam
	end
	-- Banderines de colores bajo la viga.
	for k = -4, 4 do
		local flag = part("Flag", Vector3.new(half * 2 / 9 - 0.6, 3, 0.2), aim * CFrame.new(k * half * 2 / 9, 17.5, 0), if k % 2 == 0 then TURQUOISE else SUN, Enum.Material.Fabric, parent)
		flag.Transparency = 0
	end
end

local function lighting()
	local function ensure(class: string, name: string)
		local existing = Lighting:FindFirstChild(name)
		if existing then
			return existing
		end
		local inst = Instance.new(class)
		inst.Name = name
		inst.Parent = Lighting
		return inst
	end

	-- Luz de tarde controlada: conserva contraste y detalle en el hielo, sin reflejos quemados.
	Lighting.ClockTime = light.clock
	Lighting.Brightness = light.brightness
	Lighting.ExposureCompensation = light.exposure
	Lighting.Ambient = light.ambient
	Lighting.OutdoorAmbient = light.outdoorAmbient
	Lighting.EnvironmentDiffuseScale = light.diffuse
	Lighting.EnvironmentSpecularScale = light.specular
	Lighting.GlobalShadows = true
	Lighting.ShadowSoftness = 0.35

	local atmosphere = ensure("Atmosphere", "IceAtmosphere") :: Atmosphere
	atmosphere.Density = light.density
	atmosphere.Offset = 0.15
	atmosphere.Color = light.atmColor
	atmosphere.Decay = light.atmDecay
	atmosphere.Glare = light.glare
	atmosphere.Haze = light.haze

	local color = ensure("ColorCorrectionEffect", "IceColor") :: ColorCorrectionEffect
	color.Saturation = light.saturation
	color.Contrast = light.contrast
	color.TintColor = light.tint

	local bloom = ensure("BloomEffect", "IceBloom") :: BloomEffect
	bloom.Intensity = light.bloomIntensity
	bloom.Size = light.bloomSize
	bloom.Threshold = light.bloomThreshold

	local rays = ensure("SunRaysEffect", "IceRays") :: SunRaysEffect
	rays.Intensity = light.rays
	rays.Spread = 0.6

	-- Nubes de verano: pocas, blancas y esponjosas.
	local clouds = workspace.Terrain:FindFirstChildOfClass("Clouds") or Instance.new("Clouds")
	clouds.Cover = light.cloudCover
	clouds.Density = light.cloudDensity
	clouds.Color = light.cloudColor
	clouds.Parent = workspace.Terrain
end

-- Luces y cielo del tema. Lo llama el servidor (se replica solo).
function Scenery.applyLighting(themeName: string?)
	applyTheme(themeName)
	lighting()
end

-- Devuelve el paisaje sin parentar: lo coloca quien lo llama. `yield` (opcional) se llama tras cada pieza.
function Scenery.build(track, yield: (() -> ())?)
	pause = yield
	local layout = track.Layout
	local samples = layout.samples
	local count = #samples
	local bounds = track.Bounds
	local wall = track.WallThickness
	local rng = Random.new(20261220)

	applyTheme(track.Map and track.Map.theme)
	local root = Instance.new("Folder")
	root.Name = "Scenery"
	local shoulderFolder = folder("Shoulders", root)
	local treeFolder = folder("Trees", root)
	local propFolder = folder("Props", root)
	local lifeFolder = folder("Life", root)
	local groundFolder = folder("Ground", root)

	local shoulders = TrackLayout.shoulderWidths(layout, SHOULDER_MAX, SHOULDER_MARGIN, wall)

	-- 1) Bancos de arena junto a los muros (siguen la altura y la pendiente de la pista).
	for i, a in samples do
		local b = samples[i % count + 1]
		for _, side in { -1, 1 } do
			local width = shoulders[if side < 0 then "left" else "right"][i]
			local nextWidth = shoulders[if side < 0 then "left" else "right"][i % count + 1]
			local w = math.min(width, nextWidth)
			if w > 0 then
				local pa = Vector3.new(a.x, a.y, a.z)
				local pb = Vector3.new(b.x, b.y, b.z)
				local offsetA = a.width / 2 + wall + w / 2
				local offsetB = b.width / 2 + wall + w / 2
				local ea = pa + Vector3.new(-a.dz, 0, a.dx) * side * offsetA + Vector3.new(0, -0.25, 0)
				local eb = pb + Vector3.new(-b.dz, 0, b.dx) * side * offsetB + Vector3.new(0, -0.25, 0)
				local mid = (ea + eb) / 2
				local length = (eb - ea).Magnitude + 1
				part("Shoulder", Vector3.new(w, 3, length), CFrame.lookAt(mid, mid + (eb - ea)) * CFrame.new(0, -1.5, 0), SAND, Enum.Material.Sand, shoulderFolder)
			end
		end
	end

	-- Decoración sobre los bancos.
	local function onShoulder(i: number, side: number, lateral: number, along: number)
		local a = samples[i]
		local offset = a.width / 2 + wall + lateral
		local right = Vector3.new(-a.dz, 0, a.dx)
		local forward = Vector3.new(a.dx, 0, a.dz)
		return Vector3.new(a.x, a.y - 0.25, a.z) + right * side * offset + forward * along, -right * side
	end

	local boards, castles = 0, 0
	for i = 1, count, 3 do
		for _, side in { -1, 1 } do
			local width = shoulders[if side < 0 then "left" else "right"][i]
			if width >= 18 then
				-- Palmeras y árboles: más cerca del muro, juntos en pequeños grupos.
				if rng:NextNumber() < 0.42 then
					local lateral = rng:NextNumber(8, math.max(9, width - 5))
					local position = onShoulder(i, side, lateral, rng:NextNumber(-6, 6))
					tree(position, rng:NextNumber(0.9, 1.5), treeFolder, true)
				end
				local roll = rng:NextNumber()
				if roll < 0.10 then
					rock(onShoulder(i, side, rng:NextNumber(6, width - 4), 0), rng:NextNumber(0.7, 1.6), rng, propFolder)
				elseif roll < 0.17 then
					umbrella(onShoulder(i, side, rng:NextNumber(6, width - 4), 0), rng:NextNumber(0.8, 1.3), rng, propFolder)
				elseif roll < 0.21 and boards < 16 then
					local position, toward = onShoulder(i, side, rng:NextNumber(5, math.min(width - 3, 16)), 0)
					surfboard(position, toward, lifeFolder)
					boards += 1
				elseif roll < 0.235 and castles < 6 then
					local position, toward = onShoulder(i, side, rng:NextNumber(6, math.min(width - 3, 18)), 0)
					sandcastle(position, toward, lifeFolder)
					castles += 1
				end
			end
		end
	end

	-- Tablas de surf y un castillo de arena cerca de la salida (se ven desde la parrilla).
	local startIndex = math.floor(track.StartDistance / TrackLayout.Step) + 1
	for k, offset in { -40, -10, 25 } do
		for _, side in { -1, 1 } do
			if shoulders[if side < 0 then "left" else "right"][startIndex + k] ~= nil then
				local position, toward = onShoulder(startIndex, side, 9 + k * 3, offset)
				surfboard(position, toward, lifeFolder)
			end
		end
	end
	do
		local position, toward = onShoulder(startIndex, 1, 14, -25)
		sandcastle(position, toward, lifeFolder)
	end

	-- 2) Suelo lejano, lagunas y bosque abajo.
	local groundY = bounds.groundY
	local centerX, centerZ = (bounds.minX + bounds.maxX) / 2, (bounds.minZ + bounds.maxZ) / 2
	local spanX, spanZ = bounds.maxX - bounds.minX, bounds.maxZ - bounds.minZ

	local lakes = {}
	for _ = 1, 7 do
		local diameter = rng:NextNumber(220, 420)
		local x = centerX + rng:NextNumber(-0.5, 0.5) * spanX
		local z = centerZ + rng:NextNumber(-0.5, 0.5) * spanZ
		table.insert(lakes, { x = x, z = z, r = diameter / 2 })
		local rim = part("LakeShore", Vector3.new(1, diameter + 30, diameter + 30), CFrame.new(x, groundY + 0.15, z) * CFrame.Angles(0, 0, math.rad(90)), SAND, Enum.Material.Sand, groundFolder)
		rim.Shape = Enum.PartType.Cylinder
		local water = part("Lake", Vector3.new(1, diameter, diameter), CFrame.new(x, groundY + 0.45, z) * CFrame.Angles(0, 0, math.rad(90)), TURQUOISE, Enum.Material.Glass, groundFolder)
		water.Shape = Enum.PartType.Cylinder
		water.Transparency = 0.2
		water.Reflectance = 0.25
	end
	local function inLake(x: number, z: number, margin: number)
		for _, lake in lakes do
			if (x - lake.x) ^ 2 + (z - lake.z) ^ 2 < (lake.r + margin) ^ 2 then
				return true
			end
		end
		return false
	end

	for _ = 1, 130 do
		local x = centerX + rng:NextNumber(-0.5, 0.5) * (spanX + 900)
		local z = centerZ + rng:NextNumber(-0.5, 0.5) * (spanZ + 900)
		if not inLake(x, z, 25) then
			tree(Vector3.new(x, groundY, z), rng:NextNumber(2.2, 3.6), treeFolder)
		end
	end
	for _ = 1, 25 do
		local x = centerX + rng:NextNumber(-0.5, 0.5) * (spanX + 700)
		local z = centerZ + rng:NextNumber(-0.5, 0.5) * (spanZ + 700)
		if not inLake(x, z, 20) then
			rock(Vector3.new(x, groundY, z), rng:NextNumber(3, 6), rng, propFolder)
		end
	end

	-- 3) Pilares de piedra bajo la pista, donde queda alta sobre el suelo.
	for i = 1, count, PILLAR_EVERY do
		local a = samples[i]
		local top = a.y - track.FloorThickness
		local height = top - groundY
		if height > 8 then
			local pillar = column("Pillar", height, 9, Vector3.new(a.x, groundY + height / 2, a.z), WARM_STONE, Enum.Material.Sandstone, groundFolder)
			pillar.CastShadow = true
			column("PillarCap", 3, 14, Vector3.new(a.x, top - 1.5, a.z), SAND_LIGHT, Enum.Material.Sandstone, groundFolder)
		end
	end

	-- 4) Colinas verdes al fondo (esferas medio enterradas) y suelo muy ancho.
	local radius = math.max(spanX, spanZ) / 2 + 750
	for k = 1, 28 do
		local angle = k / 28 * math.pi * 2 + rng:NextNumber(-0.1, 0.1)
		local diameter = rng:NextNumber(420, 900)
		local distance = radius + rng:NextNumber(0, 400)
		local height = rng:NextNumber(0.25, 0.45) * diameter
		local hill = ball("Hill", diameter, Vector3.new(centerX + math.cos(angle) * distance, groundY + height - diameter / 2, centerZ + math.sin(angle) * distance), GRASS, Enum.Material.Grass, groundFolder)
		if k % 3 == 0 then
			-- Cumbre rocosa asomando.
			local peak = part("Peak", Vector3.new(diameter * 0.45, diameter * 0.35, diameter * 0.45), hill.CFrame * CFrame.new(0, diameter * 0.18, 0) * CFrame.Angles(0, rng:NextNumber(0, 6.28), 0), Color3.fromRGB(196, 166, 124), Enum.Material.Sandstone, groundFolder)
			peak.Shape = Enum.PartType.Ball
		end
	end

	startArch(track, propFolder)
	pause = nil
	return root
end

return Scenery
