-- Interfaz de la carrera: aviso central (cuenta atrás, 3-2-1, margen final), puesto "1º / 8",
-- minimapa 2D arriba a la derecha y podio al terminar. El estado lo publica RaceServer en atributos.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local StarterGui = game:GetService("StarterGui")
local UserInputService = game:GetService("UserInputService")
local HttpService = game:GetService("HttpService")

local Config = require(ReplicatedStorage.Shared.Config)
local Maps = require(ReplicatedStorage.Shared.Maps)
local TrackLayout = require(ReplicatedStorage.Shared.TrackLayout)
local RaceLogic = require(ReplicatedStorage.Shared.RaceLogic)

local player = Players.LocalPlayer
local L = Config.Lobby

-- La lista de jugadores de Roblox ocupa la esquina del minimapa.
task.spawn(function()
	for _ = 1, 10 do
		if pcall(function()
			StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.PlayerList, false)
		end) then
			return
		end
		task.wait(0.5)
	end
end)

local gui = Instance.new("ScreenGui")
gui.Name = "RaceHud"
gui.ResetOnSpawn = false
gui.DisplayOrder = 5
gui.Parent = player:WaitForChild("PlayerGui")

-- Más pequeño en el móvil: deja libres los controles táctiles de abajo.
local function isSmall(): boolean
	local viewport = gui.AbsoluteSize
	return (UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled) or viewport.X < 700
end
local small = isSmall()
local MAP_SIZE = if small then 128 else 210
local MARGIN = if small then 8 else 12

local function corner(parent: GuiObject, radius: number?)
	local c = Instance.new("UICorner")
	c.CornerRadius = if radius then UDim.new(0, radius) else UDim.new(1, 0)
	c.Parent = parent
	return c
end

local function label(parent: Instance, name: string, size: number, font: Enum.Font?): TextLabel
	local t = Instance.new("TextLabel")
	t.Name = name
	t.BackgroundTransparency = 1
	t.TextColor3 = Color3.new(1, 1, 1)
	t.Font = font or Enum.Font.GothamBold
	t.TextSize = size
	t.TextStrokeTransparency = 0.6
	t.Parent = parent
	return t
end

-- Minimapa ----------------------------------------------------------------------------------------
local mini = Instance.new("Frame")
mini.Name = "Minimap"
mini.AnchorPoint = Vector2.new(1, 0)
mini.Position = UDim2.new(1, -MARGIN, 0, MARGIN)
mini.Size = UDim2.fromOffset(MAP_SIZE, MAP_SIZE)
mini.BackgroundColor3 = Color3.fromRGB(16, 30, 44)
mini.BackgroundTransparency = 0.25
mini.ClipsDescendants = true
mini.Parent = gui
corner(mini, 12)
local miniStroke = Instance.new("UIStroke")
miniStroke.Color = Color3.fromRGB(255, 255, 255)
miniStroke.Transparency = 0.7
miniStroke.Thickness = 1.5
miniStroke.Parent = mini

local trackLayer = Instance.new("Frame")
trackLayer.Name = "Track"
trackLayer.BackgroundTransparency = 1
trackLayer.Size = UDim2.fromScale(1, 1)
trackLayer.Parent = mini

local dotLayer = Instance.new("Frame")
dotLayer.Name = "Dots"
dotLayer.BackgroundTransparency = 1
dotLayer.Size = UDim2.fromScale(1, 1)
dotLayer.ZIndex = 5
dotLayer.Parent = mini

local TRACK_COLOR = Color3.fromRGB(150, 220, 235)

-- Mapa que se dibuja: "race" (mapa de carrera) o "lobby" (óvalo). Se guarda cómo pasar de mundo a píxel.
local view = { mode = "", mapId = "", scale = 1, minX = 0, minZ = 0, padX = 0, padY = 0, ox = 0, oz = 0 }

