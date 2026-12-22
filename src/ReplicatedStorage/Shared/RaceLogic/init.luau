-- Reglas de la carrera sin servicios de Roblox (se prueban con tests/luau/run-race-tests.luau).
local RaceLogic = {}

-- Vueltas de un mapa según su largo: las que caben en cfg.TargetSeconds a cfg.CasualSpeed.
-- `override` (opcional, en el mapa) manda sobre la fórmula.
function RaceLogic.lapsFor(length: number, cfg, override: number?): number
	if override then
		return math.max(1, math.floor(override))
	end
	local laps = math.floor(cfg.TargetSeconds * cfg.CasualSpeed / length + 0.5)
	return math.clamp(laps, cfg.MinLaps, cfg.MaxLaps)
end

-- Mezcla una lista (copia). `rand(lo, hi)` devuelve un entero; por defecto math.random.
function RaceLogic.shuffled(list, rand)
	rand = rand or math.random
	local copy = table.clone(list)
	for i = #copy, 2, -1 do
		local j = rand(1, i)
		copy[i], copy[j] = copy[j], copy[i]
	end
	return copy
end

-- Segundos de turbo de salida para el puesto `rank` (1 = primero de la parrilla) de `count` corredores.
function RaceLogic.startBoostSeconds(rank: number, count: number, cfg): number
	if count <= 1 then
		return 0
	end
	return cfg.MaxStartBoostSeconds * (rank - 1) / (count - 1)
end

-- Ordena corredores { id, progress, finishTime? }: primero los que terminaron (por tiempo), luego el
-- resto por progreso. Devuelve una lista nueva de las mismas entradas con `place` asignado.
function RaceLogic.ranking(entries)
	local list = table.clone(entries)
	table.sort(list, function(a, b)
		local fa, fb = a.finishTime ~= nil, b.finishTime ~= nil
		if fa ~= fb then
			return fa
		end
		if fa then
			if a.finishTime ~= b.finishTime then
				return a.finishTime < b.finishTime
			end
		elseif a.progress ~= b.progress then
			return a.progress > b.progress
		end
		return a.id < b.id
	end)
	for i, entry in list do
		entry.place = i
	end
	return list
end

-- "1:23.4" a partir de segundos.
function RaceLogic.formatTime(seconds: number): string
	local minutes = math.floor(seconds / 60)
	return string.format("%d:%04.1f", minutes, seconds - minutes * 60)
end

return RaceLogic
