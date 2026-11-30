--!strict
-- MapVariation: seeded, VALIDATED changes of the store layout for one day
-- (incident "Night delivery": pallets and box stacks left in the aisles).
--
-- Generation is reproducible (same seed = same layout) and never breaks the
-- level: every candidate obstacle is kept only if, with it in place,
--   * the player spawn still reaches the exit, every product spawn, battery,
--     hiding spot, the breaker and the clock-out terminal (player radius),
--   * the monster still reaches every patrol waypoint (monster radius).
-- The check is a flood fill on a 2-stud occupancy grid built from the real
-- collidable parts of the store (the same method the world tests use). If
-- anything goes wrong, nothing is placed (the safe default map).
--
-- Room sets for future chapters: `Variation.Sets` maps a set name to a
-- candidate generator + builder; a chapter can register its own set.

local MapVariation = {}

local CELL = 2
local HALF = 500
local N = (HALF * 2) // CELL

export type Box = { lo: Vector3, hi: Vector3 }
export type Grid = { blocked: { [number]: boolean } }

local function cellOf(v: Vector3): (number, number)
	return math.clamp(math.floor((v.X + HALF) / CELL), 0, N - 1), math.clamp(math.floor((v.Z + HALF) / CELL), 0, N - 1)
end

-- marks the footprint of `box` (inflated by radius) as blocked
local function stamp(blocked: { [number]: boolean }, box: Box, radius: number)
	if box.lo.Y >= 7 or box.hi.Y <= 0.6 then
		return -- overhead / floor: not an obstacle for walking
	end
	local x0 = math.max(0, math.floor((box.lo.X - radius + HALF) / CELL))
	local x1 = math.min(N - 1, math.floor((box.hi.X + radius + HALF) / CELL))
	local z0 = math.max(0, math.floor((box.lo.Z - radius + HALF) / CELL))
	local z1 = math.min(N - 1, math.floor((box.hi.Z + radius + HALF) / CELL))
	for x = x0, x1 do
		for z = z0, z1 do
			blocked[x * N + z] = true
		end
	end
end

function MapVariation.grid(boxes: { Box }, radius: number): Grid
	local blocked = {}
	for _, box in boxes do
		stamp(blocked, box, radius)
	end
	return { blocked = blocked }
end

local function withExtra(grid: Grid, extra: { Box }, radius: number): { [number]: boolean }
	if #extra == 0 then
		return grid.blocked
	end
	local blocked = table.clone(grid.blocked)
	for _, box in extra do
		stamp(blocked, box, radius)
	end
	return blocked
end

function MapVariation.flood(blocked: { [number]: boolean }, start: Vector3): { [number]: boolean }
	local seen = {}
	local sx, sz = cellOf(start)
	local first = sx * N + sz
	-- the start itself may sit on a stamped edge: open it
	local queue = { first }
	seen[first] = true
	local head = 1
	while head <= #queue do
		local id = queue[head]
		head += 1
		local x, z = id // N, id % N
		if x + 1 < N then
			local nid = id + N
			if not seen[nid] and not blocked[nid] then
				seen[nid] = true
				table.insert(queue, nid)
			end
		end
		if x > 0 then
			local nid = id - N
			if not seen[nid] and not blocked[nid] then
				seen[nid] = true
				table.insert(queue, nid)
			end
		end
		if z + 1 < N then
			local nid = id + 1
			if not seen[nid] and not blocked[nid] then
				seen[nid] = true
				table.insert(queue, nid)
			end
		end
		if z > 0 then
			local nid = id - 1
			if not seen[nid] and not blocked[nid] then
				seen[nid] = true
				table.insert(queue, nid)
			end
		end
	end
	return seen
end

function MapVariation.reachable(seen: { [number]: boolean }, v: Vector3, slack: number): boolean
	local cx, cz = cellOf(v)
	local r = math.ceil(slack / CELL)
	for x = cx - r, cx + r do
		for z = cz - r, cz + r do
			if seen[x * N + z] then
				return true
			end
		end
	end
	return false
end

export type KeyPoint = { position: Vector3, slack: number }
export type Requirements = {
	playerStart: Vector3,
	monsterStart: Vector3,
	playerPoints: { KeyPoint },
	monsterPoints: { KeyPoint },
	playerRadius: number,
	monsterRadius: number,
}