local function drawMap(mode: string)
	trackLayer:ClearAllChildren()
	local layout, ox, oz, startDistance
	if mode == "lobby" then
		layout, ox, oz, startDistance = Maps.layout(Maps.Lobby, TrackLayout), L.OffsetX, L.OffsetZ, Maps.Lobby.startDistance
	else
		local map = Maps.byId(ReplicatedStorage:GetAttribute("CurrentMap"))
		layout, ox, oz, startDistance = Maps.layout(map, TrackLayout), 0, 0, map.startDistance
	end

	local minX, maxX, minZ, maxZ = math.huge, -math.huge, math.huge, -math.huge
	for _, sample in layout.samples do
		minX, maxX = math.min(minX, sample.x), math.max(maxX, sample.x)
		minZ, maxZ = math.min(minZ, sample.z), math.max(maxZ, sample.z)
	end
	local pad = 14
	local range = math.max(maxX - minX, maxZ - minZ, 1)
	local scale = (MAP_SIZE - 2 * pad) / range
	view.mode = mode
	view.mapId = ReplicatedStorage:GetAttribute("CurrentMap") or ""
	view.scale, view.minX, view.minZ = scale, minX, minZ
	view.padX = pad + ((MAP_SIZE - 2 * pad) - (maxX - minX) * scale) / 2
	view.padY = pad + ((MAP_SIZE - 2 * pad) - (maxZ - minZ) * scale) / 2
	view.ox, view.oz = ox, oz

	local function toPixel(x: number, z: number): Vector2
		return Vector2.new(view.padX + (x - minX) * scale, view.padY + (z - minZ) * scale)
	end

	local thickness = if small then 4 else 6
	local samples = layout.samples
	local count = #samples
	local stride = math.max(1, math.ceil(1 / scale / TrackLayout.Step))
	local i = 1
	while i <= count do
		local a = samples[i]
		local b = samples[(i - 1 + stride) % count + 1]
		local pa, pb = toPixel(a.x, a.z), toPixel(b.x, b.z)
		local mid = (pa + pb) / 2
		local seg = Instance.new("Frame")
		seg.AnchorPoint = Vector2.new(0.5, 0.5)
		seg.Position = UDim2.fromOffset(mid.X, mid.Y)
		seg.Size = UDim2.fromOffset((pb - pa).Magnitude + thickness * 0.6, thickness)
		seg.Rotation = math.deg(math.atan2(pb.Y - pa.Y, pb.X - pa.X))
		seg.BackgroundColor3 = TRACK_COLOR
		seg.BorderSizePixel = 0
		seg.Parent = trackLayer
		corner(seg)
		i += stride
	end

	-- Línea de salida: barra blanca atravesada al trazado.
	local frame = TrackLayout.frameAt(layout, startDistance)
	local at = toPixel(frame.x, frame.z)
	local bar = Instance.new("Frame")
	bar.AnchorPoint = Vector2.new(0.5, 0.5)
	bar.Position = UDim2.fromOffset(at.X, at.Y)
	bar.Size = UDim2.fromOffset(thickness + 6, 3)
	bar.Rotation = math.deg(math.atan2(frame.dz, frame.dx)) + 90
	bar.BackgroundColor3 = Color3.new(1, 1, 1)
	bar.BorderSizePixel = 0
	bar.ZIndex = 2
	bar.Parent = trackLayer
end

-- Marcadores: el propio grande, con halo y flecha de rumbo; los demás, puntos pequeños de su color.
local markers: { [Player]: Frame } = {}

local function colorOf(p: Player): Color3
	return Color3.fromHSV((p.UserId * 0.6180339) % 1, 0.65, 1)
end

