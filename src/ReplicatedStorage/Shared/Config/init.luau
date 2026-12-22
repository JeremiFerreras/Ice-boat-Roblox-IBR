-- Valores compartidos entre servidor y cliente. Sin servicios de Roblox: se puede probar con
-- `luau tests/luau/run-config-tests.luau`.
local Config = {
	GameName = "Ice Boat",
	MaxPlayers = 8,
}

-- Carrera: un solo lobby; la carrera empieza CountdownSeconds después de que entra el primer jugador.
Config.Race = {
	CountdownSeconds = 20, -- espera en el lobby (desde que entra el primero)
	LaunchSeconds = 3, -- 3-2-1 en la parrilla antes de soltar los botes
	GraceSeconds = 25, -- margen para llegar tras cruzar el primero la meta
	ResultsSeconds = 9, -- cuánto se muestra el podio (ya de vuelta en el lobby)
	-- Vueltas por mapa: las que caben en TargetSeconds para un jugador casual (CasualSpeed studs/s medios).
	TargetSeconds = 210,
	CasualSpeed = 41,
	MinLaps = 1,
	MaxLaps = 6,
	-- Empujón de salida: el último de la parrilla lleva turbo MaxStartBoostSeconds al soltar los botes;
	-- el primero no lleva ninguno, y los de en medio, de forma proporcional.
	MaxStartBoostSeconds = 1.6,
	-- Si el progreso salta más de esto (studs) entre dos lecturas se ignora (atajo por otro carril).
	MaxProgressJump = 160,
	TickSeconds = 0.1, -- cada cuánto mide el servidor el progreso
}

-- Zona del lobby: pista ovalada en un trozo del mundo aparte, lejos de cualquier mapa.
Config.Lobby = {
	OffsetX = 12000, -- desplazamiento (studs) del lobby respecto al origen
	OffsetZ = 0,
	BoundaryX = 6000, -- a partir de esta X el bote está en el lobby
}

-- Ajustes del bote (studs y segundos). Se leen en cliente (física) y servidor (construcción).
Config.Boat = {
	-- Física (ver BoatPhysics). Velocidad máxima real: ~62 studs/s normal, ~100 con turbo (Shift).
	Acceleration = 25, -- empuje con el acelerador a fondo
	MaxSpeed = 80, -- referencia del empuje; la velocidad máxima real sale de topSpeed()
	MaxReverseSpeed = 25,
	ReverseAcceleration = 25,
	BrakeDecel = 22, -- frenar (S yendo hacia delante) o freno de mano (Espacio): frena con calma
	RollingDrag = 0.09, -- resistencia al avance por segundo: en hielo casi no frena solo
	LateralGrip = 0.9, -- agarre lateral por segundo: más bajo = más derrape
	MaxYawRate = 1.65, -- rad/s
	YawResponse = 4.7, -- rapidez con la que el giro llega al objetivo al girar
	YawRelease = 2.7, -- rapidez con la que el giro se apaga al soltar la dirección
	HighSpeedTurnScale = 0.55, -- giro máximo relativo a velocidad máxima

	-- Turbo (Shift, sin límite de tiempo): más rápido, pero complica los giros.
	BoostAcceleration = 39,
	BoostMaxSpeed = 130,
	BoostTurnScale = 0.7, -- giro máximo con turbo respecto al normal
	BoostYawInertia = 0.65, -- multiplica la rapidez de giro: menor = más tiempo en girar y en dejar de girar
	BoostGripScale = 0.55, -- agarre lateral con turbo respecto al normal: más derrape
	BoostBlendRate = 3, -- rapidez con la que entra y sale el turbo al pulsar/soltar Shift

	-- Pads de impulso (solo en subidas): empujan hacia delante hasta PadSpeed sin frenar nunca
	PadAcceleration = 110, -- studs/s² mientras se está encima
	PadSpeed = 78, -- velocidad hasta la que empuja (por debajo del turbo, que llega a ~100)
	PadLength = 16, -- largo del pad (studs)
	PadWidthScale = 0.62, -- ancho del pad respecto al ancho de la pista

	-- Pendientes: parte de la gravedad que actúa sobre el bote en una rampa (1 = hielo real, muy fuerte)
	SlopeGravity = 0.2,
	GroundRayLength = 8, -- rayo hacia abajo para detectar suelo y su inclinación
	GroundMaxDistance = 5.5, -- más lejos que esto se considera en el aire
	AlignRate = 12, -- rapidez con la que el bote se inclina para seguir el suelo
	HoverHeight = 0.75, -- altura del centro del casco sobre el suelo (el bote no toca el suelo: flota)
	HoverStiffness = 25, -- con qué fuerza vuelve a su altura
	HoverMaxSpeed = 60, -- velocidad vertical máxima de esa corrección
	AirRecoverTime = 3.5, -- segundos en el aire tras los que se devuelve al último punto del suelo
	-- Rampas de salto: el bote despega cuando el suelo "se le va" más rápido que LaunchThreshold (studs/s
	-- de velocidad vertical) y en el aire cae con una fracción de la gravedad (vuela más, flota).
	LaunchThreshold = 9,
	AirGravityScale = 0.4,
	AirLandingReach = 16, -- hasta dónde busca suelo el rayo mientras vuela (studs bajo el bote)
	LandingMargin = 0.8, -- studs sobre la altura de flotación a los que se considera aterrizado

	-- Colisiones (las resuelve el motor)
	Bounciness = 0.4, -- rebote contra las paredes (0 = se pega, 1 = rebote total)

	-- Cámara
	CameraDistance = 24,
	CameraHeight = 11,
	-- Sentido del circuito: el volante deja de empujar el morro hacia atrás entre estos ángulos (rad),
	-- y la cámara se queda fija al circuito (±CameraMaxYaw).
	SteerSoftAngle = 1.05, -- ~60°
	SteerHardAngle = 1.66, -- ~95°
	CameraMaxYaw = 1.2, -- ~70°: la cámara queda fija al circuito, nunca se da la vuelta con el bote
	-- Si aun así el bote queda muy desviado (choque), se reorienta solo hacia delante, con suavidad.
	RedirectStartAngle = 1.4, -- ~80°: hasta aquí el jugador tiene margen
	RedirectFullAngle = 2.1, -- ~120°: aquí la ayuda llega a su máximo
	RedirectRate = 1.3, -- rad/s de giro de ayuda
}

function Config.isValidPlayerCount(count: number): boolean
	return count >= 1 and count <= Config.MaxPlayers and count % 1 == 0
end

return Config
