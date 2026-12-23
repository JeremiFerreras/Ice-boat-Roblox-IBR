-- Simulador mínimo de la API de Roblox para ejecutar los constructores (TrackBuilder, Scenery,
-- BoatBuilder) con el CLI de Luau, sin Roblox. Solo cubre lo que esos scripts usan: Vector3, CFrame,
-- Color3, Enum, Instance (con jerarquía y Parent), Random y los servicios.
-- No es una prueba por sí mismo (no se llama run-*.luau); lo usa tests/luau/run-overlap-tests.luau a
-- través de los scripts que genera tools/gen_overlap_harness.py.
local Mock = {}

--------------------------------------------------------------------------------------------------
-- Vector3
--------------------------------------------------------------------------------------------------
local Vector3 = {}
local V3 = {}
V3.__index = function(v, k)
	if k == "Magnitude" then
		return math.sqrt(v.X * v.X + v.Y * v.Y + v.Z * v.Z)
	elseif k == "Unit" then
		local m = math.sqrt(v.X * v.X + v.Y * v.Y + v.Z * v.Z)
		if m == 0 then
			return v
		end
		return Vector3.new(v.X / m, v.Y / m, v.Z / m)
	elseif k == "Dot" then
		return function(_, o)
			return v.X * o.X + v.Y * o.Y + v.Z * o.Z
		end
	elseif k == "Cross" then
		return function(_, o)
			return Vector3.new(v.Y * o.Z - v.Z * o.Y, v.Z * o.X - v.X * o.Z, v.X * o.Y - v.Y * o.X)
		end
	elseif k == "Lerp" then
		return function(_, o, t)
			return Vector3.new(v.X + (o.X - v.X) * t, v.Y + (o.Y - v.Y) * t, v.Z + (o.Z - v.Z) * t)
		end
	end
	return nil
end
V3.__add = function(a, b)
	return Vector3.new(a.X + b.X, a.Y + b.Y, a.Z + b.Z)
end
V3.__sub = function(a, b)
	return Vector3.new(a.X - b.X, a.Y - b.Y, a.Z - b.Z)
end
V3.__mul = function(a, b)
	if type(a) == "number" then
		return Vector3.new(a * b.X, a * b.Y, a * b.Z)
	elseif type(b) == "number" then
		return Vector3.new(a.X * b, a.Y * b, a.Z * b)
	end
	return Vector3.new(a.X * b.X, a.Y * b.Y, a.Z * b.Z)
end
V3.__div = function(a, b)
	if type(b) == "number" then
		return Vector3.new(a.X / b, a.Y / b, a.Z / b)
	end
	return Vector3.new(a.X / b.X, a.Y / b.Y, a.Z / b.Z)
end
V3.__unm = function(a)
	return Vector3.new(-a.X, -a.Y, -a.Z)
end
V3.__eq = function(a, b)
	return a.X == b.X and a.Y == b.Y and a.Z == b.Z
end
function Vector3.new(x: number?, y: number?, z: number?)
	return setmetatable({ X = x or 0, Y = y or 0, Z = z or 0 }, V3)
end
Vector3.zero = Vector3.new(0, 0, 0)
Vector3.xAxis = Vector3.new(1, 0, 0)
Vector3.yAxis = Vector3.new(0, 1, 0)
Vector3.zAxis = Vector3.new(0, 0, 1)

--------------------------------------------------------------------------------------------------
-- CFrame: posición (x, y, z) y matriz de rotación por filas r11..r33 (columnas = ejes del objeto).
--------------------------------------------------------------------------------------------------
local CFrame = {}
local CF = {}
local function newCF(x, y, z, m)
	return setmetatable({ x = x, y = y, z = z, m = m }, CF)
end
local IDENT = { 1, 0, 0, 0, 1, 0, 0, 0, 1 }
local function col(m, c)
	return Vector3.new(m[c], m[3 + c], m[6 + c])
end
CF.__index = function(cf, k)
	if k == "Position" then
		return Vector3.new(cf.x, cf.y, cf.z)
	elseif k == "RightVector" then
		return col(cf.m, 1)
	elseif k == "UpVector" then
		return col(cf.m, 2)
	elseif k == "LookVector" then
		return -col(cf.m, 3)
	elseif k == "X" then
		return cf.x
	elseif k == "Y" then
		return cf.y
	elseif k == "Z" then
		return cf.z
	end
	return nil
end
local function matMul(a, b)
	local r = {}
	for i = 0, 2 do
		for j = 1, 3 do
			r[i * 3 + j] = a[i * 3 + 1] * b[j] + a[i * 3 + 2] * b[3 + j] + a[i * 3 + 3] * b[6 + j]
		end
	end
	return r
