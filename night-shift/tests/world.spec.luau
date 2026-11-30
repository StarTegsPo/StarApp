--!nocheck
-- World generation test: runs the real builders against the Roblox mock and
-- validates the generated geometry.
--   python3 tests/bundle.py && luau tests/world.spec.luau
local R = require("./mock/Roblox")
local T = require("./TestKit")
local bundle = require("./_bundle")

local Loader = require("./mock/Loader")
local requireModule, Shared, Server = Loader.requireModule, Loader.Shared, Loader.Server
local game = R.game

----------------------------------------------------------------------
-- build the world
----------------------------------------------------------------------
local World = Server:FindFirstChild("World")
local layout, lobby, monster
T.test("SupermarketBuilder.build runs", function()
	layout = requireModule(World:FindFirstChild("SupermarketBuilder")).build()
	T.ok(layout)
end)
T.test("LobbyBuilder.build runs", function()
	lobby = requireModule(World:FindFirstChild("LobbyBuilder")).build()
	T.ok(lobby and #lobby.spawns > 0)
end)
T.test("MonsterBuilder.build runs", function()
	local folder = R.Instance.new("Folder")
	folder.Parent = R.workspace
	monster = requireModule(World:FindFirstChild("MonsterBuilder")).build(folder, R.CFrame.new(0, 7.6, -300))
	T.ok(monster:FindFirstChild("HumanoidRootPart"))
	local joints = 0
	for _, d in monster:GetDescendants() do
		if d.ClassName == "Motor6D" then
			joints += 1
		end
	end
	T.ok(joints > 20, "rig has joints: " .. joints)
end)
T.test("every product model builds", function()
	local ProductConfig = requireModule(Shared.Config.ProductConfig)
	local ProductModels = requireModule(World:FindFirstChild("ProductModels"))
	for _, product in ProductConfig.List do
		local model = ProductModels.build(product, R.CFrame.new(0, 0, 0), nil)
		T.ok(model.PrimaryPart, product.id)
	end
	T.ok(ProductModels.battery(R.CFrame.new(), nil).PrimaryPart)
end)

if not layout then
	T.summary()
	error("world did not build")
end

----------------------------------------------------------------------
-- geometry validation
----------------------------------------------------------------------
local function aabb(part)
	local cf, s = part.CFrame, part.Size
	local function absv(v)
		return R.Vector3.new(math.abs(v.X), math.abs(v.Y), math.abs(v.Z))
	end
	local half = absv(cf.r) * (s.X / 2) + absv(cf.u) * (s.Y / 2) + absv(cf.b) * (s.Z / 2)
	return cf.p - half, cf.p + half
end

local solids = {}
local storeRoot = R.workspace:FindFirstChild("Supermarket")
for _, d in storeRoot:GetDescendants() do
	if d:IsA("BasePart") and d.CanCollide ~= false and not d.Destroyed then
		local lo, hi = aabb(d)
		-- ignore floors and the ceiling/roof
		if hi.Y > 0.6 and lo.Y < 20 then
			table.insert(solids, { part = d, lo = lo, hi = hi })
		end
	end
end

local function blockedAt(position, radius, minY, maxY)
	for _, s in solids do
		if position.X + radius > s.lo.X and position.X - radius < s.hi.X and position.Z + radius > s.lo.Z and position.Z - radius < s.hi.Z and maxY > s.lo.Y and minY < s.hi.Y then
			return s.part
		end
	end
	return nil
end

local partCount = #R.allParts
do local n = 0 for _, d in storeRoot:GetDescendants() do if d.Name == "Stock" then n += 1 end end print("  stock blocks: " .. n) end
print(string.format("\n  world: %d parts total, %d solid obstacles, %d waypoints, %d product spawns, %d hide spots, %d doors", partCount, #solids, #layout.waypoints, layout.spawnCount, #layout.hideSpots, #layout.doors))

T.test("shelf-like furniture is tagged NoClimb, small props are not", function()
	local CS = R.game:GetService("CollectionService")
	local tagged = CS:GetTagged("NoClimb")
	local names = {}
	for _, m in tagged do
		local n = string.match(m.Name, "^[A-Za-z]+")
		names[n] = true
	end
	T.ok(#tagged > 40, "tagged furniture: " .. #tagged)
	for _, need in { "Shelf", "Fridge", "Endcap", "PalletRack" } do
		T.ok(names[need], need .. " is NoClimb")
	end
	for _, free in { "BoxStack", "Table", "Chair", "WetFloorSign" } do
		T.ok(not names[free], free .. " can be climbed")
	end
end)

T.test("rooms have identity details, ambience sources and one material style", function()
	local CS = R.game:GetService("CollectionService")
	local emitters = CS:GetTagged("AmbientEmitter")
	local kinds = {}
	for _, e in emitters do kinds[e:GetAttribute("Sound")] = true end
	T.ok(#emitters >= 15, "ambience sources: " .. #emitters)
	for _, need in { "FridgeHum", "VentHum", "ElectricHum", "Machinery", "WarehouseWind", "ServerFans" } do
		T.ok(kinds[need], need .. " source placed")
	end
	for _, e in emitters do
		T.ok(e.CanCollide == false, "emitters never block movement")
	end
	local plain = 0
	for _, d in storeRoot:GetDescendants() do
		if d.Name == "Kick" or d.Name == "Post" then -- (bakery shelf boards are wood on purpose)
			if d.Material.Name ~= "Metal" then plain += 1 end
		end
	end
	T.eq(plain, 0, "shelf frames are metal")
end)

T.test("fun props: placed, and none of them blocks a waypoint or the safe zone", function()
	local CS = R.game:GetService("CollectionService")
	local props = CS:GetTagged("FunProp")
	T.ok(#props >= 60, "fun props: " .. #props)
	for _, wp in layout.waypoints do
		for _, p in props do
			if p.CanCollide then
				local half = p.Size / 2 + R.Vector3.new(2.5, 0, 2.5)
				local d = wp.position - p.Position
				T.ok(not (math.abs(d.X) < half.X and math.abs(d.Z) < half.Z), p.Name .. " sits on a creature waypoint")
			end
		end
	end
end)

-- shelves are stocked with individual products (anchored decor: no
-- collision, no queries, no shadows - cheap to render)
T.test("part budget is reasonable (< 16000)", function()
	T.ok(partCount < 16000, "parts: " .. partCount)
end)

-- every glowing lamp emits light now; the client enables only the lights
-- within the quality setting's cull distance (110 / 170 / 240 studs)
T.test("dynamic light budget (store < 340 lights)", function()
	local lights = 0
	for _, d in storeRoot:GetDescendants() do
		if (d.ClassName == "PointLight" or d.ClassName == "SpotLight" or d.ClassName == "SurfaceLight") and d.Enabled ~= false then
			lights += 1
		end
	end
	print("    store dynamic lights: " .. lights)
	T.ok(lights < 340, "lights: " .. lights)
end)

T.test("monster waypoints are not inside geometry", function()
	local bad = {}
	for _, wp in layout.waypoints do
		local hit = blockedAt(wp.position, 2.2, 0.5, 9)
		if hit then
			table.insert(bad, string.format("%s in %s (%s)", tostring(wp.position), hit.Name, hit.Parent and hit.Parent.Name or "?"))
		end
	end
	if #bad > 0 then
		for i = 1, math.min(#bad, 25) do
			print("    blocked waypoint: " .. bad[i])
		end
	end
	T.eq(#bad, 0, "blocked waypoints")
end)

T.test("player / cart / monster spawns are free", function()
	local bad = {}
	for _, cf in layout.playerSpawns do
		local hit = blockedAt(cf.p, 1.2, 0.5, 6)
		if hit then table.insert(bad, "player " .. tostring(cf.p) .. " " .. hit.Name) end
	end
	for _, cf in layout.cartSpawns do
		local hit = blockedAt(cf.p, 1.8, 0.5, 6)
		if hit then table.insert(bad, "cart " .. tostring(cf.p) .. " " .. hit.Name) end
	end
	for _, cf in layout.monsterSpawns do
		local hit = blockedAt(cf.p, 2.6, 0.5, 9)
		if hit then table.insert(bad, "monster " .. tostring(cf.p) .. " " .. hit.Name) end
	end
	for _, b in bad do print("    " .. b) end
	T.eq(#bad, 0, "blocked spawns")
end)

T.test("hide spot exits are free", function()
	local bad = {}
	for _, spot in layout.hideSpots do
		local exit = spot:FindFirstChild("Exit")
		local hit = blockedAt(exit.Position, 1, 0.5, 5)
		if hit and hit.Parent ~= spot then
			table.insert(bad, spot.Name .. " exit blocked by " .. hit.Name .. " at " .. tostring(exit.Position))
		end
	end
	for _, b in bad do print("    " .. b) end
	T.eq(#bad, 0, "blocked hide exits")
end)

T.test("doors sit in wall openings (not overlapping walls)", function()
	local bad = {}
	for _, door in layout.doors do
		local panel = door.PrimaryPart
		local p = panel.CFrame.p
		for _, s in solids do
			if s.part.Name == "Wall" and p.X > s.lo.X and p.X < s.hi.X and p.Z > s.lo.Z and p.Z < s.hi.Z and p.Y > s.lo.Y and p.Y < s.hi.Y then
				table.insert(bad, "door at " .. tostring(p) .. " inside wall")
			end
		end
	end
	for _, b in bad do print("    " .. b) end
	T.eq(#bad, 0, "doors in walls")
end)

T.test("enough product spawns for every department (day 5 nightmare)", function()
	local ProductConfig = requireModule(Shared.Config.ProductConfig)
	local spawnRoot = R.workspace:FindFirstChild("ProductSpawns")
	for _, dept in ProductConfig.Departments do
		local anchor = spawnRoot:FindFirstChild(dept)
		local count = if anchor then #anchor:GetChildren() else 0
		T.ok(count >= 20, dept .. " spawns: " .. count)
	end
	T.ok(spawnRoot:FindFirstChild("Any") and #spawnRoot:FindFirstChild("Any"):GetChildren() > 50, "warehouse spawns")
end)

T.test("waypoints cover every zone", function()
	local MapLayout = requireModule(Shared.Config.MapLayout)
	local seen = {}
	for _, wp in layout.waypoints do
		local zone = MapLayout.zoneAt(wp.position)
		if zone then
			seen[zone.id] = (seen[zone.id] or 0) + 1
		end
	end
	for _, zone in MapLayout.Zones do
		T.ok((seen[zone.id] or 0) > 0, "no waypoints in " .. zone.id)
	end
end)

T.test("interactables exist", function()
	T.ok(layout.clockOut and layout.breaker)
	T.ok(#layout.shutters == 8, "shutters: " .. #layout.shutters)
	T.ok(#layout.canStacks > 0 and #layout.glassPatches > 0 and #layout.puddles > 0)
	T.ok(#layout.batterySpawns >= 5)
end)

----------------------------------------------------------------------
-- connectivity: BFS on a 2-stud occupancy grid
----------------------------------------------------------------------
local CELL = 2
local N = 1000 // CELL
local function gridFor(radius)
	local blocked = {}
	for _, s in solids do
		local name = s.part.Name
		-- doors are passable (PathfindingModifier.PassThrough / players open them)
		local isDoor = s.part.Parent and s.part.Parent.Name == "Door"
		if not isDoor and s.lo.Y < 7 then
			local x0 = math.max(0, math.floor((s.lo.X - radius + 500) / CELL))
			local x1 = math.min(N - 1, math.floor((s.hi.X + radius + 500) / CELL))
			local z0 = math.max(0, math.floor((s.lo.Z - radius + 500) / CELL))
			local z1 = math.min(N - 1, math.floor((s.hi.Z + radius + 500) / CELL))
			for x = x0, x1 do
				for z = z0, z1 do
					blocked[x * N + z] = true
				end
			end
		end
		local _ = name
	end
	return blocked
end
local function cellOf(v)
	return math.clamp(math.floor((v.X + 500) / CELL), 0, N - 1), math.clamp(math.floor((v.Z + 500) / CELL), 0, N - 1)
end
local function flood(blocked, start)
	local seen = {}
	local sx, sz = cellOf(start)
	local queue = { sx * N + sz }
	seen[queue[1]] = true
	local head = 1
	while head <= #queue do
		local id = queue[head]
		head += 1
		local x, z = id // N, id % N
		for _, d in { { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } } do
			local nx, nz = x + d[1], z + d[2]
			if nx >= 0 and nx < N and nz >= 0 and nz < N then
				local nid = nx * N + nz
				if not seen[nid] and not blocked[nid] then
					seen[nid] = true
					table.insert(queue, nid)
				end
			end
		end
	end
	return seen
end
local function reachable(seen, v, slack)
	local cx, cz = cellOf(v)
	local r = math.ceil((slack or 0) / CELL)
	for x = cx - r, cx + r do
		for z = cz - r, cz + r do
			if seen[x * N + z] then
				return true
			end
		end
	end
	return false
end

T.test("monster can reach every waypoint from its spawn", function()
	local seen = flood(gridFor(2.2), layout.monsterSpawns[1].p)
	local bad = {}
	for _, wp in layout.waypoints do
		if not reachable(seen, wp.position, 0) then
			table.insert(bad, tostring(wp.position) .. " " .. wp.zone)
		end
	end
	for _, cf in layout.playerSpawns do
		if not reachable(seen, cf.p, 0) then
			table.insert(bad, "player spawn " .. tostring(cf.p))
		end
	end
	for i = 1, math.min(#bad, 20) do
		print("    unreachable: " .. bad[i])
	end
	T.eq(#bad, 0, "unreachable waypoints")
end)

T.test("players can reach every product spawn", function()
	local seen = flood(gridFor(1.2), layout.playerSpawns[1].p)
	local spawnRoot = R.workspace:FindFirstChild("ProductSpawns")
	local bad, total = 0, 0
	local examples = {}
	for _, anchor in spawnRoot:GetChildren() do
		for _, attachment in anchor:GetChildren() do
			total += 1
			-- a product is reachable when the player can stand within ~6 studs
			if not reachable(seen, attachment.CFrame.p, 6) then
				bad += 1
				if #examples < 10 then
					table.insert(examples, anchor.Name .. " " .. tostring(attachment.CFrame.p))
				end
			end
		end
	end
	for _, e in examples do
		print("    unreachable product spawn: " .. e)
	end
	print(string.format("    %d / %d product spawns reachable", total - bad, total))
	T.eq(bad, 0, "unreachable product spawns")
end)

T.test("batteries and interactables are reachable", function()
	local seen = flood(gridFor(1.2), layout.playerSpawns[1].p)
	for _, cf in layout.batterySpawns do
		T.ok(reachable(seen, cf.p, 4), "battery " .. tostring(cf.p))
	end
	T.ok(reachable(seen, layout.clockOut.Position, 6), "clock out")
	T.ok(reachable(seen, layout.breaker.Position, 6), "breaker")
	for _, spot in layout.hideSpots do
		T.ok(reachable(seen, spot:FindFirstChild("Exit").Position, 3), "hide spot " .. spot.Name)
	end
end)

T.test("layout variation (night delivery): seeded, validated, never cuts off a product, waypoint or exit", function()
	local MapVariation = requireModule(World:FindFirstChild("MapVariation"))
	local started = os.clock()
	local boxes = MapVariation.collectBoxes(storeRoot)
	local req = MapVariation.requirements(layout, R.workspace:FindFirstChild("ProductSpawns"))
	T.ok(#req.playerPoints > 50 and #req.monsterPoints > 20, "real key points: " .. #req.playerPoints .. " / " .. #req.monsterPoints)
	local candidates = MapVariation.candidates(layout)
	local kept, log = MapVariation.plan(777, candidates, boxes, req, 6, nil)
	local ms = (os.clock() - started) * 1000
	print(string.format("    night delivery: %d stacks kept of %d candidates, %d checks, %.0f ms", #kept, #candidates, #log, ms))
	T.ok(#kept >= 2, "the variation really changes the store")
	local again = MapVariation.plan(777, candidates, boxes, req, 6, nil)
	T.eq(#again, #kept)
	for i, c in kept do
		T.ok((c.center - again[i].center).Magnitude < 1e-6, "same seed = same layout")
	end
	local other = MapVariation.plan(778, candidates, boxes, req, 6, nil)
	local differs = #other ~= #kept
	for i, c in other do
		if not kept[i] or (c.center - kept[i].center).Magnitude > 1e-6 then
			differs = true
		end
	end
	T.ok(differs, "another seed = another layout")
	-- independent re-check with the test's own grid: everything still reachable
	local extra = {}
	for _, c in kept do
		local half = c.size / 2
		table.insert(extra, { lo = c.center - half, hi = c.center + half })
	end
	local base = MapVariation.baseline(boxes, req)
	T.ok((MapVariation.valid(base, req, extra)), "validated layout stays connected")
	-- four walls boxing in the crew spawn: each alone is harmless, the one
	-- that would close the ring is always rejected
	local spawn = layout.playerSpawns[1].Position
	local ring = {
		{ center = spawn + R.Vector3.new(0, 2, -10), size = R.Vector3.new(24, 4, 2), yaw = 0 },
		{ center = spawn + R.Vector3.new(0, 2, 10), size = R.Vector3.new(24, 4, 2), yaw = 0 },
		{ center = spawn + R.Vector3.new(-12, 2, 0), size = R.Vector3.new(2, 4, 22), yaw = 0 },
		{ center = spawn + R.Vector3.new(12, 2, 0), size = R.Vector3.new(2, 4, 22), yaw = 0 },
	}
	local placed = MapVariation.plan(1, ring, {}, { playerStart = spawn, monsterStart = spawn, playerPoints = { { position = spawn + R.Vector3.new(60, 0, 0), slack = 2 } }, monsterPoints = {}, playerRadius = 1.2, monsterRadius = 2.2 }, 4, nil)
	T.ok(#placed < 4, "the ring is never closed: " .. #placed .. " walls")
	T.ok(ms < 20000, "bounded generation time")
end)

local failures = T.summary()
if failures > 0 then
	error("world tests failed")
end