local function makeMarker(p: Player): Frame
	local mine = p == player
	local holder = Instance.new("Frame")
	holder.Name = p.Name
	holder.AnchorPoint = Vector2.new(0.5, 0.5)
	holder.BackgroundTransparency = 1
	holder.Size = if mine then UDim2.fromOffset(36, 36) else UDim2.fromOffset(9, 9)
	holder.ZIndex = if mine then 8 else 5
	holder.Parent = dotLayer

	local dot = Instance.new("Frame")
	dot.Name = "Dot"
	dot.AnchorPoint = Vector2.new(0.5, 0.5)
	dot.Position = UDim2.fromScale(0.5, 0.5)
	dot.BackgroundColor3 = if mine then Color3.fromRGB(255, 208, 64) else colorOf(p)
	dot.Size = if mine then UDim2.fromOffset(14, 14) else UDim2.fromScale(1, 1)
	dot.BorderSizePixel = 0
	dot.ZIndex = holder.ZIndex
	dot.Parent = holder
	corner(dot)
	local stroke = Instance.new("UIStroke")
	stroke.Color = if mine then Color3.new(1, 1, 1) else Color3.fromRGB(20, 30, 40)
	stroke.Thickness = if mine then 3 else 1
	stroke.Parent = dot

	if mine then
		local arrow = label(holder, "Arrow", 14)
		arrow.Text = "▲"
		arrow.TextColor3 = Color3.fromRGB(255, 208, 64)
		arrow.AnchorPoint = Vector2.new(0.5, 0)
		arrow.Position = UDim2.fromScale(0.5, 0)
		arrow.Size = UDim2.fromOffset(16, 14)
		arrow.ZIndex = 9
	end
	return holder
end

local function hullOf(p: Player): BasePart?
	local boats = workspace:FindFirstChild("Boats")
	local model = boats and boats:FindFirstChild("Boat_" .. p.UserId)
	return model and model.PrimaryPart
end

local function raceActive(): boolean
	local state = ReplicatedStorage:GetAttribute("RaceState")
	return state == "Launch" or state == "Racing" or state == "Ending"
end

local acc = 0
RunService.Heartbeat:Connect(function(dt)
	acc += dt
	if acc < 1 / 20 then
		return
	end
	acc = 0

	local mode = if raceActive() then "race" else "lobby"
	if mode ~= view.mode or (mode == "race" and view.mapId ~= (ReplicatedStorage:GetAttribute("CurrentMap") or "")) then
		drawMap(mode)
	end

	for _, p in Players:GetPlayers() do
		local hull = hullOf(p)
		local inRegion = hull ~= nil and ((hull.Position.X > L.BoundaryX) == (mode == "lobby"))
		local marker = markers[p]
		if inRegion then
			if not marker then
				marker = makeMarker(p)
				markers[p] = marker
			end
			local pos = hull.Position
			marker.Position = UDim2.fromOffset(
				view.padX + (pos.X - view.ox - view.minX) * view.scale,
				view.padY + (pos.Z - view.oz - view.minZ) * view.scale
			)
			if p == player then
				local look = hull.CFrame.LookVector
				marker.Rotation = math.deg(math.atan2(look.X, -look.Z))
			end
			marker.Visible = true
		elseif marker then
			marker.Visible = false
		end
	end
end)
Players.PlayerRemoving:Connect(function(p)
	local marker = markers[p]
	if marker then
		marker:Destroy()
		markers[p] = nil
	end
end)

-- Puesto ("1º / 8") bajo el minimapa, solo mientras se corre ---------------------------------------------
local place = label(gui, "Place", if small then 30 else 40)
place.AnchorPoint = Vector2.new(1, 0)
place.Position = UDim2.new(1, -MARGIN - 4, 0, MARGIN + MAP_SIZE + 4)
place.Size = UDim2.fromOffset(MAP_SIZE, if small then 36 else 48)
place.TextXAlignment = Enum.TextXAlignment.Right
place.TextStrokeTransparency = 0.3
place.Visible = false