end
CF.__mul = function(a, b)
	if getmetatable(b) == CF then
		local p = a.m
		return newCF(
			a.x + p[1] * b.x + p[2] * b.y + p[3] * b.z,
			a.y + p[4] * b.x + p[5] * b.y + p[6] * b.z,
			a.z + p[7] * b.x + p[8] * b.y + p[9] * b.z,
			matMul(a.m, b.m)
		)
	end
	-- CFrame * Vector3: transforma un punto
	local p = a.m
	return Vector3.new(
		a.x + p[1] * b.X + p[2] * b.Y + p[3] * b.Z,
		a.y + p[4] * b.X + p[5] * b.Y + p[6] * b.Z,
		a.z + p[7] * b.X + p[8] * b.Y + p[9] * b.Z
	)
end
CF.__add = function(a, v)
	return newCF(a.x + v.X, a.y + v.Y, a.z + v.Z, a.m)
end
CF.__sub = function(a, v)
	return newCF(a.x - v.X, a.y - v.Y, a.z - v.Z, a.m)
end
function CFrame.new(x: any?, y: number?, z: number?)
	if x == nil then
		return newCF(0, 0, 0, IDENT)
	elseif type(x) == "number" then
		return newCF(x, y :: number, z :: number, IDENT)
	end
	return newCF(x.X, x.Y, x.Z, IDENT) -- CFrame.new(Vector3)
end
CFrame.identity = newCF(0, 0, 0, IDENT)
function CFrame.Angles(rx: number, ry: number, rz: number)
	local cx, sx, cy, sy, cz, sz = math.cos(rx), math.sin(rx), math.cos(ry), math.sin(ry), math.cos(rz), math.sin(rz)
	local mx = { 1, 0, 0, 0, cx, -sx, 0, sx, cx }
	local my = { cy, 0, sy, 0, 1, 0, -sy, 0, cy }
	local mz = { cz, -sz, 0, sz, cz, 0, 0, 0, 1 }
	return newCF(0, 0, 0, matMul(matMul(mx, my), mz)) -- Rx * Ry * Rz, como CFrame.Angles
end
function CFrame.lookAt(at, target, up)
	up = up or Vector3.yAxis
	local back = (at - target).Unit
	local right = up:Cross(back)
	if right.Magnitude < 1e-6 then
		right = Vector3.xAxis:Cross(back)
	end
	right = right.Unit
	local upv = back:Cross(right)
	return newCF(at.X, at.Y, at.Z, {
		right.X, upv.X, back.X,
		right.Y, upv.Y, back.Y,
		right.Z, upv.Z, back.Z,
	})
end
function CFrame.fromMatrix(pos, vx, vy, vz)
	vz = vz or vx:Cross(vy)
	return newCF(pos.X, pos.Y, pos.Z, { vx.X, vy.X, vz.X, vx.Y, vy.Y, vz.Y, vx.Z, vy.Z, vz.Z })
end

--------------------------------------------------------------------------------------------------
-- Color3, Enum, PhysicalProperties, UDim2, Random
--------------------------------------------------------------------------------------------------
local Color3 = {}
local C3 = {}
C3.__eq = function(a, b)
	return a.R == b.R and a.G == b.G and a.B == b.B
end
function Color3.fromRGB(r: number, g: number, b: number)
	return setmetatable({ R = r / 255, G = g / 255, B = b / 255 }, C3)
end
function Color3.new(r: number, g: number, b: number)
	return setmetatable({ R = r, G = g, B = b }, C3)
end

local Enum = setmetatable({}, {
	__index = function(enums, enumName)
		local items = setmetatable({}, {
			__index = function(t, itemName)
				local item = { Name = itemName, EnumType = enumName }
				rawset(t, itemName, item)
				return item
			end,
		})
		rawset(enums, enumName, items)
		return items
	end,
})

local PhysicalProperties = {
	new = function(...)
		return { ... }
	end,
}
local UDim2 = {
	fromScale = function(x, y)
		return { x, y }
	end,
	new = function(...)
		return { ... }
	end,
	fromOffset = function(...)
		return { ... }
	end,
}
local UDim = {
	new = function(...)
		return { ... }
	end,
}
local Vector2 = {
	new = function(x, y)
		return { X = x or 0, Y = y or 0 }
	end,
}

-- Random determinista (no coincide con el de Roblox; `salt` permite probar otras secuencias).
Mock.randomSalt = 0
local Random = {}
function Random.new(seed: number?)
	local state = ((seed or 0) * 2654435761 + Mock.randomSalt * 40503 + 12345) % 4294967296
	local function nextUnit(): number
		-- xorshift32
		state = bit32.bxor(state, bit32.lshift(state, 13) % 4294967296)
		state = bit32.bxor(state, bit32.rshift(state, 17))
		state = bit32.bxor(state, bit32.lshift(state, 5) % 4294967296)
		return (state % 4294967296) / 4294967296
	end
	local rng = {}
	function rng:NextNumber(a: number?, b: number?)
		if a == nil then
			return nextUnit()
		end
		return a + (b - a) * nextUnit()
	end
	function rng:NextInteger(a: number, b: number)
		return a + math.floor(nextUnit() * (b - a + 1))
	end
	return rng