-- which key points are reachable in the base map (points the base map can't
-- reach are not the variation's fault and are ignored by the check)
function MapVariation.baseline(boxes: { Box }, req: Requirements): any
	local playerGrid = MapVariation.grid(boxes, req.playerRadius)
	local monsterGrid = MapVariation.grid(boxes, req.monsterRadius)
	local pSeen = MapVariation.flood(playerGrid.blocked, req.playerStart)
	local mSeen = MapVariation.flood(monsterGrid.blocked, req.monsterStart)
	local pOk, mOk = {}, {}
	for i, p in req.playerPoints do
		pOk[i] = MapVariation.reachable(pSeen, p.position, p.slack)
	end
	for i, p in req.monsterPoints do
		mOk[i] = MapVariation.reachable(mSeen, p.position, p.slack)
	end
	return { playerGrid = playerGrid, monsterGrid = monsterGrid, pOk = pOk, mOk = mOk }
end

-- true when every point reachable in the base map is still reachable with `extra`
function MapVariation.valid(base: any, req: Requirements, extra: { Box }): (boolean, string?)
	local pSeen = MapVariation.flood(withExtra(base.playerGrid, extra, req.playerRadius), req.playerStart)
	for i, p in req.playerPoints do
		if base.pOk[i] and not MapVariation.reachable(pSeen, p.position, p.slack) then
			return false, "player point " .. i
		end
	end
	local mSeen = MapVariation.flood(withExtra(base.monsterGrid, extra, req.monsterRadius), req.monsterStart)
	for i, p in req.monsterPoints do
		if base.mOk[i] and not MapVariation.reachable(mSeen, p.position, p.slack) then
			return false, "monster point " .. i
		end
	end
	return true, nil
end

local function overlaps(a: Box, b: Box, margin: number): boolean
	return a.lo.X - margin < b.hi.X and a.hi.X + margin > b.lo.X and a.lo.Z - margin < b.hi.Z and a.hi.Z + margin > b.lo.Z
end

-- Picks up to `count` obstacles from `candidates` (seeded), keeping each only
-- if the level stays fully connected. Candidates touching existing geometry
-- or the protected areas are skipped. Returns the kept boxes + a log.
export type Candidate = { center: Vector3, size: Vector3, yaw: number }
-- `yield` (optional) runs between validations so a live server can spread
-- the work over several frames (each validation = two flood fills).
function MapVariation.plan(seed: number, candidates: { Candidate }, boxes: { Box }, req: Requirements, count: number, protected: { Box }?, yield: (() -> ())?): ({ Candidate }, { string })
	local log = {}
	local rng = Random.new(seed)
	local pool = table.clone(candidates)
	-- seeded shuffle
	for i = #pool, 2, -1 do
		local j = rng:NextInteger(1, i)
		pool[i], pool[j] = pool[j], pool[i]
	end
	local base = MapVariation.baseline(boxes, req)
	local kept: { Candidate } = {}
	local keptBoxes: { Box } = {}
	local attempts = 0
	for _, c in pool do
		if #kept >= count or attempts >= count * 3 then
			break -- each validation is two flood fills: bounded work
		end
		local half = c.size / 2
		local box = { lo = c.center - half, hi = c.center + half }
		local clash = false
		for _, b in boxes do
			if b.hi.Y > 0.6 and b.lo.Y < 7 and overlaps(box, b, 0.5) then
				clash = true
				break
			end
		end
		local guarded: { Box } = protected or {}
		for _, b in guarded do
			if overlaps(box, b, 2) then
				clash = true
			end
		end
		for _, b in keptBoxes do
			if overlaps(box, b, 6) then
				clash = true
			end
		end
		if clash then
			table.insert(log, "skip (overlap) " .. tostring(c.center))
			continue
		end
		attempts += 1
		local trial = table.clone(keptBoxes)
		table.insert(trial, box)
		if yield then
			yield()
		end
		local ok, why = MapVariation.valid(base, req, trial)
		if ok then
			table.insert(kept, c)
			table.insert(keptBoxes, box)
			table.insert(log, "kept " .. tostring(c.center))
		else
			table.insert(log, "rejected " .. tostring(c.center) .. " (" .. tostring(why) .. ")")
		end
	end
	return kept, log
end

----------------------------------------------------------------------
-- Roblox side: collect the store's geometry, candidates and requirements
----------------------------------------------------------------------
local function aabb(part: BasePart): Box
	local cf, s = part.CFrame, part.Size
	local function absv(v: Vector3): Vector3
		return Vector3.new(math.abs(v.X), math.abs(v.Y), math.abs(v.Z))
	end
	local half = absv(cf.RightVector) * (s.X / 2) + absv(cf.UpVector) * (s.Y / 2) + absv(-cf.LookVector) * (s.Z / 2)
	return { lo = cf.Position - half, hi = cf.Position + half }
end

function MapVariation.collectBoxes(root: Instance): { Box }
	local boxes = {}
	for _, d in root:GetDescendants() do
		if d:IsA("BasePart") and d.CanCollide and not (d.Parent and d.Parent.Name == "Door") then
			local box = aabb(d)
			if box.hi.Y > 0.6 and box.lo.Y < 20 then
				table.insert(boxes, box)
			end
		end
	end
	return boxes
end

-- candidates: beside patrol waypoints on the sales floor / warehouse / back
-- rooms (aisles are where a delivery is left), alternating sides
function MapVariation.candidates(layout: any): { Candidate }
	local out = {}
	for i, wp in layout.waypoints or {} do
		local zone = wp.zone
		if zone == "SalesFloor" or zone == "Warehouse" or zone == "BackRooms" then
			local side = if i % 2 == 0 then 1 else -1
			table.insert(out, { center = wp.position * Vector3.new(1, 0, 1) + Vector3.new(side * 4.5, 2.2, 0), size = Vector3.new(4, 4.4, 4), yaw = 0 })
			table.insert(out, { center = wp.position * Vector3.new(1, 0, 1) + Vector3.new(0, 2.2, side * 4.5), size = Vector3.new(4, 4.4, 4), yaw = math.pi / 2 })
		end
	end
	return out
end

function MapVariation.requirements(layout: any, productSpawnRoot: Instance?): Requirements
	local playerPoints: { KeyPoint } = {}
	local function add(list: { KeyPoint }, position: Vector3, slack: number)
		table.insert(list, { position = position, slack = slack })
	end
	if productSpawnRoot then
		for _, anchor in productSpawnRoot:GetChildren() do
			for _, a in anchor:GetChildren() do
				if a:IsA("Attachment") then
					add(playerPoints, a.WorldPosition, 6)
				end
			end
		end
	end
	for _, cf in layout.batterySpawns or {} do
		add(playerPoints, cf.Position, 4)
	end
	for _, spot in layout.hideSpots or {} do
		local exit = spot:FindFirstChild("Exit")
		if exit and exit:IsA("BasePart") then
			add(playerPoints, exit.Position, 3)
		end
	end
	if layout.breaker then
		add(playerPoints, layout.breaker.Position, 6)
	end
	if layout.clockOut then
		add(playerPoints, layout.clockOut.Position, 6)
	end
	local monsterPoints: { KeyPoint } = {}
	for _, wp in layout.waypoints or {} do
		add(monsterPoints, wp.position, 0)
	end
	local start = if layout.playerSpawns and layout.playerSpawns[1] then layout.playerSpawns[1].Position else Vector3.new(0, 3, 450)
	add(playerPoints, Vector3.new(0, 3, 460), 6) -- the exit
	return {
		playerStart = start,
		monsterStart = if layout.waypoints and layout.waypoints[1] then layout.waypoints[1].position else start,
		playerPoints = playerPoints,
		monsterPoints = monsterPoints,
		playerRadius = 1.2,
		monsterRadius = 2.2,
	}
end

-- builds one delivery stack (pallet + boxes). Collidable: it IS an obstacle.
function MapVariation.buildStack(parent: Instance, c: Candidate, rng: Random): Model
	local model = Instance.new("Model")
	model.Name = "DeliveryStack"
	local base = c.center - Vector3.new(0, c.size.Y / 2, 0)
	local rot = CFrame.Angles(0, c.yaw, 0)
	local pallet = Instance.new("Part")
	pallet.Name = "Pallet"
	pallet.Size = Vector3.new(c.size.X, 0.5, c.size.Z)
	pallet.CFrame = CFrame.new(base + Vector3.new(0, 0.25, 0)) * rot
	pallet.Material = Enum.Material.WoodPlanks
	pallet.Color = Color3.fromRGB(150, 115, 75)
	pallet.Anchored = true
	pallet.Parent = model
	local height = 0.5
	local layers = rng:NextInteger(2, 3)
	for layer = 1, layers do
		local h = rng:NextNumber(1.1, 1.4)
		local box = Instance.new("Part")
		box.Name = "Box"
		box.Size = Vector3.new(c.size.X - 0.3 - layer * 0.15, h, c.size.Z - 0.3 - layer * 0.15)
		box.CFrame = CFrame.new(base + Vector3.new(rng:NextNumber(-0.15, 0.15), height + h / 2, rng:NextNumber(-0.15, 0.15))) * rot * CFrame.Angles(0, rng:NextNumber(-0.08, 0.08), 0)
		box.Material = Enum.Material.Cardboard
		box.Color = Color3.fromRGB(176 + rng:NextInteger(-12, 12), 138, 92)
		box.Anchored = true
		box.Parent = model
		height += h
	end
	model:SetAttribute("Variation", true)
	model.Parent = parent
	return model
end

return MapVariation