local function refreshPlace()
	local placing = player:GetAttribute("Racing") and raceActive()
	place.Visible = placing == true
	if not placing then
		return
	end
	local n = player:GetAttribute("Place") or 1
	local total = math.max(ReplicatedStorage:GetAttribute("RaceRacers") or 1, n)
	place.Text = string.format("%dº / %d", n, total)
	place.TextColor3 = if player:GetAttribute("Finished") then Color3.fromRGB(255, 208, 64) else Color3.new(1, 1, 1)
end
player:GetAttributeChangedSignal("Racing"):Connect(refreshPlace)
player:GetAttributeChangedSignal("Place"):Connect(refreshPlace)
player:GetAttributeChangedSignal("Finished"):Connect(refreshPlace)
ReplicatedStorage:GetAttributeChangedSignal("RaceRacers"):Connect(refreshPlace)
ReplicatedStorage:GetAttributeChangedSignal("RaceState"):Connect(refreshPlace)

-- Aviso central ------------------------------------------------------------------------------------------
local banner = Instance.new("Frame")
banner.Name = "Banner"
banner.AnchorPoint = Vector2.new(0.5, 0)
banner.Position = UDim2.new(0.5, 0, 0, MARGIN)
banner.Size = UDim2.fromOffset(if small then 260 else 360, if small then 64 else 84)
banner.BackgroundColor3 = Color3.fromRGB(16, 30, 44)
banner.BackgroundTransparency = 0.3
banner.Visible = false
banner.Parent = gui
corner(banner, 12)
local bigText = label(banner, "Big", if small then 28 else 38)
bigText.Size = UDim2.new(1, -16, 0.62, 0)
bigText.Position = UDim2.fromOffset(8, 0)
bigText.TextTruncate = Enum.TextTruncate.AtEnd
local subText = label(banner, "Sub", if small then 12 else 15, Enum.Font.GothamMedium)
subText.Position = UDim2.fromScale(0, 0.62)
subText.Size = UDim2.new(1, 0, 0.34, 0)
subText.TextColor3 = Color3.fromRGB(200, 225, 235)

local function lapsText(): string
	local map = Maps.byId(ReplicatedStorage:GetAttribute("CurrentMap"))
	local laps = ReplicatedStorage:GetAttribute("RaceLaps")
	if not laps or ReplicatedStorage:GetAttribute("RaceState") == "Countdown" then
		laps = RaceLogic.lapsFor(Maps.layout(map, TrackLayout).length, Config.Race, map.laps)
	end
	return string.format("%s · %d %s", map.name, laps, if laps == 1 then "vuelta" else "vueltas")
end

