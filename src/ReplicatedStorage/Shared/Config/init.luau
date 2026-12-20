-- Valores compartidos entre servidor y cliente. Sin servicios de Roblox: se puede probar con
-- `luau tests/luau/run-config-tests.luau`.
local Config = {
	GameName = "Ice Boat",
	MaxPlayers = 8,
}

function Config.isValidPlayerCount(count: number): boolean
	return count >= 1 and count <= Config.MaxPlayers and count % 1 == 0
end

return Config
