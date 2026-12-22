-- Progreso de un corredor a lo largo del circuito (sin servicios de Roblox).
-- `total` es la distancia recorrida desde la línea de salida (negativa en la parrilla) y no da la vuelta:
-- al cruzar la meta de la vuelta 1 a la 2 sigue creciendo. Se mide con la muestra más cercana del trazado
-- más su proyección sobre la tangente, y se ignoran saltos grandes (atajos por otro carril).
-- Recibe el módulo TrackLayout como parámetro (igual que Maps.layout) para no depender de rutas.
local Progress = {}
Progress.__index = Progress

function Progress.new(layout, startDistance: number, maxJump: number, TrackLayout)
	return setmetatable({
		layout = layout,
		TrackLayout = TrackLayout,
		startDistance = startDistance,
		maxJump = maxJump,
		index = nil,
		lastS = nil,
		total = 0,
		rejected = 0, -- lecturas seguidas ignoradas
	}, Progress)
end

-- Posición a lo largo del trazado (s, con fracción) del punto (x, z).
function Progress.locate(TrackLayout, layout, x: number, z: number, hint: number?): (number, number)
	local index = TrackLayout.nearestIndex(layout, x, z, hint)
	local sample = layout.samples[index]
	local along = (x - sample.x) * sample.dx + (z - sample.z) * sample.dz
	return sample.s + math.clamp(along, -TrackLayout.Step, TrackLayout.Step), index
end

-- Actualiza con la posición del bote y devuelve el progreso total (studs desde la salida).
function Progress:update(x: number, z: number): number
	local length = self.layout.length
	local s, index = Progress.locate(self.TrackLayout, self.layout, x, z, self.index)
	if not self.lastS then
		self.lastS = s
		self.index = index
		self.total = s - self.startDistance
		return self.total
	end

	local delta = s - self.lastS
	if delta > length / 2 then
		delta -= length
	elseif delta < -length / 2 then
		delta += length
	end

	if math.abs(delta) > self.maxJump and self.rejected < 30 then
		-- Salto raro (otro carril, teletransporte): se espera; si persiste (~3 s) se acepta como real.
		self.rejected += 1
		return self.total
	end
	self.rejected = 0
	self.index = index
	self.lastS = s
	self.total += delta
	return self.total
end

-- ¿Ha completado `laps` vueltas?
function Progress:finished(laps: number): boolean
	return self.total >= laps * self.layout.length
end

return Progress
