-- Valores compartidos entre servidor y cliente. Sin servicios de Roblox: se puede probar con
-- `luau tests/luau/run-config-tests.luau`.
local Config = {
	GameName = "Ice Boat",
	MaxPlayers = 8,
}

-- Ajustes del bote (studs y segundos). Se leen en cliente (física) y servidor (construcción).
Config.Boat = {
	-- Física (ver BoatPhysics). Velocidad máxima real ~86 studs/s (más inercia: arranca y frena más lento).
	Acceleration = 36, -- empuje con el acelerador a fondo
	MaxSpeed = 110, -- referencia del empuje; la velocidad máxima real sale de topSpeed()
	MaxReverseSpeed = 25,
	ReverseAcceleration = 25,
	BrakeDecel = 45, -- frenar (S yendo hacia delante) o freno de mano (Espacio)
	RollingDrag = 0.09, -- resistencia al avance por segundo: en hielo casi no frena solo
	LateralGrip = 0.9, -- agarre lateral por segundo: más bajo = más derrape
	MaxYawRate = 1.3, -- rad/s
	YawResponse = 3.5, -- rapidez con la que el giro llega al objetivo al girar
	YawRelease = 2, -- rapidez con la que el giro se apaga al soltar la dirección
	HighSpeedTurnScale = 0.55, -- giro máximo relativo a velocidad máxima

	-- Colisiones (las resuelve el motor)
	Bounciness = 0.4, -- rebote contra las paredes (0 = se pega, 1 = rebote total)

	-- Cámara
	CameraDistance = 24,
	CameraHeight = 11,
}

function Config.isValidPlayerCount(count: number): boolean
	return count >= 1 and count <= Config.MaxPlayers and count % 1 == 0
end

return Config
