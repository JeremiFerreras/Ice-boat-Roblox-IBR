-- Genera en cada cliente la decoración de los mapas y del lobby (paisaje, muros visibles y marcas): no tiene colisión ni afecta a la física, así que no
-- hace falta que el servidor la cree ni la envíe. La semilla es fija: todos ven lo mismo.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Maps = require(ReplicatedStorage.Shared.Maps)
local Config = require(ReplicatedStorage.Shared.Config)
local Scenery = require(ReplicatedStorage.Shared.Scenery)
local TrackBuilder = require(ReplicatedStorage.Shared.TrackBuilder)

local BUDGET = 0.004 -- segundos de trabajo por frame

local started = os.clock()
local function yield()
	if os.clock() - started > BUDGET then
		task.wait()
		started = os.clock()
	end
end

-- Mete el árbol en el mundo pieza a pieza, para que el motor no lo reciba todo en un frame.
local function attach(source: Instance, parent: Instance)
	for _, child in source:GetChildren() do
		if child:IsA("Folder") then
			local folder = Instance.new("Folder")
			folder.Name = child.Name
			folder.Parent = parent
			attach(child, folder)
		else
			child.Parent = parent
			yield()
		end
	end
end

local function remove(folder: Instance)
	for _, descendant in folder:GetDescendants() do
		if descendant:IsA("BasePart") then
			descendant:Destroy()
			yield()
		end
	end
	folder:Destroy()
end

local function newFolder(name: string): Folder
	local folder = Instance.new("Folder")
	folder.Name = name
	folder.Parent = workspace
	return folder
end

local current: Folder? = nil

local function buildMap(map)
	local track = TrackBuilder.build(Config.Boat, map, { parts = "looks", parent = false, yield = yield })
	local scenery = Scenery.build(track, yield)
	current = newFolder("Scenery")
	attach(track.Folder, current)
	attach(scenery, current)
end

-- El lobby no cambia: sus muros y marcas se crean una sola vez.
local lobby = TrackBuilder.build(Config.Boat, Maps.Lobby, {
	offset = Vector3.new(Config.Lobby.OffsetX, 0, Config.Lobby.OffsetZ),
	parts = "looks",
	parent = false,
	yield = yield,
})
attach(lobby.Folder, newFolder("LobbyLooks"))

Scenery.loadMeshes()

local builtId = nil
while true do
	local id = ReplicatedStorage:GetAttribute("CurrentMap")
	if id and id ~= builtId then
		builtId = id
		local ok, err = pcall(function()
			if current then
				remove(current)
				current = nil
			end
			buildMap(Maps.byId(id))
		end)
		if not ok then
			warn("SceneryClient:", err)
			end
	end
	task.wait(0.25)
end
