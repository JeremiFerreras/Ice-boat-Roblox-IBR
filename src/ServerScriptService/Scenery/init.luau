-- Entorno del circuito: bancos de nieve junto a los muros con pinos, rocas, cristales de hielo,
-- pingüinos y muñecos de nieve; pilares de hielo bajo la pista; lagos y bosque abajo; colinas al
-- fondo; arco de salida; y luz con atmósfera. Todo con materiales de Roblox (sin assets externos).
-- La colocación usa un generador con semilla fija: el paisaje es igual en cada partida.
local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local TrackLayout = require(ReplicatedStorage.Shared.TrackLayout)

local Scenery = {}

local SHOULDER_MAX = 90
local SHOULDER_MARGIN = 12
local PILLAR_EVERY = 12 -- muestras entre pilares (12 x 5 = 60 studs)

local SNOW = Color3.fromRGB(245, 248, 252)
local PINE = Color3.fromRGB(34, 92, 62)
local PINE_DARK = Color3.fromRGB(24, 70, 50)
local TRUNK = Color3.fromRGB(96, 66, 42)
local ROCK = Color3.fromRGB(110, 116, 128)
local ICE_BLUE = Color3.fromRGB(170, 225, 250)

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

-- Pino por pisos con nieve en cada piso.
local function pine(position: Vector3, scale: number, parent: Instance)
	local trunkHeight = 5 * scale
	column("Trunk", trunkHeight, 1.5 * scale, position + Vector3.new(0, trunkHeight / 2, 0), TRUNK, Enum.Material.Wood, parent)
	for tier = 0, 2 do
		local diameter = (12 - tier * 3.4) * scale
		local height = 3 * scale
		local y = position.Y + trunkHeight + tier * 2.5 * scale + height / 2
		column("Needles", height, diameter, Vector3.new(position.X, y, position.Z), if tier % 2 == 0 then PINE else PINE_DARK, Enum.Material.Grass, parent)
		column("Snow", 0.5 * scale, diameter * 0.82, Vector3.new(position.X, y + height / 2 + 0.1 * scale, position.Z), SNOW, Enum.Material.Snow, parent)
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
	part("RockSnow", Vector3.new(4.6 * scale, 0.8 * scale, 3.8 * scale), base.CFrame * CFrame.new(0, 1.8 * scale, 0), SNOW, Enum.Material.Snow, parent)
end

local function crystals(position: Vector3, scale: number, rng: Random, parent: Instance, glowing: boolean)
	for _ = 1, rng:NextInteger(3, 5) do
		local height = rng:NextNumber(4, 9) * scale
		local c = part(
			"Crystal",
			Vector3.new(1.2 * scale, height, 1.2 * scale),
			CFrame.new(position + Vector3.new(rng:NextNumber(-2, 2), height / 2 - 0.5, rng:NextNumber(-2, 2)))
				* CFrame.Angles(rng:NextNumber(-0.3, 0.3), rng:NextNumber(0, 6.28), rng:NextNumber(-0.3, 0.3)),
			if glowing then Color3.fromRGB(120, 235, 255) else ICE_BLUE,
			if glowing then Enum.Material.Neon else Enum.Material.Glass,
			parent
		)
		c.Transparency = if glowing then 0.1 else 0.2
		c.Reflectance = 0.2
	end
end

