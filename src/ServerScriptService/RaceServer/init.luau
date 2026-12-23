-- Orquesta la carrera en el servidor: un único lobby, cuenta atrás, parrilla aleatoria, progreso,
-- clasificación y vuelta al lobby. La lógica pura está en Shared (RaceDirector, RaceLogic, Progress).
--
-- Estado replicado (atributos de ReplicatedStorage): RaceState, RaceEndsAt, RaceLaps, RaceRacers,
-- RaceWinner, RaceResults (JSON). Por jugador: Racing, Place, Finished.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local HttpService = game:GetService("HttpService")

local Config = require(ReplicatedStorage.Shared.Config)
local TrackLayout = require(ReplicatedStorage.Shared.TrackLayout)
local RaceLogic = require(ReplicatedStorage.Shared.RaceLogic)
local Progress = require(ReplicatedStorage.Shared.Progress)
local RaceDirector = require(ReplicatedStorage.Shared.RaceDirector)

local R = Config.Race
local RaceServer = {}

-- Altura del centro del casco sobre la base de la parrilla (ver BoatBuilder).
local HULL_LIFT = 0.75
local RETURN_HOLD = 0.6 -- el bote se queda anclado un instante al volver al lobby (el cliente se reinicia)

-- ctx = {
--   lobby      = { Slots = {CFrame} }           pista del lobby ya construida
--   getTrack   = () -> track                    mapa de carrera actual (TrackBuilder.build)
--   nextMap    = () -> ()                       reconstruye el siguiente mapa (se llama entre carreras)
--   boatOf     = { [Player] = boat }            botes (compartido con Main)
--   lobbySlot  = (Player) -> CFrame?            puesto del jugador en el lobby
--   releaseBoat = (Player) -> ()                suelta el bote (estaba anclado)
-- }
function RaceServer.start(ctx)
	local director = RaceDirector.new(R)
	local racers: { [Player]: any } = {}
	local raceStart = 0
	local laps = 1
	local resultsId = 0

	local launchRemote = Instance.new("RemoteEvent")
	launchRemote.Name = "RaceLaunch" -- servidor -> cliente: segundos de turbo de salida
	launchRemote.Parent = ReplicatedStorage

	local function hullOf(player: Player): BasePart?
		local boat = ctx.boatOf[player]
		if boat and boat.Hull.Parent then
			return boat.Hull
		end
		return nil
	end

	-- Coloca el bote anclado en `slot` (CFrame de la base). Nadie lo suelta hasta `releaseBoat`.
	local function placeBoat(player: Player, slot: CFrame)
		local boat = ctx.boatOf[player]
		if not (boat and boat.Hull.Parent) then
			return
		end
		boat.Hull.Anchored = true
		boat.Hull.AssemblyLinearVelocity = Vector3.zero
		boat.Hull.AssemblyAngularVelocity = Vector3.zero
		-- Pide que la zona de destino se vaya cargando en el cliente (sin esperar).
		task.spawn(pcall, player.RequestStreamAroundAsync, player, slot.Position)
		boat.Model:PivotTo(slot * CFrame.new(0, HULL_LIFT, 0))
	end

	local function clearRacerAttributes(player: Player)
		player:SetAttribute("Racing", nil)
		player:SetAttribute("Place", nil)
		player:SetAttribute("Finished", nil)
	end

	local function lobbyPlayers()
		local list = {}
		for _, player in Players:GetPlayers() do
			if ctx.boatOf[player] and not racers[player] then
				table.insert(list, player)
			end
		end
		table.sort(list, function(a, b)
			return a.UserId < b.UserId
		end)
		return list
	end

	local function counts()
		local active, unfinished, anyFinished = 0, 0, false
		for player, racer in racers do
			if player.Parent and ctx.boatOf[player] then
				active += 1
				if racer.finishTime then
					anyFinished = true
				else
					unfinished += 1
				end
			end
		end
		return active, unfinished, anyFinished
	end

	-- Clasificación actual: asigna `Place` a cada corredor.
	local function standings()
		local entries = {}
		for player, racer in racers do
			table.insert(entries, { id = player.UserId, player = player, progress = racer.tracker.total, finishTime = racer.finishTime })
		end
		local ranked = RaceLogic.ranking(entries)
		for _, entry in ranked do
			entry.player:SetAttribute("Place", entry.place)
		end
		return ranked
	end

	local function measure(now: number)
		for player, racer in racers do
			local hull = hullOf(player)
			if hull and not racer.finishTime then
				racer.tracker:update(hull.Position.X, hull.Position.Z)
				if racer.tracker:finished(laps) then
					racer.finishTime = now - raceStart
					player:SetAttribute("Finished", true)
					if ReplicatedStorage:GetAttribute("RaceWinner") == "" then
						ReplicatedStorage:SetAttribute("RaceWinner", player.DisplayName)
					end
				end
			end
		end
		standings()
	end

	local function launchRace(now: number)
		local track = ctx.getTrack()
		local candidates = RaceLogic.shuffled(lobbyPlayers())
		laps = RaceLogic.lapsFor(track.Layout.length, R, track.Map.laps)
		raceStart = now
		ReplicatedStorage:SetAttribute("RaceLaps", laps)
		ReplicatedStorage:SetAttribute("RaceWinner", "")
		ReplicatedStorage:SetAttribute("RaceResults", "")
		for i = 1, math.min(#candidates, #track.Slots) do
			local player = candidates[i] -- i = puesto en la parrilla (1 y 2 = primera fila)
			racers[player] = {
				grid = i,
				tracker = Progress.new(track.Layout, track.StartDistance, R.MaxProgressJump, TrackLayout),
			}
			player:SetAttribute("Racing", true)
			player:SetAttribute("Place", i)
			player:SetAttribute("Finished", nil)
			placeBoat(player, track.Slots[i])
			local hull = hullOf(player)
			if hull then
				racers[player].tracker:update(hull.Position.X, hull.Position.Z)
			end
		end
		local count = 0
		for _ in racers do
			count += 1
		end
		for _, racer in racers do
			racer.boost = RaceLogic.startBoostSeconds(racer.grid, count, R)
		end
	end

	local function releaseRace(now: number)
		raceStart = now
		for player, racer in racers do
			ctx.releaseBoat(player)
			if racer.boost > 0 then
				launchRemote:FireClient(player, racer.boost)
			end
		end
	end

	local function finishRace()
		local ranked = standings()
		resultsId += 1
		local results = {}
		for _, entry in ranked do
			local racer = racers[entry.player]
			table.insert(results, {
				n = entry.player.DisplayName,
				id = entry.player.UserId,
				p = entry.place,
				t = racer and racer.finishTime and math.floor(racer.finishTime * 10) / 10 or nil,
			})
		end
		ReplicatedStorage:SetAttribute("RaceResults", HttpService:JSONEncode({ id = resultsId, laps = laps, list = results }))

		-- Todos de vuelta al lobby (cada uno a su puesto), y se prepara el siguiente mapa.
		for player in racers do
			clearRacerAttributes(player)
			local slot = ctx.lobbySlot(player)
			if slot and ctx.boatOf[player] then
				placeBoat(player, slot)
				task.delay(RETURN_HOLD, function()
					ctx.releaseBoat(player)
				end)
			end
		end
		table.clear(racers)
		ReplicatedStorage:SetAttribute("RaceWinner", "")

		local myId = resultsId
		task.delay(R.ResultsSeconds + 1, function()
			if resultsId == myId then
				ReplicatedStorage:SetAttribute("RaceResults", "")
			end
		end)
	end

	local function tick()
		local now = workspace:GetServerTimeNow()
		local active, unfinished, anyFinished = counts()
		local event = director:step(now, {
			lobbyCount = #lobbyPlayers(),
			racers = active,
			unfinished = unfinished,
			anyFinished = anyFinished,
		})

		if event == "launch" then
			launchRace(now)
		elseif event == "go" then
			releaseRace(now)
		elseif event == "finish" then
			finishRace()
		end

		if director.state == "Racing" or director.state == "Ending" then
			measure(now)
		end

		ReplicatedStorage:SetAttribute("RaceState", director.state)
		ReplicatedStorage:SetAttribute("RaceEndsAt", director.endsAt)
		ReplicatedStorage:SetAttribute("RaceRacers", active)

		-- Al final del tick: puede tardar varios frames y la carrera no avanza hasta que el mapa esté listo.
		if event == "finish" then
			ctx.nextMap()
		end
	end

	ReplicatedStorage:SetAttribute("RaceState", director.state)
	ReplicatedStorage:SetAttribute("RaceEndsAt", 0)
	ReplicatedStorage:SetAttribute("RaceWinner", "")
	ReplicatedStorage:SetAttribute("RaceResults", "")

	task.spawn(function()
		while true do
			local ok, err = pcall(tick)
			if not ok then
				warn("RaceServer:", err)
			end
			task.wait(R.TickSeconds)
		end
	end)

	local api = {}
	-- El jugador pierde su bote de carrera (reapareció): queda fuera de la carrera.
	function api.dropRacer(player: Player)
		if racers[player] then
			racers[player] = nil
			clearRacerAttributes(player)
		end
	end
	Players.PlayerRemoving:Connect(function(player)
		racers[player] = nil
	end)
	return api
end

return RaceServer
