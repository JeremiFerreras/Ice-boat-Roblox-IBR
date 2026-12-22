-- Servidor: construye el lobby y el mapa de carrera y, al aparecer cada jugador, le crea su bote en el
-- lobby y lo sienta dentro. La carrera (cuenta atrás, parrilla, vueltas) la lleva RaceServer.
-- La física del bote corre en el cliente dueño del bote (ver StarterPlayerScripts/BoatClient).
local Players = game:GetService("Players")
local PhysicsService = game:GetService("PhysicsService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local TrackBuilder = require(script.Parent.TrackBuilder)
local BoatBuilder = require(script.Parent.BoatBuilder)
local Scenery = require(script.Parent.Scenery)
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

local function buildMap(map)
	for _, name in { "Track", "Scenery" } do
		local old = workspace:FindFirstChild(name)
		if old then
			old:Destroy()
		end
	end
	currentMap = map
	track = TrackBuilder.build(Config.Boat, map)
	Scenery.build(track) -- decoración: no afecta a la física ni a las colisiones
	ReplicatedStorage:SetAttribute("CurrentMap", map.id)
	ReplicatedStorage:SetAttribute("CurrentMapName", map.name)
end

buildMap(currentMap)

-- Lobby: el único, en una zona aparte del mundo. Nadie se baja del bote.
local lobby = TrackBuilder.build(Config.Boat, Maps.Lobby, {
	name = "Lobby",
	offset = Vector3.new(Config.Lobby.OffsetX, 0, Config.Lobby.OffsetZ),
	spawn = false,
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
	boat.Seat:Sit(humanoid)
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
		task.wait(0.25)
		if boatOf[player] == boat and boat.Model.Parent and humanoid.Parent and humanoid.Health > 0 then
			boat.Seat:Sit(humanoid)
		end
	end)
end

local function onCharacter(player: Player, character: Model)
	local humanoid = character:WaitForChild("Humanoid") :: Humanoid
	character:WaitForChild("HumanoidRootPart")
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
			buildMap(nextMap)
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