-- Pingüino orientado hacia `facing` (vector horizontal).
local function penguin(position: Vector3, facing: Vector3, parent: Instance)
	local at = CFrame.lookAt(position, position + facing)
	local black, white, orange = Color3.fromRGB(25, 27, 32), Color3.fromRGB(245, 245, 245), Color3.fromRGB(255, 150, 40)
	local body = part("Body", Vector3.new(2.6, 3.6, 2.2), at * CFrame.new(0, 1.9, 0), black, Enum.Material.SmoothPlastic, parent)
	body.Shape = Enum.PartType.Ball
	local belly = part("Belly", Vector3.new(1.9, 2.8, 1.1), at * CFrame.new(0, 1.8, -0.7), white, Enum.Material.SmoothPlastic, parent)
	belly.Shape = Enum.PartType.Ball
	local head = ball("Head", 1.7, (at * CFrame.new(0, 3.9, -0.1)).Position, black, Enum.Material.SmoothPlastic, parent)
	head.Name = "Head"
	part("Beak", Vector3.new(0.5, 0.3, 0.8), at * CFrame.new(0, 3.85, -1), orange, Enum.Material.SmoothPlastic, parent)
	for _, side in { -1, 1 } do
		part("Flipper", Vector3.new(0.3, 2, 0.9), at * CFrame.new(side * 1.45, 2, 0) * CFrame.Angles(0, 0, math.rad(side * 15)), black, Enum.Material.SmoothPlastic, parent)
		part("Foot", Vector3.new(0.9, 0.25, 1.3), at * CFrame.new(side * 0.6, 0.15, -0.5), orange, Enum.Material.SmoothPlastic, parent)
	end
end

local function snowman(position: Vector3, facing: Vector3, parent: Instance)
	local at = CFrame.lookAt(position, position + facing)
	ball("SnowBottom", 4.4, position + Vector3.new(0, 2.1, 0), SNOW, Enum.Material.Snow, parent)
	ball("SnowMiddle", 3.2, position + Vector3.new(0, 5.2, 0), SNOW, Enum.Material.Snow, parent)
	ball("SnowHead", 2.3, position + Vector3.new(0, 7.5, 0), SNOW, Enum.Material.Snow, parent)
	part("Carrot", Vector3.new(0.35, 0.35, 1.4), at * CFrame.new(0, 7.5, -1.5), Color3.fromRGB(255, 130, 30), Enum.Material.SmoothPlastic, parent)
	for _, side in { -1, 1 } do
		ball("Eye", 0.32, (at * CFrame.new(side * 0.5, 7.9, -1.05)).Position, Color3.fromRGB(20, 20, 20), Enum.Material.SmoothPlastic, parent)
	end
	part("Hat", Vector3.new(2.0, 0.25, 2.0), at * CFrame.new(0, 8.55, 0), Color3.fromRGB(35, 35, 45), Enum.Material.SmoothPlastic, parent)
	part("HatTop", Vector3.new(1.3, 1.1, 1.3), at * CFrame.new(0, 9.2, 0), Color3.fromRGB(35, 35, 45), Enum.Material.SmoothPlastic, parent)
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
		part("ArchPost", Vector3.new(3, 22, 3), CFrame.new(center + right * side * half + Vector3.new(0, 11, 0)) * (aim - aim.Position), Color3.fromRGB(215, 60, 60), Enum.Material.SmoothPlastic, parent)
	end
	local beam = part("ArchBeam", Vector3.new(half * 2 + 3, 5, 3), aim * CFrame.new(0, 21, 0), Color3.fromRGB(245, 245, 250), Enum.Material.SmoothPlastic, parent)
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
	-- Banderines rojos y blancos bajo la viga.
	for k = -4, 4 do
		local flag = part("Flag", Vector3.new(half * 2 / 9 - 0.6, 3, 0.2), aim * CFrame.new(k * half * 2 / 9, 17.5, 0), if k % 2 == 0 then Color3.fromRGB(215, 60, 60) else Color3.fromRGB(250, 250, 250), Enum.Material.Fabric, parent)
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

	Lighting.ClockTime = 15.2
	Lighting.Brightness = 2.6
	Lighting.OutdoorAmbient = Color3.fromRGB(120, 135, 160)
	Lighting.EnvironmentDiffuseScale = 0.6
	Lighting.EnvironmentSpecularScale = 0.6

	local atmosphere = ensure("Atmosphere", "IceAtmosphere") :: Atmosphere
	atmosphere.Density = 0.28
	atmosphere.Offset = 0.25
	atmosphere.Color = Color3.fromRGB(199, 220, 240)
	atmosphere.Decay = Color3.fromRGB(110, 140, 185)
	atmosphere.Glare = 0.1
	atmosphere.Haze = 1.4

	local color = ensure("ColorCorrectionEffect", "IceColor") :: ColorCorrectionEffect
	color.Saturation = 0.12
	color.Contrast = 0.08
	color.TintColor = Color3.fromRGB(236, 245, 255)

	local bloom = ensure("BloomEffect", "IceBloom") :: BloomEffect
	bloom.Intensity = 0.35
	bloom.Size = 24
	bloom.Threshold = 1.6

	local rays = ensure("SunRaysEffect", "IceRays") :: SunRaysEffect
	rays.Intensity = 0.06
	rays.Spread = 0.6
