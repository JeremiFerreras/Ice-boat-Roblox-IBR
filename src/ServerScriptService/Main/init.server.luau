-- Servidor: construye el lobby y el mapa de carrera y, al aparecer cada jugador, le crea su bote en el
-- lobby y lo sienta dentro. La carrera (cuenta atrás, parrilla, vueltas) la lleva RaceServer.
-- La física del bote corre en el cliente dueño del bote (ver StarterPlayerScripts/BoatClient).
local Players = game:GetService("Players")
local PhysicsService = game:GetService("PhysicsService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage.Shared.Config)
local TrackBuilder = require(ReplicatedStorage.Shared.TrackBuilder)
local BoatBuilder = require(script.Parent.BoatBuilder)
local Scenery = require(ReplicatedStorage.Shared.Scenery)
local Maps = require(ReplicatedStorage.Shared.Maps)
local RaceServer = require(script.Parent.RaceServer)

-- Colisiones: los botes chocan entre sí y con los muros; los pasajeros no chocan con nada
-- (van dentro del bote y no deben engancharse con otros botes).
for _, group in { "Boats", "Riders", "TrackFloor" } do
	pcall(function()
		PhysicsService:RegisterCollisionGroup(group)
	end)
end
PhysicsService:CollisionGroupSetCollidable("Boats", "Boats", true)
PhysicsService:CollisionGroupSetCollidable("Riders", "Boats", false)
PhysicsService:CollisionGroupSetCollidable("Riders", "Riders", false)
PhysicsService:CollisionGroupSetCollidable("Riders", "Default", false)
-- El suelo del circuito no choca con nada: el bote flota sobre él (ver BoatClient).
PhysicsService:CollisionGroupSetCollidable("TrackFloor", "Boats", false)
PhysicsService:CollisionGroupSetCollidable("TrackFloor", "Riders", false)
PhysicsService:CollisionGroupSetCollidable("TrackFloor", "Default", false)
-- Entre sí sí "colisionan" (están ancladas): así el rayo del cliente, que usa este grupo, las ve.
PhysicsService:CollisionGroupSetCollidable("TrackFloor", "TrackFloor", true)

local function makeRider(character: Model)
	for _, descendant in character:GetDescendants() do
		if descendant:IsA("BasePart") then
			descendant.CollisionGroup = "Riders"
		end
	end
	character.DescendantAdded:Connect(function(descendant)
		if descendant:IsA("BasePart") then
			descendant.CollisionGroup = "Riders"
		end
	end)
end

-- Mapa de carrera actual: se construye aquí y cambia al terminar cada carrera (ver RaceServer).
local track
local currentMap = Maps.List[1]

-- `yield` (opcional) reparte la construcción entre frames; la pista nueva entra de golpe al terminar.
local function buildMap(map, yield)
	local newTrack = TrackBuilder.build(Config.Boat, map, { parts = "physics", parent = false, yield = yield })
	local old = workspace:FindFirstChild("Track")
	if old then
		old:Destroy()
	end
	newTrack.Folder.Parent = workspace
	track, currentMap = newTrack, map
	Scenery.applyLighting(map.theme) -- el paisaje lo genera cada cliente (SceneryClient)
	ReplicatedStorage:SetAttribute("CurrentMap", map.id)
	ReplicatedStorage:SetAttribute("CurrentMapName", map.name)
end

buildMap(currentMap)

-- Lobby: el único, en una zona aparte del mundo. Nadie se baja del bote.
local lobby = TrackBuilder.build(Config.Boat, Maps.Lobby, {
	name = "Lobby",
	offset = Vector3.new(Config.Lobby.OffsetX, 0, Config.Lobby.OffsetZ),
	spawn = false,
	parts = "physics",
})

local boatsFolder = Instance.new("Folder")
boatsFolder.Name = "Boats"
boatsFolder.Parent = workspace

-- El bote nace anclado (sin suelo con colisión se caería) y se suelta cuando el cliente avisa.
local readyRemote = Instance.new("RemoteEvent")
readyRemote.Name = "BoatReady"
readyRemote.Parent = ReplicatedStorage

local slotOwner: { [number]: Player } = {}
local slotOf: { [Player]: number } = {}
local boatOf: { [Player]: any } = {}

-- Puesto del jugador en el lobby (se conserva mientras esté conectado).
local function claimSlot(player: Player): number
	if slotOf[player] then
		return slotOf[player]
	end
	for i = 1, #lobby.Slots do
		if not slotOwner[i] then
			slotOwner[i] = player
			slotOf[player] = i
			return i
		end
	end
	return player.UserId % #lobby.Slots + 1 -- más jugadores que puestos: se reutiliza uno
end

local function removeBoat(player: Player)
	local boat = boatOf[player]
	if boat then
		boat.Model:Destroy()
		boatOf[player] = nil
	end
end

-- Seat:Sit puede coincidir con la muerte o sustitución del personaje. Valida el estado
-- actual y protege la llamada ante esa pequeña carrera entre la comprobación y el motor.
local function sitIfAlive(player: Player, character: Model, humanoid: Humanoid, boat): boolean
	if player.Parent ~= Players or player.Character ~= character then
		return false
	end
	if not humanoid:IsDescendantOf(character) or humanoid.Health <= 0 or humanoid:GetState() == Enum.HumanoidStateType.Dead then
		return false
	end
	if not (boat and boat.Model.Parent and boat.Seat.Parent) then
		return false
	end

	-- Seat:Sit requiere que tanto el asiento como el personaje estén dentro de Workspace.
	-- CharacterAdded puede dispararse antes de que el modelo termine de entrar en el mundo.
	local rootPart = humanoid.RootPart
	if not character:IsDescendantOf(workspace)
		or not boat.Seat:IsDescendantOf(workspace)
		or not rootPart
		or not rootPart:IsDescendantOf(workspace)
		or (boat.Seat.Occupant ~= nil and boat.Seat.Occupant ~= humanoid)
	then
		return false
	end

	local ok, err = pcall(function()
		boat.Seat:Sit(humanoid)
	end)
	if not ok then
		-- Solo informa de fallos inesperados; morir justo al sentarse es un caso normal.
		if player.Character == character and humanoid:IsDescendantOf(character) and humanoid.Health > 0 and boat.Seat.Parent then
			warn("[Boat] No se pudo sentar a " .. player.Name .. ": " .. tostring(err))
		end
		return false
	end
	return true
end

local function releaseBoat(player: Player)
	local boat = boatOf[player]
	if boat and boat.Hull.Parent and boat.Hull.Anchored then
		boat.Hull.Anchored = false
		pcall(function()
			boat.Hull:SetNetworkOwner(player)
		end)
	end
end
readyRemote.OnServerEvent:Connect(releaseBoat)

-- Crea el bote del jugador en su puesto del lobby y lo sienta dentro.
local race
local function spawnBoat(player: Player, character: Model, humanoid: Humanoid)
	if race then
		race.dropRacer(player) -- si estaba corriendo, pierde su puesto
	end
	removeBoat(player)
	local boat = BoatBuilder.create(player, lobby.Slots[claimSlot(player)], Config.Boat, boatsFolder)
	boatOf[player] = boat

	-- Aparece directo en su bote.
	boat.Hull.Anchored = true
	character:PivotTo(boat.Seat.CFrame * CFrame.new(0, 2.5, 0))

	-- Deja que Roblox complete el alta del personaje y actualice su RootPart antes de Seat:Sit.
	RunService.Heartbeat:Wait()
	if boatOf[player] == boat and player.Character == character then
		sitIfAlive(player, character, humanoid, boat)
	end
	task.delay(6, function() -- por si el cliente nunca avisa
		if boatOf[player] == boat then
			releaseBoat(player)
		end
	end)

	-- Si se baja (salto, choque), vuelve a sentarse.
	humanoid.Seated:Connect(function(active)
		if active then
			return
		end
		task.delay(0.25, function()
			-- Si ya volvió a sentarse durante la espera, no repitas la operación.
			if humanoid.SeatPart == nil then
				sitIfAlive(player, character, humanoid, boat)
			end
		end)
	end)
end

local function onCharacter(player: Player, character: Model)
	local humanoidInstance = character:WaitForChild("Humanoid")
	character:WaitForChild("HumanoidRootPart")
	-- CharacterAdded puede dispararse un instante antes de que el modelo esté en Workspace.
	-- Espera como máximo 5 s, sin bloquear otros jugadores ni aceptar un personaje obsoleto.
	local deadline = os.clock() + 5
	while player.Parent == Players and player.Character == character
		and not character:IsDescendantOf(workspace) and os.clock() < deadline
	do
		RunService.Heartbeat:Wait()
	end

	if player.Parent ~= Players or player.Character ~= character or not humanoidInstance:IsA("Humanoid") then
		return
	end
	local humanoid = humanoidInstance :: Humanoid
	if humanoid.Health <= 0 or humanoid:GetState() == Enum.HumanoidStateType.Dead then
		return
	end
	if not character:IsDescendantOf(workspace) or not humanoid.RootPart or not humanoid.RootPart:IsDescendantOf(workspace) then
		warn("[Boat] Character no llegó completamente a Workspace para " .. player.Name)
		return
	end

	-- Un frame adicional asegura que el rig ya está registrado por el motor físico.
	RunService.Heartbeat:Wait()
	if player.Character ~= character or humanoid.Health <= 0 then
		return
	end

	makeRider(character)
	spawnBoat(player, character, humanoid)
end

local function setupPlayer(player: Player)
	player.CharacterAdded:Connect(function(character)
		onCharacter(player, character)
	end)
	if player.Character then
		task.spawn(onCharacter, player, player.Character)
	end
end

Players.RespawnTime = 2
Players.PlayerAdded:Connect(setupPlayer)
for _, player in Players:GetPlayers() do
	setupPlayer(player)
end

Players.PlayerRemoving:Connect(function(player)
	removeBoat(player)
	local slot = slotOf[player]
	if slot then
		slotOwner[slot] = nil
		slotOf[player] = nil
	end
end)

-- Al terminar cada carrera se reconstruye el siguiente mapa (nadie está en él: todos vuelven al lobby).
race = RaceServer.start({
	lobby = lobby,
	getTrack = function()
		return track
	end,
	nextMap = function()
		local nextMap = Maps.nextAfter(currentMap.id)
		if nextMap.id ~= currentMap.id then
			local started = os.clock()
			buildMap(nextMap, function()
				if os.clock() - started > 0.004 then
					task.wait()
					started = os.clock()
				end
			end)
		end
	end,
	boatOf = boatOf,
	lobbySlot = function(player: Player)
		local slot = slotOf[player]
		return slot and lobby.Slots[slot]
	end,
	releaseBoat = releaseBoat,
})

print(Config.GameName .. " server started")
