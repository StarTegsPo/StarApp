--!strict
-- SectorGrid: the store as a logical grid of 25 x 25 stud SECTORS (data only -
-- nothing is drawn or built). Used by the creature for hearing, searching,
-- patrol pacing and guessing where a lost player went.
--
--   * origin / size come from MonsterConfig.Sectors (aligned to the store's
--     outer walls at -500..500, so cell borders are stable and meaningful)
--   * a sector is WALKABLE when at least one of its sample spots has floor
--     under it and nothing solid around a standing body (shelves, freezers,
--     walls, counters...). The walkable spots are kept: they are natural
--     "places to check" inside the sector
--   * two sectors are NEIGHBOURS only when a body-sized volume can travel
--     between their spots (Blockcast) - a shelf or a wall between two cells
--     does not count as a connection, doorways do (door panels are ignored:
--     the creature bursts doors open)
--   * graph distance (BFS over neighbours) = how far it really is to walk
--
-- Built once on the server after the world (MonsterAI:Init). The sales floor
-- is a single level, so there is one height layer; `level` is kept in the
-- data in case a mezzanine is ever added.

local MonsterConfig = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared").Config.MonsterConfig)

local SectorGrid = {}

export type Cell = {
	id: number,
	ix: number,
	iz: number,
	level: number,
	center: Vector3,
	spots: { Vector3 }, -- walkable sample points (standing height)
	walkable: boolean,
	neighbors: { number },
}

local cfg = MonsterConfig.Sectors
local cells: { [number]: Cell } = {}
local cols = 0
local rows = 0
local built = false

local function index(ix: number, iz: number): number
	return iz * cols + ix + 1
end

local function ignoreList(): { Instance }
	local list: { Instance } = {}
	for _, name in { "ActiveProducts", "Carts", "Monster", "Pickups", "Batteries", "ProductSpawns", "CartSpawns" } do
		local f = workspace:FindFirstChild(name)
		if f then
			table.insert(list, f)
		end
	end
	local store = workspace:FindFirstChild("Supermarket")
	local doors = store and store:FindFirstChild("Doors")
	if doors then
		table.insert(list, doors) -- passable for the creature
	end
	for _, player in game:GetService("Players"):GetPlayers() do
		if player.Character then
			table.insert(list, player.Character)
		end
	end
	return list
end