end

function Scenery.build(track)
	local layout = track.Layout
	local samples = layout.samples
	local count = #samples
	local bounds = track.Bounds
	local wall = track.WallThickness
	local rng = Random.new(20261220)

	lighting()

	local root = folder("Scenery", workspace)
	local shoulderFolder = folder("Shoulders", root)
	local treeFolder = folder("Trees", root)
	local propFolder = folder("Props", root)
	local lifeFolder = folder("Life", root)
	local groundFolder = folder("Ground", root)

	local shoulders = TrackLayout.shoulderWidths(layout, SHOULDER_MAX, SHOULDER_MARGIN, wall)

	-- 1) Bancos de nieve junto a los muros (siguen la altura y la pendiente de la pista).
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
				local slab = part("Shoulder", Vector3.new(w, 3, length), CFrame.lookAt(mid, mid + (eb - ea)) * CFrame.new(0, -1.5, 0), SNOW, Enum.Material.Snow, shoulderFolder)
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

	local penguins, snowmen = 0, 0
	for i = 1, count, 3 do
		for _, side in { -1, 1 } do
			local width = shoulders[if side < 0 then "left" else "right"][i]
			if width >= 18 then
				-- Pinos: más cerca del muro, juntos en pequeños grupos.
				if rng:NextNumber() < 0.42 then
					local lateral = rng:NextNumber(8, math.max(9, width - 5))
					local position = onShoulder(i, side, lateral, rng:NextNumber(-6, 6))
					pine(position, rng:NextNumber(0.9, 1.5), treeFolder)
				end
				local roll = rng:NextNumber()
				if roll < 0.10 then
					rock(onShoulder(i, side, rng:NextNumber(6, width - 4), 0), rng:NextNumber(0.7, 1.6), rng, propFolder)
				elseif roll < 0.17 then
					crystals(onShoulder(i, side, rng:NextNumber(6, width - 4), 0), rng:NextNumber(0.8, 1.4), rng, propFolder, rng:NextNumber() < 0.25)
				elseif roll < 0.21 and penguins < 16 then
					local position, toward = onShoulder(i, side, rng:NextNumber(5, math.min(width - 3, 16)), 0)
					penguin(position, toward, lifeFolder)
					penguins += 1
				elseif roll < 0.235 and snowmen < 6 then
					local position, toward = onShoulder(i, side, rng:NextNumber(6, math.min(width - 3, 18)), 0)
					snowman(position, toward, lifeFolder)
					snowmen += 1
				end
			end
		end
	end

	-- Pingüinos y muñeco de nieve cerca de la salida (se ven desde la parrilla).
	local startIndex = math.floor(track.StartDistance / TrackLayout.Step) + 1
	for k, offset in { -40, -10, 25 } do
		for _, side in { -1, 1 } do
			if shoulders[if side < 0 then "left" else "right"][startIndex + k] ~= nil then
				local position, toward = onShoulder(startIndex, side, 9 + k * 3, offset)
				penguin(position, toward, lifeFolder)
			end
		end
	end
	do
		local position, toward = onShoulder(startIndex, 1, 14, -25)
		snowman(position, toward, lifeFolder)
	end

	-- 2) Suelo lejano, lagos y bosque abajo.
	local groundY = bounds.groundY
	local centerX, centerZ = (bounds.minX + bounds.maxX) / 2, (bounds.minZ + bounds.maxZ) / 2
	local spanX, spanZ = bounds.maxX - bounds.minX, bounds.maxZ - bounds.minZ

	local lakes = {}
	for _ = 1, 7 do
		local diameter = rng:NextNumber(220, 420)
		local x = centerX + rng:NextNumber(-0.5, 0.5) * spanX
		local z = centerZ + rng:NextNumber(-0.5, 0.5) * spanZ
		table.insert(lakes, { x = x, z = z, r = diameter / 2 })
		local rim = part("LakeShore", Vector3.new(1, diameter + 30, diameter + 30), CFrame.new(x, groundY + 0.15, z) * CFrame.Angles(0, 0, math.rad(90)), SNOW, Enum.Material.Snow, groundFolder)
		rim.Shape = Enum.PartType.Cylinder
		local water = part("Lake", Vector3.new(1, diameter, diameter), CFrame.new(x, groundY + 0.45, z) * CFrame.Angles(0, 0, math.rad(90)), Color3.fromRGB(55, 140, 205), Enum.Material.Glass, groundFolder)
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
			pine(Vector3.new(x, groundY, z), rng:NextNumber(2.2, 3.6), treeFolder)
		end
	end
	for _ = 1, 25 do
		local x = centerX + rng:NextNumber(-0.5, 0.5) * (spanX + 700)
		local z = centerZ + rng:NextNumber(-0.5, 0.5) * (spanZ + 700)
		if not inLake(x, z, 20) then
			rock(Vector3.new(x, groundY, z), rng:NextNumber(3, 6), rng, propFolder)
		end
	end

	-- 3) Pilares de hielo bajo la pista, donde queda alta sobre el suelo.
	for i = 1, count, PILLAR_EVERY do
		local a = samples[i]
		local top = a.y - track.FloorThickness
		local height = top - groundY
		if height > 8 then
			local pillar = column("Pillar", height, 9, Vector3.new(a.x, groundY + height / 2, a.z), Color3.fromRGB(190, 225, 245), Enum.Material.Glacier, groundFolder)
			pillar.CastShadow = true
			column("PillarCap", 3, 14, Vector3.new(a.x, top - 1.5, a.z), Color3.fromRGB(215, 235, 250), Enum.Material.Glacier, groundFolder)
		end
	end

	-- 4) Colinas nevadas al fondo (esferas medio enterradas) y suelo muy ancho.
	local radius = math.max(spanX, spanZ) / 2 + 750
	for k = 1, 28 do
		local angle = k / 28 * math.pi * 2 + rng:NextNumber(-0.1, 0.1)
		local diameter = rng:NextNumber(420, 900)
		local distance = radius + rng:NextNumber(0, 400)
		local height = rng:NextNumber(0.25, 0.45) * diameter
		local hill = ball("Hill", diameter, Vector3.new(centerX + math.cos(angle) * distance, groundY + height - diameter / 2, centerZ + math.sin(angle) * distance), SNOW, Enum.Material.Snow, groundFolder)
		if k % 3 == 0 then
			-- Cumbre rocosa asomando.
			local peak = part("Peak", Vector3.new(diameter * 0.45, diameter * 0.35, diameter * 0.45), hill.CFrame * CFrame.new(0, diameter * 0.18, 0) * CFrame.Angles(0, rng:NextNumber(0, 6.28), 0), Color3.fromRGB(170, 195, 220), Enum.Material.Glacier, groundFolder)
			peak.Shape = Enum.PartType.Ball
		end
	end

	startArch(track, propFolder)
	return root
end

return Scenery