end

--------------------------------------------------------------------------------------------------
-- Instance
--------------------------------------------------------------------------------------------------
local Instance = {}
local INST = {}

local function newInstance(className: string)
	local self = { ClassName = className, Name = className, Children = {}, Attributes = {}, Props = {} }
	local props = self.Props
	if className == "Part" or className == "Seat" or className == "SpawnLocation" or className == "WedgePart" then
		props.Size = Vector3.new(2, 1, 4)
		props.CFrame = CFrame.new()
		props.Color = Color3.fromRGB(163, 162, 165)
		props.Material = Enum.Material.Plastic
		props.Transparency = 0
		props.Shape = Enum.PartType.Block
		props.Anchored = false
		props.CanCollide = true
	end
	return setmetatable(self, INST)
end

local function detach(child)
	local parent = rawget(child, "ParentRef")
	if parent then
		for i, c in parent.Children do
			if c == child then
				table.remove(parent.Children, i)
				break
			end
		end
	end
	rawset(child, "ParentRef", nil)
end

INST.__index = function(self, k)
	local props = rawget(self, "Props")
	if k == "Parent" then
		return rawget(self, "ParentRef")
	elseif k == "Position" and props.CFrame then
		return props.CFrame.Position
	elseif props[k] ~= nil then
		return props[k]
	end
	local method = INST.methods[k]
	if method then
		return method
	end
	-- acceso por nombre de hijo: ReplicatedStorage.Shared, workspace.Terrain...
	for _, child in rawget(self, "Children") do
		if child.Name == k then
			return child
		end
	end
	return nil
end
INST.__newindex = function(self, k, v)
	if k == "Parent" then
		detach(self)
		if v ~= nil then
			rawset(self, "ParentRef", v)
			table.insert(v.Children, self)
		end
	elseif k == "Name" then
		rawset(self, "Name", v)
	elseif k == "Position" and rawget(self, "Props").CFrame then
		local cf = rawget(self, "Props").CFrame
		rawget(self, "Props").CFrame = newCF(v.X, v.Y, v.Z, cf.m)
	else
		rawget(self, "Props")[k] = v
	end
end
INST.methods = {
	FindFirstChild = function(self, name)
		for _, child in self.Children do
			if child.Name == name then
				return child
			end
		end
		return nil
	end,
	FindFirstChildOfClass = function(self, className)
		for _, child in self.Children do
			if child.ClassName == className then
				return child
			end
		end
		return nil
	end,
	GetChildren = function(self)
		return table.clone(self.Children)
	end,
	GetDescendants = function(self)
		local out = {}
		local function walk(node)
			for _, child in node.Children do
				table.insert(out, child)
				walk(child)
			end
		end
		walk(self)
		return out
	end,
	Destroy = function(self)
		detach(self)
	end,
	IsA = function(self, className)
		return self.ClassName == className or (className == "BasePart" and self.Props.Size ~= nil)
	end,
	SetAttribute = function(self, name, value)
		self.Attributes[name] = value
	end,
	GetAttribute = function(self, name)
		return self.Attributes[name]
	end,
}
function Instance.new(className: string)
	return newInstance(className)
end

--------------------------------------------------------------------------------------------------
-- Servicios y require
--------------------------------------------------------------------------------------------------
local workspace = Instance.new("Workspace")
workspace.Name = "Workspace"
local terrain = Instance.new("Terrain")
terrain.Parent = workspace

-- ReplicatedStorage.Shared.X devuelve un marcador que `require` sabe resolver al archivo real.
local shared = Instance.new("Folder")
shared.Name = "Shared"
local sharedProxy = setmetatable({}, {
	__index = function(_, name)
		return { __module = "../../src/ReplicatedStorage/Shared/" .. name }
	end,
})
local replicated = Instance.new("ReplicatedStorage")
rawset(replicated, "Shared", sharedProxy) -- no se pasa por __newindex: es solo una vista
local services = { ReplicatedStorage = replicated, Workspace = workspace }
local game = {
	GetService = function(_, name)
		if not services[name] then
			services[name] = Instance.new(name)
		end
		return services[name]
	end,
}
-- `replicated.Shared` debe responder aunque Instance.__index mire primero Props: se enlaza aquí.
replicated.Props.Shared = sharedProxy

local realRequire = require
local function mockRequire(target: any)
	if type(target) == "table" and target.__module then
		return realRequire(target.__module)
	end
	return realRequire(target)
end

Mock.Vector3 = Vector3
Mock.CFrame = CFrame
Mock.Color3 = Color3
Mock.Enum = Enum
Mock.Instance = Instance
Mock.Random = Random
Mock.PhysicalProperties = PhysicalProperties
Mock.UDim2 = UDim2
Mock.UDim = UDim
Mock.Vector2 = Vector2
Mock.game = game
Mock.workspace = workspace
Mock.require = mockRequire

return Mock