local function clock(seconds: number): string
	seconds = math.max(0, math.ceil(seconds))
	return string.format("%d:%02d", seconds // 60, seconds % 60)
end

local goShownAt = -10
local lastState = ""
local winnerShownAt = -10
local lastWinner = ""

local function refreshBanner()
	local state = ReplicatedStorage:GetAttribute("RaceState") or "Waiting"
	local endsAt = ReplicatedStorage:GetAttribute("RaceEndsAt") or 0
	local left = endsAt - workspace:GetServerTimeNow()
	local now = os.clock()
	local racing = player:GetAttribute("Racing") == true

	if state ~= lastState then
		if lastState == "Launch" and state == "Racing" then
			goShownAt = now
		end
		lastState = state
	end
	local winner = ReplicatedStorage:GetAttribute("RaceWinner") or ""
	if winner ~= lastWinner then
		lastWinner = winner
		if winner ~= "" then
			winnerShownAt = now
		end
	end

	local big, sub
	if state == "Countdown" then
		big, sub = "Empieza en " .. math.max(0, math.ceil(left)), lapsText()
	elseif state == "Launch" then
		if racing then
			big, sub = tostring(math.max(1, math.ceil(left))), lapsText()
		else
			big, sub = "Carrera en curso", "Esperarás en el lobby a la siguiente"
		end
	elseif state == "Racing" or state == "Ending" then
		if now - goShownAt < 1.5 and racing then
			big, sub = "¡YA!", lapsText()
		elseif now - winnerShownAt < 5 and winner ~= "" then
			big, sub = "🏁 " .. winner, "ha cruzado la meta"
		elseif state == "Ending" then
			big, sub = "Quedan " .. clock(left), if racing then "para llegar a la meta" else "Carrera en curso"
		elseif not racing then
			big, sub = "Carrera en curso", "Mírala en el minimapa; entras en la siguiente"
		end
	elseif state == "Waiting" then
		big, sub = "Lobby", "Esperando jugadores"
	end

	banner.Visible = big ~= nil
	if big then
		bigText.Text = big
		subText.Text = sub or ""
	end
end
RunService.Heartbeat:Connect(refreshBanner)

-- Podio -----------------------------------------------------------------------------------------------------
local podium = Instance.new("Frame")
podium.Name = "Podium"
podium.AnchorPoint = Vector2.new(0.5, 0)
podium.Position = UDim2.new(0.5, 0, 0, if small then 84 else 112)
podium.Size = UDim2.fromOffset(if small then 260 else 340, 0)
podium.AutomaticSize = Enum.AutomaticSize.Y
podium.BackgroundColor3 = Color3.fromRGB(16, 30, 44)
podium.BackgroundTransparency = 0.15
podium.Visible = false
podium.Parent = gui
corner(podium, 14)
local podiumLayout = Instance.new("UIListLayout")
podiumLayout.Padding = UDim.new(0, 4)
podiumLayout.SortOrder = Enum.SortOrder.LayoutOrder
podiumLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
podiumLayout.Parent = podium
local podiumPadding = Instance.new("UIPadding")
podiumPadding.PaddingTop = UDim.new(0, 10)
podiumPadding.PaddingBottom = UDim.new(0, 10)
podiumPadding.Parent = podium

local MEDALS = { "🥇", "🥈", "🥉" }
local shownResults = 0

local function showResults(json: string)
	local ok, data = pcall(function()
		return HttpService:JSONDecode(json)
	end)
	if not ok or type(data) ~= "table" or not data.list or #data.list == 0 then
		return
	end
	if data.id == shownResults then
		return
	end
	shownResults = data.id
	for _, child in podium:GetChildren() do
		if child:IsA("TextLabel") then
			child:Destroy()
		end
	end

	local order = 0
	local function row(text: string, size: number, color: Color3?)
		order += 1
		local t = label(podium, "Row" .. order, size)
		t.LayoutOrder = order
		t.Size = UDim2.new(1, -20, 0, size + 8)
		t.Text = text
		t.TextXAlignment = Enum.TextXAlignment.Left
		t.TextTruncate = Enum.TextTruncate.AtEnd
		if color then
			t.TextColor3 = color
		end
	end

	row("Resultados", if small then 18 else 22, Color3.fromRGB(255, 208, 64))
	local mine
	for _, entry in data.list do
		if entry.id == player.UserId then
			mine = entry
		end
		if entry.p <= 3 then
			local time = if entry.t then RaceLogic.formatTime(entry.t) else "no llegó"
			row(string.format("%s  %s   %s", MEDALS[entry.p], entry.n, time), if small then 14 else 17)
		end
	end
	if mine and mine.p > 3 then
		row(string.format("Tu puesto: %dº", mine.p), if small then 14 else 17, Color3.fromRGB(200, 225, 235))
	end

	podium.Visible = true
	local id = data.id
	task.delay(Config.Race.ResultsSeconds, function()
		if shownResults == id then
			podium.Visible = false
		end
	end)
end

ReplicatedStorage:GetAttributeChangedSignal("RaceResults"):Connect(function()
	local json = ReplicatedStorage:GetAttribute("RaceResults") or ""
	if json == "" then
		podium.Visible = false
		return
	end
	showResults(json)
end)

drawMap("lobby")
