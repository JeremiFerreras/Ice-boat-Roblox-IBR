-- Máquina de estados de la carrera (sin servicios de Roblox). El servidor la consulta cada tick con lo
-- que ve y ejecuta el evento que devuelve. Estados:
--   Waiting   sin jugadores en el lobby
--   Countdown cuenta atrás en el lobby (desde que entra el primero)
--   Launch    3-2-1 con los botes en la parrilla
--   Racing    carrera en marcha
--   Ending    ya cruzó el primero: los demás tienen margen de gracia
-- Eventos: "countdown", "cancel", "launch", "go", "ending", "finish".
local RaceDirector = {}
RaceDirector.__index = RaceDirector

function RaceDirector.new(cfg)
	return setmetatable({ cfg = cfg, state = "Waiting", endsAt = 0 }, RaceDirector)
end

-- info = { lobbyCount, racers, unfinished, anyFinished }
function RaceDirector:step(now: number, info): string?
	local state, cfg = self.state, self.cfg
	if state == "Waiting" then
		if info.lobbyCount > 0 then
			self.state, self.endsAt = "Countdown", now + cfg.CountdownSeconds
			return "countdown"
		end
	elseif state == "Countdown" then
		if info.lobbyCount == 0 then
			self.state, self.endsAt = "Waiting", 0
			return "cancel"
		elseif now >= self.endsAt then
			self.state, self.endsAt = "Launch", now + cfg.LaunchSeconds
			return "launch"
		end
	elseif state == "Launch" then
		if info.racers == 0 then
			self.state, self.endsAt = "Waiting", 0
			return "finish"
		elseif now >= self.endsAt then
			self.state, self.endsAt = "Racing", 0
			return "go"
		end
	elseif state == "Racing" then
		if info.racers == 0 then
			self.state, self.endsAt = "Waiting", 0
			return "finish"
		elseif info.anyFinished then
			if info.unfinished == 0 then
				self.state, self.endsAt = "Waiting", 0
				return "finish"
			end
			self.state, self.endsAt = "Ending", now + cfg.GraceSeconds
			return "ending"
		end
	elseif state == "Ending" then
		if info.racers == 0 or info.unfinished == 0 or now >= self.endsAt then
			self.state, self.endsAt = "Waiting", 0
			return "finish"
		end
	end
	return nil
end

return RaceDirector
