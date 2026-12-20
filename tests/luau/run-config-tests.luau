-- Ejemplo de prueba sin Roblox. Ejecutar: luau tests/luau/run-config-tests.luau
-- Cada archivo run-*.luau de esta carpeta lo ejecuta el workflow "Tests".
local Config = require("../../src/ReplicatedStorage/Shared/Config")

local function check(name, condition)
	if not condition then
		error("FAIL " .. name, 2)
	end
	print("PASS " .. name)
end

check("hay entre 1 y MaxPlayers jugadores", Config.isValidPlayerCount(1) and Config.isValidPlayerCount(Config.MaxPlayers))
check("cero jugadores no es válido", not Config.isValidPlayerCount(0))
check("más de MaxPlayers no es válido", not Config.isValidPlayerCount(Config.MaxPlayers + 1))
check("no se admiten fracciones", not Config.isValidPlayerCount(2.5))