function SectorGrid.build(): number
	local started = os.clock()
	local size = cfg.Size
	cols = math.floor(cfg.Extent.X / size)
	rows = math.floor(cfg.Extent.Y / size)
	cells = {}
	local overlap = OverlapParams.new()
	overlap.FilterType = Enum.RaycastFilterType.Exclude
	overlap.RespectCanCollide = true
	local ignore = ignoreList()
	overlap.FilterDescendantsInstances = ignore
	local ray = RaycastParams.new()
	ray.FilterType = Enum.RaycastFilterType.Exclude
	ray.FilterDescendantsInstances = ignore
	ray.RespectCanCollide = true
	local bodySize = Vector3.new(cfg.BodyWidth, cfg.BodyHeight, cfg.BodyWidth)
	local walkableCount = 0
	for iz = 0, rows - 1 do
		for ix = 0, cols - 1 do
			local x0 = cfg.Origin.X + ix * size
			local z0 = cfg.Origin.Y + iz * size
			local center = Vector3.new(x0 + size / 2, cfg.StandHeight, z0 + size / 2)
			local spots = {}
			for _, offset in cfg.SampleOffsets do
				local p = center + Vector3.new(offset.X * size, 0, offset.Y * size)
				-- floor right under it (not the roof, not outside)
				local down = workspace:Raycast(p + Vector3.new(0, 2, 0), Vector3.new(0, -8, 0), ray)
				if down and down.Position.Y > -1 and down.Position.Y < 2 then
					local standing = Vector3.new(p.X, down.Position.Y + cfg.StandHeight, p.Z)
					local blocked = workspace:GetPartBoundsInBox(CFrame.new(standing + Vector3.new(0, bodySize.Y / 2 - cfg.StandHeight + 0.6, 0)), bodySize, overlap)
					if #blocked == 0 then
						table.insert(spots, standing)
					end
				end
			end
			local id = index(ix, iz)
			cells[id] = { id = id, ix = ix, iz = iz, level = 0, center = center, spots = spots, walkable = #spots > 0, neighbors = {} }
			if #spots > 0 then
				walkableCount += 1
			end
		end
	end
	-- connections: a body-sized box must be able to travel spot -> spot
	local half = Vector3.new(cfg.BodyWidth * 0.8, cfg.BodyHeight * 0.6, cfg.BodyWidth * 0.8)
	local function connected(a: Cell, b: Cell): boolean
		local best = math.huge
		local pa, pb = a.spots[1], b.spots[1]
		for _, sa in a.spots do
			for _, sb in b.spots do
				local d = (sa - sb).Magnitude
				if d < best then
					best, pa, pb = d, sa, sb
				end
			end
		end
		local from = pa + Vector3.new(0, half.Y / 2, 0)
		local direction = (pb + Vector3.new(0, half.Y / 2, 0)) - from
		if direction.Magnitude < 0.1 then
			return true
		end
		local ok, hit = pcall(function()
			return workspace:Blockcast(CFrame.lookAt(from, from + direction), half, direction, ray)
		end)
		if not ok then
			hit = workspace:Raycast(from, direction, ray)
		end
		return hit == nil
	end
	local links = 0
	for _, cell in cells do
		if not cell.walkable then
			continue
		end
		-- E, S, SE, SW (the other four come from the mirrored pairs)
		for _, d in { { 1, 0 }, { 0, 1 }, { 1, 1 }, { -1, 1 } } do
			local nx, nz = cell.ix + d[1], cell.iz + d[2]
			if nx >= 0 and nx < cols and nz >= 0 and nz < rows then
				local other = cells[index(nx, nz)]
				if other and other.walkable and connected(cell, other) then
					table.insert(cell.neighbors, other.id)
					table.insert(other.neighbors, cell.id)
					links += 1
				end
			end
		end
	end
	built = true
	print(string.format("[SectorGrid] %dx%d sectors of %d studs: %d walkable, %d links (%.2fs)", cols, rows, size, walkableCount, links, os.clock() - started))
	return walkableCount
end

function SectorGrid.isBuilt(): boolean
	return built
end

-- sector id containing a world position (nil outside the grid)
function SectorGrid.idAt(position: Vector3): number?
	if not built then
		return nil
	end
	local ix = math.floor((position.X - cfg.Origin.X) / cfg.Size)
	local iz = math.floor((position.Z - cfg.Origin.Y) / cfg.Size)
	if ix < 0 or ix >= cols or iz < 0 or iz >= rows then
		return nil
	end
	return index(ix, iz)
end

function SectorGrid.get(id: number?): Cell?
	return if id then cells[id] else nil
end

-- straight-line sector distance (Chebyshev, ignores walls)
function SectorGrid.straightSteps(a: number, b: number): number
	local ca, cb = cells[a], cells[b]
	if not ca or not cb then
		return math.huge
	end
	return math.max(math.abs(ca.ix - cb.ix), math.abs(ca.iz - cb.iz))
end

-- walking distance in sectors (BFS over real connections). nil = farther
-- than maxSteps or unreachable.
function SectorGrid.walkSteps(a: number, b: number, maxSteps: number): number?
	if a == b then
		return 0
	end
	local ca = cells[a]
	if not ca or not cells[b] then
		return nil
	end
	local frontier = { a }
	local seen = { [a] = true }
	for steps = 1, maxSteps do
		local nextFrontier = {}
		for _, id in frontier do
			for _, n in (cells[id] :: Cell).neighbors do
				if not seen[n] then
					if n == b then
						return steps
					end
					seen[n] = true
					table.insert(nextFrontier, n)
				end
			end
		end
		if #nextFrontier == 0 then
			return nil
		end
		frontier = nextFrontier
	end
	return nil
end

-- every walkable sector reachable within [minSteps, maxSteps] walking steps,
-- with its step count: { { cell, steps } }
function SectorGrid.reachable(from: number, minSteps: number, maxSteps: number): { { cell: Cell, steps: number } }
	local out = {}
	local start = cells[from]
	if not start then
		return out
	end
	local frontier = { from }
	local seen = { [from] = true }
	if minSteps <= 0 then
		table.insert(out, { cell = start, steps = 0 })
	end
	for steps = 1, maxSteps do
		local nextFrontier = {}
		for _, id in frontier do
			for _, n in (cells[id] :: Cell).neighbors do
				if not seen[n] then
					seen[n] = true
					table.insert(nextFrontier, n)
					if steps >= minSteps then
						table.insert(out, { cell = cells[n], steps = steps })
					end
				end
			end
		end
		if #nextFrontier == 0 then
			break
		end
		frontier = nextFrontier
	end
	return out
end

-- closest walkable sector to a position (searching outward a few rings)
function SectorGrid.nearestWalkable(position: Vector3): Cell?
	local id = SectorGrid.idAt(position)
	local here = id and cells[id]
	if here and here.walkable then
		return here
	end
	local ix = math.floor((position.X - cfg.Origin.X) / cfg.Size)
	local iz = math.floor((position.Z - cfg.Origin.Y) / cfg.Size)
	for r = 1, 4 do
		local best, bestD = nil, math.huge
		for dz = -r, r do
			for dx = -r, r do
				local nx, nz = ix + dx, iz + dz
				if nx >= 0 and nx < cols and nz >= 0 and nz < rows then
					local c = cells[index(nx, nz)]
					if c and c.walkable then
						local d = (c.center - position).Magnitude
						if d < bestD then
							best, bestD = c, d
						end
					end
				end
			end
		end
		if best then
			return best
		end
	end
	return nil
end

-- the walkable spot of a sector closest to a point
function SectorGrid.spotNear(cell: Cell, position: Vector3): Vector3
	local best, bestD = cell.center, math.huge
	for _, s in cell.spots do
		local d = (s - position).Magnitude
		if d < bestD then
			best, bestD = s, d
		end
	end
	return best
end

return SectorGrid
