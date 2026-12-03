--!strict
-- SupermarketBuilder: generates the 1000 x 1000 stud night-time supermarket.
--
-- Layout (top view, X east, Z south):
--
--   z=-500 +-------------------------------+------------------+
--          |        WAREHOUSE (racks,       |  BACK ROOMS      |
--          |        loading docks, fog)     |  receiving/prep  |
--   z=-200 +----+--------------------------+-+----+-----------+
--          |COLD|  meat & deli / bakery wall  |    | STAFF WING |
--          |WING|  frozen  |  16 aisles x 4   | C1 | rooms + C2 |
--          |    |  dairy   |  rows of shelves | O  | (dark      |
--          |    |  produce |  promo area      | R  | corridors) |
--   z=400  +----+  checkouts (13 lanes)       | R  |            |
--          |WC  |  entrance, cart corral      |    |            |
--   z=500  +----+-----------------------------+----+------------+
--        x=-500 -440                         260               500
--
-- Returns a Layout table consumed by the gameplay services.

local Builder = require(script.Parent.Builder)
local Props = require(script.Parent.Props)
local RoomDressing = require(script.Parent.RoomDressing)
local MaterialPass = require(script.Parent.MaterialPass)
local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local MapLayout = require(Shared.Config.MapLayout)
local GameConfig = require(Shared.Config.GameConfig)
local ProductConfig = require(Shared.Config.ProductConfig)

local SupermarketBuilder = {}

export type Layout = {
	root: Folder,
	doors: { Model },
	shutters: { Model },
	hideSpots: { Model },
	waypoints: { { position: Vector3, zone: string } },
	cartSpawns: { CFrame },
	playerSpawns: { CFrame },
	monsterSpawns: { CFrame },
	batterySpawns: { CFrame },
	clockOut: BasePart,
	breaker: BasePart,
	alarmPositions: { Vector3 },
	storagePositions: { Vector3 },
	canStacks: { Model },
	glassPatches: { BasePart },
	registers: { Model },
	noteSpawns: { CFrame },
	puddles: { BasePart },
	lightFixtures: { BasePart },
	spawnCount: number,
}

local H = MapLayout.WallHeight
local Y_WAYPOINT = 3

local COLORS = {
	SalesWall = Color3.fromRGB(196, 200, 198),
	StaffWall = Color3.fromRGB(150, 140, 120),
	ColdWall = Color3.fromRGB(175, 190, 200),
	WarehouseWall = Color3.fromRGB(110, 110, 108),
	Exterior = Color3.fromRGB(90, 85, 80),
	Tile = Color3.fromRGB(200, 198, 190),
	TileDark = Color3.fromRGB(150, 148, 142),
	StaffFloor = Color3.fromRGB(120, 110, 95),
	Ceiling = Color3.fromRGB(45, 45, 48),
	Store = Color3.fromRGB(205, 220, 240),
	Cold = Color3.fromRGB(170, 210, 255),
	Sodium = Color3.fromRGB(255, 170, 90),
	Staff = Color3.fromRGB(235, 225, 200),
}

function SupermarketBuilder.build(): Layout
	local existing = workspace:FindFirstChild("Supermarket")
	if existing then
		existing:Destroy()
	end
	local root = Builder.folder("Supermarket", workspace)
	local structure = Builder.folder("Structure", root)
	local fixtures = Builder.folder("Fixtures", root)
	local lights = Builder.folder("Lights", root)
	local doorsFolder = Builder.folder("Doors", root)
	local hideFolder = Builder.folder("HideSpots", root)
	local hazardFolder = Builder.folder("Hazards", root)
	local decor = Builder.folder("Decor", root)
	local interactables = Builder.folder("Interactables", root)

	-- ProductSpawns: one invisible anchor part per department holding Attachments
	local oldSpawns = workspace:FindFirstChild("ProductSpawns")
	if oldSpawns then
		oldSpawns:Destroy()
	end
	local spawnRoot = Builder.folder("ProductSpawns", workspace)
	local spawnAnchors: { [string]: BasePart } = {}
	local spawnCount = 0
	local function spawnSink(dept: string, cf: CFrame)
		local anchor = spawnAnchors[dept]
		if not anchor then
			anchor = Builder.part({ Name = dept, Size = Vector3.one, CFrame = CFrame.identity, Transparency = 1, CanCollide = false, CanQuery = false, Parent = spawnRoot })
			anchor.CastShadow = false
			spawnAnchors[dept] = anchor
		end
		local attachment = Instance.new("Attachment")
		attachment.Name = "Spawn"
		attachment.CFrame = cf
		attachment.Parent = anchor
		spawnCount += 1
	end

	local layout: Layout = {
		root = root,
		doors = {},
		shutters = {},
		hideSpots = {},
		waypoints = {},
		cartSpawns = {},
		playerSpawns = {},
		monsterSpawns = {},
		batterySpawns = {},
		clockOut = nil :: any,
		breaker = nil :: any,
		alarmPositions = {},
		storagePositions = {},
		canStacks = {},
		glassPatches = {},
		registers = {},
		noteSpawns = {},
		puddles = {},
		lightFixtures = {},
		spawnCount = 0,
	}

	local rng = Builder.random()

	local function waypoint(x: number, z: number, zone: string)
		table.insert(layout.waypoints, { position = Vector3.new(x, Y_WAYPOINT, z), zone = zone })
	end

	local function wallX(z: number, x1: number, x2: number, openings: { Builder.Opening }?, color: Color3?, material: Enum.Material?)
		Builder.wall("X", z, x1, x2, { height = H, thickness = 2, color = color or COLORS.SalesWall, material = material, parent = structure, openings = openings })
	end
	local function wallZ(x: number, z1: number, z2: number, openings: { Builder.Opening }?, color: Color3?, material: Enum.Material?)
		Builder.wall("Z", x, z1, z2, { height = H, thickness = 2, color = color or COLORS.SalesWall, material = material, parent = structure, openings = openings })
	end

	-- door helper: axis of the wall, fixed coordinate, position along the wall
	local function door(axis: string, fixed: number, at: number, width: number, label: string?, color: Color3?): Model
		local cf = if axis == "X" then CFrame.new(at, 0, fixed) else CFrame.new(fixed, 0, at) * CFrame.Angles(0, math.pi / 2, 0)
		local model = Props.door(doorsFolder, cf, width, 10, label, color)
		table.insert(layout.doors, model)
		return model
	end
	-- sealsWarehouse: closed in Chapter 1 (the warehouse is a later chapter);
	-- sealOnly: only used for that seal, never by the random "closed passages"
	local function shutter(axis: string, fixed: number, at: number, width: number, height: number, sealsWarehouse: boolean?, sealOnly: boolean?, offset: number?)
		local cf = if axis == "X" then CFrame.new(at, 0, fixed) else CFrame.new(fixed, 0, at) * CFrame.Angles(0, math.pi / 2, 0)
		cf *= CFrame.new(0, 0, offset or 0)
		local model = Props.shutter(structure, cf, width, height)
		model:SetAttribute("SealsWarehouse", sealsWarehouse == true)
		model:SetAttribute("SealOnly", sealOnly == true)
		table.insert(layout.shutters, model)
	end
	local function exitSign(position: Vector3, yaw: number)
		local sign = Builder.decor({ Name = "ExitSign", Size = Vector3.new(2.4, 0.9, 0.25), CFrame = CFrame.new(position) * CFrame.Angles(0, yaw, 0), Color = Color3.fromRGB(40, 200, 90), Material = Enum.Material.Neon, Parent = decor })
		Builder.surfaceText(sign, Enum.NormalId.Front, "EXIT", { color = Color3.new(1, 1, 1) })
		Builder.surfaceText(sign, Enum.NormalId.Back, "EXIT", { color = Color3.new(1, 1, 1) })
	end
	local function fixture(x: number, z: number, withLight: boolean, color: Color3?, range: number?, brightness: number?, y: number?)
		local f = Props.ceilingLight(lights, Vector3.new(x, y or (H - 0.6), z), withLight, color, range, brightness)
		table.insert(layout.lightFixtures, f)
		return f
	end

	----------------------------------------------------------------------
	-- Floors, ceiling, exterior shell
	----------------------------------------------------------------------
	Builder.floor(-900, -900, 900, 900, -0.3, Color3.fromRGB(30, 30, 32), Enum.Material.Asphalt, structure, "OutsideGround")
	Builder.floor(-500, -500, 500, 500, 0, Color3.fromRGB(120, 120, 118), Enum.Material.Concrete, structure, "BaseFloor")
	Builder.floor(-440, -200, 260, 500, 0.05, COLORS.Tile, Enum.Material.CeramicTiles, structure, "SalesFloor")
	-- darker tile "path" around the racetrack aisle
	Builder.floor(-440, 238, 260, 328, 0.07, COLORS.TileDark, Enum.Material.CeramicTiles, structure, "PromoFloor")
	Builder.floor(260, -200, 500, 500, 0.05, COLORS.StaffFloor, Enum.Material.Carpet, structure, "StaffFloor")
	Builder.floor(260, -200, 280, 500, 0.08, Color3.fromRGB(90, 88, 82), Enum.Material.SmoothPlastic, structure, "Corridor1Floor")
	Builder.floor(380, -200, 396, 500, 0.08, Color3.fromRGB(90, 88, 82), Enum.Material.SmoothPlastic, structure, "Corridor2Floor")
	Builder.floor(-500, -200, -440, 400, 0.05, Color3.fromRGB(150, 160, 165), Enum.Material.DiamondPlate, structure, "ColdFloor")
	Builder.floor(-500, 400, -440, 500, 0.05, Color3.fromRGB(220, 220, 215), Enum.Material.Marble, structure, "RestroomFloor")
	Builder.floor(200, -500, 500, -200, 0.05, Color3.fromRGB(140, 140, 135), Enum.Material.Slate, structure, "BackRoomFloor")
	Builder.part({ Name = "Ceiling", Size = Vector3.new(1004, 1, 1004), Position = Vector3.new(0, H + 0.5, 0), Color = COLORS.Ceiling, Material = Enum.Material.Concrete, Parent = structure, CastShadow = false })
	-- roof slab above (blocks the sky completely)
	Builder.part({ Name = "Roof", Size = Vector3.new(1010, 2, 1010), Position = Vector3.new(0, H + 2, 0), Color = Color3.fromRGB(35, 35, 35), Material = Enum.Material.Concrete, Parent = structure, CastShadow = false })

	-- exterior walls
	wallX(-500, -501, 501, nil, COLORS.Exterior, Enum.Material.Brick)
	wallZ(-500, -500, 500, nil, COLORS.Exterior, Enum.Material.Brick)
	wallZ(500, -500, 500, nil, COLORS.Exterior, Enum.Material.Brick)
	-- storefront: big window openings filled with glass
	local storefront = { { at = -300, width = 120, height = 15 }, { at = 0, width = 70, height = 15 }, { at = 140, width = 100, height = 15 } }
	wallX(500, -501, 501, storefront, COLORS.Exterior, Enum.Material.Brick)
	for _, w in storefront do
		Builder.part({ Name = "Window", Size = Vector3.new(w.width, 15, 0.6), Position = Vector3.new(w.at, 7.5, 500), Color = Color3.fromRGB(30, 40, 50), Material = Enum.Material.Glass, Transparency = 0.55, Reflectance = 0.25, Parent = structure })
		for m = -w.width / 2, w.width / 2, 10 do
			Builder.decor({ Name = "Mullion", Size = Vector3.new(0.5, 15, 0.8), Position = Vector3.new(w.at + m, 7.5, 500), Color = Color3.fromRGB(40, 40, 42), Material = Enum.Material.Metal, Parent = structure })
		end
	end
	-- "CLOSED" vinyl on the entrance glass
	local closed = Builder.decor({ Name = "ClosedSign", Size = Vector3.new(12, 3, 0.1), Position = Vector3.new(0, 7, 499.5), Color = Color3.new(0, 0, 0), Transparency = 1, Parent = decor })
	Builder.surfaceText(closed, Enum.NormalId.Back, "SORRY, WE'RE CLOSED", { color = Color3.fromRGB(220, 50, 50), font = Enum.Font.GothamBlack })

	----------------------------------------------------------------------
	-- Interior partition walls (with door openings)
	----------------------------------------------------------------------
	-- north partition: warehouse / back rooms vs. sales floor / wings
	wallX(-200, -500, 500, {
		{ at = -450, width = 10, height = 10 }, -- cold corridor -> warehouse
		{ at = -300, width = 14, height = 12 }, -- sales -> warehouse (shutter)
		{ at = 0, width = 18, height = 13 }, -- main double doors (always open, strip curtain)
		{ at = 150, width = 12, height = 12 }, -- sales -> warehouse (shutter)
		{ at = 270, width = 10, height = 10 }, -- corridor 1 -> bakery prep
		{ at = 388, width = 10, height = 10 }, -- corridor 2 -> compactor room
	})
	-- west wing wall
	wallZ(-440, -200, 500, {
		{ at = -100, width = 14, height = 12 },
		{ at = 150, width = 14, height = 12 },
		{ at = 450, width = 10, height = 10 },
	})
	-- east wing wall
	wallZ(260, -200, 500, {
		{ at = -120, width = 10, height = 10 },
		{ at = 100, width = 10, height = 10 },
		{ at = 300, width = 10, height = 10 },
		{ at = 440, width = 10, height = 10 },
	}, COLORS.SalesWall)

	-- strip curtain on the main warehouse doors
	for i = -8, 8, 1.2 do
		Builder.decor({ Name = "StripCurtain", Size = Vector3.new(1.1, 12.6, 0.08), Position = Vector3.new(i, 6.5, -200), Color = Color3.fromRGB(200, 220, 230), Material = Enum.Material.Plastic, Transparency = 0.55, Parent = decor })
	end
	Props.wallSign(decor, CFrame.new(0, 15, -198.8), Vector2.new(16, 2.2), "EMPLOYEES ONLY", Color3.new(1, 1, 1), Color3.fromRGB(140, 25, 25))
	-- shutters for "closed passages" events
	shutter("X", -200, -300, 14, 12, true)
	shutter("X", -200, 150, 12, 12, true)
	shutter("X", -200, 0, 18, 13, true, true)
	shutter("X", -200, -450, 10, 10, true, true, 1.4)
	shutter("Z", 200, -440, 10, 10, true, true, 1.4)
	shutter("Z", 200, -260, 10, 10, true, true, 1.4)
	shutter("Z", -440, -100, 14, 12)
	shutter("Z", -440, 150, 14, 12)
	exitSign(Vector3.new(0, 14.2, -198.6), 0)

	----------------------------------------------------------------------
	-- SALES FLOOR
	----------------------------------------------------------------------
	-- Meat & deli counters + bakery cases along the north wall
	local function northCases(x1: number, x2: number, dept: string, header: Color3)
		local width = 20
		local x = x1 + width / 2
		while x + width / 2 <= x2 do
			local pos = Vector3.new(x, 0, -196.5)
			Props.fridge(fixtures, CFrame.lookAt(pos, Vector3.new(x, 0, 0)), width, dept, spawnSink, header)
			x += width
		end
	end
	northCases(-430, -310, "Meat", Color3.fromRGB(255, 120, 110))
	northCases(-288, -20, "Meat", Color3.fromRGB(255, 120, 110))
	northCases(15, 135, "Bakery", Color3.fromRGB(255, 200, 120))
	northCases(162, 256, "Bakery", Color3.fromRGB(255, 200, 120))
	Props.wallSign(decor, CFrame.new(-230, 15, -198.8), Vector2.new(40, 5), "MEAT  &  DELI", Color3.fromRGB(240, 80, 70))
	Props.wallSign(decor, CFrame.new(90, 15, -198.8), Vector2.new(30, 5), "BAKERY", Color3.fromRGB(240, 190, 110))

	-- Dairy / cold drinks along the west wall
	local function westCases(z1: number, z2: number, dept: string)
		local width = 20
		local z = z1 + width / 2
		while z + width / 2 <= z2 do
			local pos = Vector3.new(-436.5, 0, z)
			Props.fridge(fixtures, CFrame.lookAt(pos, Vector3.new(0, 0, z)), width, dept, spawnSink, Color3.fromRGB(140, 200, 255))
			z += width
		end
	end
	westCases(-190, -110, "Dairy")
	westCases(-90, 140, "Dairy")
	westCases(160, 320, "Drinks")
	Props.wallSign(decor, CFrame.new(-438.8, 15, 20) * CFrame.Angles(0, math.pi / 2, 0), Vector2.new(30, 5), "DAIRY", Color3.fromRGB(120, 180, 255))
	Props.wallSign(decor, CFrame.new(-438.8, 15, 240) * CFrame.Angles(0, math.pi / 2, 0), Vector2.new(30, 5), "COLD DRINKS", Color3.fromRGB(120, 180, 255))

	-- Frozen chest freezers
	for _, x in { -398, -362 } do
		local z = -150
		while z + 30 <= 120 do
			Props.chestFreezer(fixtures, CFrame.new(x, 0, z + 15), 30, "Frozen", spawnSink)
			z += 40
		end
	end
	Props.hangingSign(decor, Vector3.new(-380, 16, -20), "FROZEN FOODS", math.pi / 2, Color3.fromRGB(60, 120, 220))
	for z = -150, 120, 45 do
		waypoint(-417, z, "SalesFloor")
		waypoint(-380, z, "SalesFloor")
		waypoint(-344, z, "SalesFloor")
	end

	-- Produce
	for _, x in { -310, -285, -260, -235 } do
		for _, z in { 200, 230, 260, 290 } do
			Props.produceStand(fixtures, CFrame.new(x, 0, z) * CFrame.Angles(0, if rng:NextNumber() < 0.5 then 0 else math.pi, 0), spawnSink)
		end
	end
	Props.hangingSign(decor, Vector3.new(-272, 16, 245), "FRESH PRODUCE", 0, Color3.fromRGB(80, 170, 70))
	-- produce gets a dark wooden "market" floor (slightly noisier!) and striped awnings
	Builder.floor(-330, 186, -206, 318, 0.09, Color3.fromRGB(78, 56, 38), Enum.Material.WoodPlanks, structure, "ProduceFloor")
	Props.awning(decor, CFrame.new(-268, 10.5, 186) * CFrame.Angles(0, math.pi, 0), 120, Color3.fromRGB(60, 130, 60))
	Props.awning(decor, CFrame.new(-268, 10.5, 318), 120, Color3.fromRGB(60, 130, 60))
	local chalk = Builder.decor({ Name = "Chalkboard", Size = Vector3.new(5, 3.5, 0.3), CFrame = CFrame.new(-215, 4, 300) * CFrame.Angles(0, -math.pi / 2, math.rad(-8)), Color = Color3.fromRGB(30, 38, 32), Parent = decor })
	Builder.surfaceText(chalk, Enum.NormalId.Front, "FRESH TODAY\napples · bananas\n(please don't\nleave at night)", { color = Color3.fromRGB(230, 230, 220), font = Enum.Font.SpecialElite, light = 1 })
	for _, x in { -322, -297, -272, -247, -222 } do
		waypoint(x, 215, "SalesFloor")
		waypoint(x, 275, "SalesFloor")
	end

	-- Aisles: 16 shelves x 4 rows
	local shelfDepartments = { "Grains", "Grains", "Grains", "Canned", "Canned", "Canned", "Snacks", "Snacks", "Snacks", "Drinks", "Drinks", "Drinks", "Bakery", "Bakery", "Household", "Household" }
	local rows = { -120, -20, 85, 190 }
	local shelfX: { number } = {}
	for i = 1, 16 do
		shelfX[i] = -175 + (i - 1) * 26
	end
	for i, x in shelfX do
		local dept = shelfDepartments[i]
		local hasSpawns = ProductConfig.ByDepartment[dept] ~= nil
		for _, z in rows do
			Props.shelf(fixtures, CFrame.new(x, 0, z), 80, dept, if hasSpawns then spawnSink else nil)
		end
	end
	-- end caps on the aisle ends (skip the ends that hold can-stack hazards)
	local hazardEnds = { { 2, -77 }, { 6, -77 }, { 11, -77 }, { 4, 42 }, { 9, 42 }, { 14, 42 }, { 3, 233 }, { 8, 233 }, { 13, 233 } }
	local promoLabels = { "2 FOR 1", "SALE", "NEW!", "-30%", "STOCK UP", "BEST PRICE" }
	for i, x in shelfX do
		if i % 2 == 1 then
			for _, z in rows do
				for _, sideZ in { -1, 1 } do
					local endZ = z + sideZ * 41.5 -- endcap back sits flush against the shelf end post (no coplanar faces)
					local blocked = false
					for _, h in hazardEnds do
						if h[1] == i and math.abs(h[2] - endZ) < 4 then
							blocked = true
						end
					end
					if not blocked then
						Props.endcap(fixtures, CFrame.lookAt(Vector3.new(x, 0, endZ), Vector3.new(x, 0, endZ + sideZ)), shelfDepartments[i], promoLabels[rng:NextInteger(1, #promoLabels)])
					end
				end
			end
		end
	end
	-- aisle signs (above the aisles, between shelves)
	for i = 1, 15 do
		local x = (shelfX[i] + shelfX[i + 1]) / 2
		local dept = shelfDepartments[i]
		local label = string.format("AISLE %d  ·  %s", i, ProductConfig.DepartmentNames[dept] or "HOUSEHOLD")
		Props.hangingSign(decor, Vector3.new(x, 16, -20), label, math.pi / 2)
		Props.hangingSign(decor, Vector3.new(x, 16, 190), label, math.pi / 2)
	end
	-- restock dollies parked at a few aisle ends (beside, not in, the cross aisle)
	for _, entry in { { 3, -120, 1 }, { 7, 85, -1 }, { 12, -20, 1 }, { 15, 190, -1 } } do
		local x = shelfX[entry[1]] + 6.5
		local z = entry[2] + entry[3] * 36
		Props.restockBoxes(decor, CFrame.new(x, 0, z) * CFrame.Angles(0, rng:NextNumber(-0.2, 0.2), 0), shelfDepartments[entry[1]])
	end
	-- monster waypoints through aisles and cross aisles
	for i = 0, 16 do
		local x = if i == 0 then shelfX[1] - 13 elseif i == 16 then shelfX[16] + 13 else (shelfX[i] + shelfX[i + 1]) / 2
		for _, z in rows do
			waypoint(x, z, "SalesFloor")
		end
	end
	for _, z in { -175, -70, 32, 138, 240, 300 } do
		for x = -200, 240, 55 do
			waypoint(x, z, "SalesFloor")
		end
	end

	-- Can stack hazards on aisle end caps
	local function canStack(position: Vector3)
		local model = Builder.model("CanStack", hazardFolder)
		local rowsOfCans = { 4, 3, 2, 1 }
		local y = 0.55
		for _, count in rowsOfCans do
			for c = 1, count do
				local offset = (c - (count + 1) / 2) * 1.05
				Builder.part({
					Name = "Can",
					Shape = Enum.PartType.Cylinder,
					Size = Vector3.new(1.1, 1, 1),
					CFrame = CFrame.new(position + Vector3.new(offset, y, 0)) * CFrame.Angles(0, 0, math.pi / 2),
					Color = Builder.pick({ Color3.fromRGB(180, 40, 40), Color3.fromRGB(220, 120, 40), Color3.fromRGB(200, 200, 200) }),
					Material = Enum.Material.Foil,
					CanQuery = false,
					Parent = model,
				})
			end
			y += 1.1
		end
		local trigger = Builder.part({ Name = "Trigger", Size = Vector3.new(6, 5, 4), Position = position + Vector3.new(0, 2.5, 0), Transparency = 1, CanCollide = false, CanQuery = false, CanTouch = true, Parent = model })
		trigger.CastShadow = false
		model.PrimaryPart = trigger
		Builder.tag(model, "CanStack")
		table.insert(layout.canStacks, model)
	end
	for _, entry in { { 2, -77 }, { 6, -77 }, { 11, -77 }, { 4, 42 }, { 9, 42 }, { 14, 42 }, { 3, 233 }, { 8, 233 }, { 13, 233 } } do
		canStack(Vector3.new(shelfX[entry[1]], 0.05, entry[2]))
	end

	-- Glass shards and puddles (noise traps)
	for _ = 1, 12 do
		local i = rng:NextInteger(1, 15)
		local x = (shelfX[i] + shelfX[i + 1]) / 2 + rng:NextNumber(-4, 4)
		local z = Builder.pick(rows) + rng:NextNumber(-30, 30)
		local patch = Builder.part({ Name = "GlassShards", Size = Vector3.new(4, 0.6, 4), Position = Vector3.new(x, 0.35, z), Transparency = 1, CanCollide = false, CanQuery = false, CanTouch = true, Parent = hazardFolder })
		patch.CastShadow = false
		for _ = 1, 6 do
			Builder.decor({ Name = "Shard", Size = Vector3.new(rng:NextNumber(0.2, 0.6), 0.05, rng:NextNumber(0.2, 0.7)), CFrame = CFrame.new(x + rng:NextNumber(-1.8, 1.8), 0.1, z + rng:NextNumber(-1.8, 1.8)) * CFrame.Angles(0, rng:NextNumber(0, 6.28), 0), Color = Color3.fromRGB(200, 230, 235), Material = Enum.Material.Glass, Transparency = 0.3, Reflectance = 0.4, Parent = patch })
		end
		Builder.tag(patch, "GlassShards")
		table.insert(layout.glassPatches, patch)
	end
	for _, pos in { Vector3.new(-417, 0, -60), Vector3.new(-417, 0, 60), Vector3.new(-380, 0, 140), Vector3.new(-455, 0, 0), Vector3.new(-450, 0, 220), Vector3.new(-200, 0, -175) } do
		local puddle = Builder.part({ Name = "Puddle", Size = Vector3.new(6, 0.08, 5), Position = pos + Vector3.new(0, 0.12, 0), Color = Color3.fromRGB(60, 80, 90), Material = Enum.Material.Glass, Transparency = 0.45, Reflectance = 0.5, CanCollide = false, CanQuery = false, CanTouch = true, Parent = hazardFolder })
		Builder.tag(puddle, "Puddle")
		table.insert(layout.puddles, puddle)
		Props.wetFloorSign(decor, CFrame.new(pos + Vector3.new(3.4, 0.05, 0)) * CFrame.Angles(0, rng:NextNumber(0, 3), 0))
	end

	-- department identity: coloured tile backsplashes above the counters / coolers
	Builder.decor({ Name = "ButcherTiles", Size = Vector3.new(410, 3.2, 0.15), Position = Vector3.new(-225, 11.8, -198.9), Color = Color3.fromRGB(140, 35, 35), Material = Enum.Material.CeramicTiles, Parent = decor })
	Builder.decor({ Name = "BakeryTiles", Size = Vector3.new(240, 3.2, 0.15), Position = Vector3.new(135, 11.8, -198.9), Color = Color3.fromRGB(150, 105, 60), Material = Enum.Material.CeramicTiles, Parent = decor })
	Builder.decor({ Name = "DairyTiles", Size = Vector3.new(0.15, 3.2, 510), Position = Vector3.new(-438.9, 11.8, 65), Color = Color3.fromRGB(60, 95, 150), Material = Enum.Material.CeramicTiles, Parent = decor })
	-- frost creeping out of the freezer islands
	for _, pos in { Vector3.new(-380, 0.11, -100), Vector3.new(-380, 0.11, 0), Vector3.new(-380, 0.11, 90) } do
		Builder.decor({ Name = "Frost", Size = Vector3.new(14, 0.04, 9), CFrame = CFrame.new(pos) * CFrame.Angles(0, rng:NextNumber(0, 3), 0), Color = Color3.fromRGB(210, 230, 245), Material = Enum.Material.Ice, Transparency = 0.4, Parent = decor })
	end
	-- exposed ventilation ducts under the ceiling
	-- (over shelf spines - x 70 used to hang right under an aisle light row)
	for _, x in { -330, -123, 85, 215 } do
		Builder.decor({ Name = "Duct", Shape = Enum.PartType.Cylinder, Size = Vector3.new(520, 3, 3), CFrame = CFrame.new(x, 23.6, 65) * CFrame.Angles(0, math.pi / 2, 0), Color = Color3.fromRGB(120, 122, 125), Material = Enum.Material.Metal, Parent = decor })
	end

	-- environmental story: an abandoned stocking run in aisle 8 and what happened next
	Props.stockingCart(decor, CFrame.new(25, 0, 110), true)
	for i = 0, 46 do
		local z = 106 - i * 6
		local x = 20 + math.sin(i * 0.7) * 1.5
		if z < -172 then
			x = 20 - (-172 - z) * 0.9 -- turns toward the stockroom doors
		end
		Builder.decor({ Name = "DragMark", Size = Vector3.new(rng:NextNumber(0.4, 1.1), 0.03, rng:NextNumber(1.5, 3)), CFrame = CFrame.new(x, 0.1, z) * CFrame.Angles(0, rng:NextNumber(-0.3, 0.3), 0), Color = Color3.fromRGB(70, 8, 10), Material = Enum.Material.SmoothPlastic, Transparency = rng:NextNumber(0.1, 0.5), Parent = decor })
	end
	Props.noticeBoard(decor, CFrame.new(60, 7, 498.8) * CFrame.Angles(0, math.pi, 0), {
		"MISSING\nDale R.\nnight stocker\nlast seen: aisle 8",
		"NIGHT CREW:\nkeep it QUIET\nafter 1 AM",
		"EMPLOYEE OF\nTHE MONTH:\n(photo removed)",
		"LOST & FOUND\n1 name tag:\n\"HERE TO HELP\"",
		"Stockroom:\nNEVER alone.\n- mgmt",
		"Meat locker\ndoor sticks.\ndo not slam",
	})
	-- claw marks next to the staff door
	for i = 0, 3 do
		Builder.decor({ Name = "Scratch", Size = Vector3.new(0.05, 3.2, 0.12), CFrame = CFrame.new(258.9, 7 + i * 0.2, -127.5 + i * 0.5) * CFrame.Angles(math.rad(18), 0, 0), Color = Color3.fromRGB(40, 30, 28), Parent = decor })
	end

	-- front end life: bins between lanes, one lane out of order, time cards by the clock
	for k = 1, 12, 3 do
		local x = -380 + (k - 1) * 50 + 25
		Builder.part({ Name = "TrashBin", Shape = Enum.PartType.Cylinder, Size = Vector3.new(3.2, 2.2, 2.2), CFrame = CFrame.new(x, 1.6, 392) * CFrame.Angles(0, 0, math.pi / 2), Color = Color3.fromRGB(55, 58, 60), Material = Enum.Material.Metal, Parent = fixtures })
	end
	local outOfOrder = Builder.decor({ Name = "OutOfOrder", Size = Vector3.new(3, 1.6, 0.1), CFrame = CFrame.new(-80, 5.2, 362) * CFrame.Angles(0, 0, math.rad(-6)), Color = Color3.fromRGB(240, 235, 220), Parent = decor })
	Builder.surfaceText(outOfOrder, Enum.NormalId.Front, "OUT OF ORDER\n- don't use after 1am", { color = Color3.fromRGB(150, 20, 20), font = Enum.Font.SpecialElite, light = 1 })
	Builder.decor({ Name = "TimeCardRack", Size = Vector3.new(3, 4, 0.3), Position = Vector3.new(-55.5, 5, 498.7), Color = Color3.fromRGB(90, 90, 95), Material = Enum.Material.Metal, Parent = decor })
	for i = 0, 5 do
		Builder.decor({ Name = "TimeCard", Size = Vector3.new(0.6, 1, 0.05), Position = Vector3.new(-56.5 + (i % 3) * 0.9, 4.2 + (i // 3) * 1.4, 498.5), Color = if i == 4 then Color3.fromRGB(200, 60, 50) else Color3.fromRGB(230, 225, 210), Parent = decor })
	end
	-- papers in the staff rooms (schedules, write-ups), a knocked-over chair
	for _, pos in { Vector3.new(328, 3.45, 218), Vector3.new(332, 3.45, 222), Vector3.new(305, 3.25, 80), Vector3.new(345, 3.25, 130), Vector3.new(300, 0.07, 255), Vector3.new(450, 0.07, 300) } do
		Builder.decor({ Name = "Paper", Size = Vector3.new(0.9, 0.03, 1.2), CFrame = CFrame.new(pos) * CFrame.Angles(0, rng:NextNumber(0, 6), 0), Color = Color3.fromRGB(235, 232, 220), Parent = decor })
	end
	local fallenChair = Props.chair(decor, CFrame.new(355, 0, 100) * CFrame.Angles(0, 0.8, 0))
	fallenChair:PivotTo(fallenChair:GetPivot() * CFrame.new(0, 0.8, 0) * CFrame.Angles(math.rad(85), 0, 0))
	for _, d in fallenChair:GetDescendants() do
		if d:IsA("BasePart") then
			d.CanCollide = false
		end
	end

	-- Promo area
	local banner = Builder.decor({ Name = "Banner", Size = Vector3.new(60, 6, 0.3), Position = Vector3.new(-90, 19, 330), Color = Color3.fromRGB(150, 25, 30), Parent = decor })
	Builder.surfaceText(banner, Enum.NormalId.Front, "NIGHT SHIFT MARKET · OPEN 24/7", { color = Color3.new(1, 1, 1), font = Enum.Font.GothamBlack })
	Builder.surfaceText(banner, Enum.NormalId.Back, "NIGHT SHIFT MARKET · OPEN 24/7", { color = Color3.new(1, 1, 1), font = Enum.Font.GothamBlack })
	for _, x in { -150, -60, 30, 120, 200 } do
		local bin = Builder.part({ Name = "PromoBin", Size = Vector3.new(8, 3, 8), Position = Vector3.new(x, 1.5, 285), Color = Color3.fromRGB(170, 30, 35), Parent = fixtures })
		Builder.decor({ Name = "Goods", Size = Vector3.new(7, 0.8, 7), Position = bin.Position + Vector3.new(0, 1.8, 0), Color = Builder.pick({ Color3.fromRGB(240, 200, 60), Color3.fromRGB(60, 120, 200), Color3.fromRGB(200, 60, 50) }), Parent = fixtures })
		spawnSink(Builder.pick({ "Snacks", "Canned", "Drinks" }), CFrame.new(bin.Position + Vector3.new(rng:NextNumber(-2, 2), 2.2, rng:NextNumber(-2, 2))))
	end
	table.insert(layout.hideSpots, Props.boxFort(hideFolder, CFrame.new(-190, 0, 310) * CFrame.Angles(0, math.pi, 0), 1))
	table.insert(layout.hideSpots, Props.boxFort(hideFolder, CFrame.new(235, 0, 255) * CFrame.Angles(0, -math.pi / 2, 0), 2))

	----------------------------------------------------------------------
	-- FRONT END: checkouts, service desk, entrance, carts
	----------------------------------------------------------------------
	for k = 1, 13 do
		local x = -380 + (k - 1) * 50
		table.insert(layout.registers, Props.register(fixtures, CFrame.lookAt(Vector3.new(x, 0, 372), Vector3.new(x, 0, 0)), k))
	end
	for x = -410, 240, 55 do
		waypoint(x, 345, "FrontEnd")
		waypoint(x, 420, "FrontEnd")
	end
	-- customer service desk
	local desk = Builder.part({ Name = "ServiceDesk", Size = Vector3.new(60, 4, 5), Position = Vector3.new(-300, 2, 455), Color = Color3.fromRGB(70, 70, 75), Parent = fixtures })
	Builder.decor({ Name = "DeskTop", Size = Vector3.new(60.4, 0.3, 5.4), Position = desk.Position + Vector3.new(0, 2.15, 0), Color = Color3.fromRGB(180, 30, 35), Parent = fixtures })
	Props.wallSign(decor, CFrame.new(-300, 14, 498.8) * CFrame.Angles(0, math.pi, 0), Vector2.new(34, 4), "CUSTOMER SERVICE", Color3.new(1, 1, 1), Color3.fromRGB(140, 25, 25))
	table.insert(layout.hideSpots, Props.locker(hideFolder, CFrame.new(-262, 0, 497.6), 90))

	-- Clock-out terminal (ends the day once the quota is complete)
	local clockBody = Builder.part({ Name = "ClockOutTerminal", Size = Vector3.new(3, 6, 1.6), Position = Vector3.new(-60, 3, 497.8), Color = Color3.fromRGB(35, 35, 40), Material = Enum.Material.Metal, Parent = interactables })
	local clockScreen = Builder.decor({ Name = "Screen", Size = Vector3.new(2.4, 1.6, 0.1), CFrame = CFrame.new(-60, 4.4, 496.95) * CFrame.Angles(0, math.pi, 0), Color = Color3.fromRGB(20, 60, 30), Material = Enum.Material.Neon, Parent = interactables })
	Builder.surfaceText(clockScreen, Enum.NormalId.Front, "CLOCK OUT", { color = Color3.fromRGB(180, 255, 190), font = Enum.Font.Code })
	Props.wallSign(decor, CFrame.new(-60, 9, 498.8) * CFrame.Angles(0, math.pi, 0), Vector2.new(10, 1.6), "TIME CLOCK", Color3.fromRGB(200, 200, 200))
	layout.clockOut = clockBody
	-- light accent: the way out glows faintly green
	Builder.pointLight(clockScreen, 16, 0.9, Color3.fromRGB(120, 255, 150), false)

	-- SAFE ZONE by the exit: floor marking + a sign readable from the store
	do
		local zone = MapLayout.ExitZone
		local cx, cz = (zone.min.X + zone.max.X) / 2, (zone.min.Y + zone.max.Y) / 2
		local sx, sz = zone.max.X - zone.min.X, zone.max.Y - zone.min.Y
		local mat = Builder.decor({ Name = "SafeZoneFloor", Size = Vector3.new(sx, 0.05, sz), Position = Vector3.new(cx, 0.13, cz), Color = Color3.fromRGB(40, 120, 70), Material = Enum.Material.SmoothPlastic, Transparency = 0.55, Parent = decor })
		-- hazard-tape border
		for _, edge in { { Vector3.new(sx, 0.06, 1), Vector3.new(cx, 0.15, zone.min.Y) }, { Vector3.new(1, 0.06, sz), Vector3.new(zone.min.X, 0.15, cz) }, { Vector3.new(1, 0.06, sz), Vector3.new(zone.max.X, 0.15, cz) } } do
			Builder.decor({ Name = "SafeZoneEdge", Size = edge[1], Position = edge[2], Color = Color3.fromRGB(90, 230, 130), Material = Enum.Material.Neon, Parent = decor })
		end
		local post = Builder.decor({ Name = "SafeZoneSign", Size = Vector3.new(1, 1, 1), Position = Vector3.new(cx, 16, zone.min.Y + 2), Transparency = 1, Parent = decor })
		local billboard = Instance.new("BillboardGui")
		billboard.Name = "SafeZoneBillboard"
		billboard.Size = UDim2.fromScale(24, 6)
		billboard.LightInfluence = 0
		billboard.AlwaysOnTop = false
		billboard.MaxDistance = 400
		billboard.Parent = post
		local label = Instance.new("TextLabel")
		label.Name = "Label"
		label.Size = UDim2.fromScale(1, 1)
		label.BackgroundColor3 = Color3.fromRGB(15, 45, 25)
		label.BackgroundTransparency = 0.25
		label.TextColor3 = Color3.fromRGB(140, 255, 170)
		label.Font = Enum.Font.GothamBlack
		label.TextScaled = true
		label.Text = "SAFE ZONE"
		label.Parent = billboard
		local stroke = Instance.new("UIStroke")
		stroke.Color = Color3.fromRGB(90, 230, 130)
		stroke.Thickness = 2
		stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		stroke.Parent = label
		Builder.tag(post, "SafeZoneSign")
		Builder.pointLight(mat, 40, 0.6, Color3.fromRGB(110, 255, 150), false)
	end

	-- player spawns (front of the entrance)
	for i = 1, 6 do
		table.insert(layout.playerSpawns, CFrame.lookAt(Vector3.new(-34 + i * 9.6, 3.5, 450), Vector3.new(-34 + i * 9.6, 3.5, 0)))
	end
	-- hand-basket stacks by the entrance
	for i, x in ipairs({ -42, -36, 36, 42 }) do
		Props.basketStack(decor, CFrame.new(x, 0.05, 482) * CFrame.Angles(0, rng:NextNumber(-0.3, 0.3), 0), 6 + i % 3)
	end
	-- cart corral
	for _, x in { 96, 204 } do
		Builder.part({ Name = "CorralRail", Size = Vector3.new(0.6, 3.5, 30), Position = Vector3.new(x, 1.75, 470), Color = Color3.fromRGB(150, 150, 150), Material = Enum.Material.Metal, Parent = fixtures })
	end
	Props.wallSign(decor, CFrame.new(150, 12, 498.8) * CFrame.Angles(0, math.pi, 0), Vector2.new(16, 2.5), "CARTS", Color3.new(1, 1, 1), Color3.fromRGB(140, 25, 25))
	for i = 1, 7 do
		table.insert(layout.cartSpawns, CFrame.lookAt(Vector3.new(91 + i * 13.5, 0.1, 465), Vector3.new(91 + i * 13.5, 0.1, 0)))
	end
	exitSign(Vector3.new(0, 16.5, 498.6), math.pi)

	----------------------------------------------------------------------
	-- WEST WING: cold storage + restrooms
	----------------------------------------------------------------------
	wallZ(-460, -200, 400, {
		{ at = -120, width = 10, height = 10 },
		{ at = 60, width = 10, height = 10 },
		{ at = 280, width = 10, height = 10 },
	}, COLORS.ColdWall)
	wallX(-30, -500, -460, nil, COLORS.ColdWall)
	wallX(150, -500, -460, nil, COLORS.ColdWall)
	wallX(400, -500, -440, { { at = -450, width = 10, height = 10 } }, COLORS.ColdWall)
	door("Z", -460, -120, 10, "FREEZER", Color3.fromRGB(190, 200, 210))
	door("Z", -460, 60, 10, "MEAT LOCKER", Color3.fromRGB(190, 200, 210))
	door("Z", -460, 280, 10, "COOLER", Color3.fromRGB(190, 200, 210))
	door("X", 400, -450, 10, nil, Color3.fromRGB(150, 160, 170))
	for z = -180, 390, 50 do
		waypoint(-450, z, "ColdWing")
		fixture(-450, z, true, COLORS.Cold, 40, 0.9)
	end
	-- freezer A (frozen stock)
	for z = -190, -45, 18 do
		Props.boxStack(fixtures, CFrame.new(-494, 0, z), rng:NextInteger(2, 4))
		spawnSink("Frozen", CFrame.new(-488, 0.1, z + 6))
	end
	-- frost floor
	Builder.floor(-500, -200, -460, -30, 0.1, Color3.fromRGB(200, 225, 240), Enum.Material.Ice, structure, "FrostFloor")
	waypoint(-480, -120, "ColdWing")
	fixture(-480, -110, true, COLORS.Cold, 32, 0.7)
	-- meat locker with hanging carcasses
	for z = -20, 140, 14 do
		for _, x in { -490, -472 } do
			Builder.decor({ Name = "Hook", Size = Vector3.new(0.2, 4, 0.2), Position = Vector3.new(x, 22, z), Color = Color3.fromRGB(90, 90, 90), Parent = decor })
			Builder.part({ Name = "Carcass", Size = Vector3.new(2.2, 6, 1.4), Position = Vector3.new(x, 17, z), Color = Color3.fromRGB(150, 60, 60), Material = Enum.Material.SmoothPlastic, Parent = decor })
		end
		spawnSink("Meat", CFrame.new(-481, 0.1, z + 7))
	end
	waypoint(-481, 60, "ColdWing")
	fixture(-481, 60, true, Color3.fromRGB(255, 150, 140), 34, 0.6)
	-- dairy cooler back room
	for z = 165, 390, 20 do
		Props.boxStack(fixtures, CFrame.new(-494, 0, z), rng:NextInteger(2, 4))
		spawnSink("Dairy", CFrame.new(-486, 0.1, z + 8))
	end
	table.insert(layout.hideSpots, Props.boxFort(hideFolder, CFrame.new(-478, 0, 360) * CFrame.Angles(0, -math.pi / 2, 0), 3))
	waypoint(-480, 280, "ColdWing")
	fixture(-480, 270, true, COLORS.Cold, 30, 0.6)
	-- restrooms
	for i = 1, 3 do
		table.insert(layout.hideSpots, Props.stall(hideFolder, CFrame.new(-492, 0, 410 + i * 8 + 10) * CFrame.Angles(0, -math.pi / 2, 0), i))
	end
	for i = 1, 3 do
		Builder.part({ Name = "Sink", Size = Vector3.new(3, 3.4, 2.4), Position = Vector3.new(-458 + 0, 1.7, 405 + i * 6), Color = Color3.fromRGB(230, 230, 230), Material = Enum.Material.Marble, Parent = fixtures })
	end
	Builder.decor({ Name = "Mirror", Size = Vector3.new(0.2, 5, 18), Position = Vector3.new(-441.2, 7, 417), Color = Color3.fromRGB(200, 210, 215), Material = Enum.Material.Glass, Reflectance = 0.6, Parent = decor })
	waypoint(-465, 450, "Restrooms")
	fixture(-470, 450, true, COLORS.Store, 30, 0.6)
	Props.wallSign(decor, CFrame.new(-441.2, 13, 450) * CFrame.Angles(0, math.pi / 2, 0), Vector2.new(10, 2), "RESTROOMS", Color3.new(1, 1, 1), Color3.fromRGB(40, 70, 140))

	----------------------------------------------------------------------
	-- EAST WING: staff area (two dark corridors + rooms)
	----------------------------------------------------------------------
	local sw = COLORS.StaffWall
	wallZ(280, -200, 500, {
		{ at = -140, width = 10, height = 10 }, { at = -20, width = 10, height = 10 }, { at = 110, width = 10, height = 10 },
		{ at = 240, width = 10, height = 10 }, { at = 360, width = 10, height = 10 }, { at = 460, width = 10, height = 10 },
	}, sw)
	wallZ(380, -200, 500, { { at = -20, width = 10, height = 10 }, { at = 140, width = 10, height = 10 }, { at = 330, width = 10, height = 10 }, { at = 470, width = 10, height = 10 } }, sw)
	wallZ(396, -200, 500, { { at = -130, width = 10, height = 10 }, { at = 10, width = 10, height = 10 }, { at = 150, width = 10, height = 10 }, { at = 290, width = 10, height = 10 }, { at = 430, width = 10, height = 10 } }, sw)
	for _, z in { -80, 40, 180, 300, 420 } do
		wallX(z, 280, 380, nil, sw)
	end
	for _, z in { -60, 80, 220, 360 } do
		wallX(z, 396, 500, nil, sw)
	end
	-- staff doors from the shop floor (labelled) and room doors
	door("Z", 260, -120, 10, "STAFF ONLY", Color3.fromRGB(120, 60, 55))
	door("Z", 260, 100, 10, "STAFF ONLY", Color3.fromRGB(120, 60, 55))
	door("Z", 260, 440, 10, "STAFF ONLY", Color3.fromRGB(120, 60, 55))
	for _, z in { -140, -20, 240, 360 } do
		door("Z", 280, z, 10)
	end
	for _, z in { 140, 470 } do
		door("Z", 380, z, 10)
	end
	for _, z in { -130, 150, 290 } do
		door("Z", 396, z, 10)
	end
	for z = -180, 490, 40 do
		waypoint(270, z, "StaffWing")
		waypoint(388, z, "StaffWing")
		fixture(270, z, (z // 40) % 2 == 0, COLORS.Staff, 26, 0.55, H - 0.6)
		if (z // 40) % 3 == 0 then
			fixture(388, z, true, COLORS.Staff, 24, 0.45, H - 0.6)
		end
	end
	exitSign(Vector3.new(261.2, 12, 440), math.pi / 2)
	local roomsA = {
		{ name = "ELECTRICAL", z1 = -200, z2 = -80 },
		{ name = "LOCKER ROOM", z1 = -80, z2 = 40 },
		{ name = "BREAK ROOM", z1 = 40, z2 = 180 },
		{ name = "MANAGER", z1 = 180, z2 = 300 },
		{ name = "SECURITY", z1 = 300, z2 = 420 },
		{ name = "JANITOR", z1 = 420, z2 = 500 },
	}
	for _, room in roomsA do
		local cz = (room.z1 + room.z2) / 2
		waypoint(330, cz, "StaffWing")
		fixture(330, cz, true, COLORS.Staff, 40, 0.7, H - 0.6)
		Props.wallSign(decor, CFrame.new(278.8, 12, room.z1 + 14) * CFrame.Angles(0, -math.pi / 2, 0), Vector2.new(9, 1.4), room.name, Color3.new(1, 1, 1), Color3.fromRGB(50, 50, 55))
		table.insert(layout.batterySpawns, CFrame.new(rng:NextNumber(295, 365), 3.4, rng:NextNumber(room.z1 + 15, room.z2 - 15)))
	end
	local roomsB = {
		{ name = "STORAGE", z1 = -200, z2 = -60 },
		{ name = "SERVER ROOM", z1 = -60, z2 = 80 },
		{ name = "TRAINING", z1 = 80, z2 = 220 },
		{ name = "ARCHIVE", z1 = 220, z2 = 360 },
		{ name = "LOUNGE", z1 = 360, z2 = 500 },
	}
	for _, room in roomsB do
		local cz = (room.z1 + room.z2) / 2
		waypoint(448, cz, "StaffWing")
		fixture(448, cz, true, COLORS.Staff, 40, 0.6, H - 0.6)
		table.insert(layout.batterySpawns, CFrame.new(rng:NextNumber(410, 490), 3.4, rng:NextNumber(room.z1 + 15, room.z2 - 15)))
	end
	-- Electrical room: breaker (restores power during outages)
	local breaker = Builder.part({ Name = "BreakerPanel", Size = Vector3.new(6, 7, 1.2), Position = Vector3.new(330, 5, -198.4), Color = Color3.fromRGB(90, 95, 90), Material = Enum.Material.Metal, Parent = interactables })
	Builder.surfaceText(breaker, Enum.NormalId.Back, "MAIN BREAKER", { color = Color3.fromRGB(255, 220, 60), font = Enum.Font.GothamBlack })
	layout.breaker = breaker
	Builder.pointLight(breaker, 14, 0.7, Color3.fromRGB(255, 210, 90), false)
	-- low drifting fog in the warehouse and the cold wing (particles setting)
	for _, data in { { Vector3.new(-300, 1, -350), Vector3.new(300, 1, 260) }, { Vector3.new(0, 1, -380), Vector3.new(300, 1, 220) }, { Vector3.new(-470, 1, 100), Vector3.new(50, 1, 560) } } do
		local emitterPart = Builder.decor({ Name = "FogEmitter", Size = data[2], Position = data[1], Transparency = 1, Parent = decor })
		local fog = Instance.new("ParticleEmitter")
		fog.Rate = 3
		fog.Lifetime = NumberRange.new(12, 18)
		fog.Speed = NumberRange.new(0.2, 0.6)
		fog.Size = NumberSequence.new(16, 26)
		fog.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.35, 0.9), NumberSequenceKeypoint.new(1, 1) })
		fog.Color = ColorSequence.new(Color3.fromRGB(150, 160, 170))
		fog.LightInfluence = 0.8
		fog.Parent = emitterPart
		Builder.tag(fog, "QualityParticles")
	end
	for i = 1, 5 do
		Builder.part({ Name = "Generator", Size = Vector3.new(8, 6, 5), Position = Vector3.new(290 + i * 15, 3, -150), Color = Color3.fromRGB(60, 80, 60), Material = Enum.Material.Metal, Parent = fixtures })
	end
	Props.emergencyLight(lights, Vector3.new(330, 20, -170))
	-- Lockers (hiding spots)
	for i = 1, 8 do
		table.insert(layout.hideSpots, Props.locker(hideFolder, CFrame.new(290 + i * 3, 0, -78.4 + 1.3) * CFrame.Angles(0, math.pi, 0), i))
	end
	Builder.part({ Name = "Bench", Size = Vector3.new(26, 1.6, 2.4), Position = Vector3.new(315, 0.8, -40), Color = Color3.fromRGB(110, 80, 55), Material = Enum.Material.Wood, Parent = fixtures })
	-- Break room
	for _, pos in { Vector3.new(305, 0, 80), Vector3.new(345, 0, 80), Vector3.new(305, 0, 130), Vector3.new(345, 0, 130) } do
		Props.table(fixtures, CFrame.new(pos), 8, 5)
		Props.chair(fixtures, CFrame.new(pos + Vector3.new(0, 0, -4)))
		Props.chair(fixtures, CFrame.new(pos + Vector3.new(0, 0, 4)) * CFrame.Angles(0, math.pi, 0))
	end
	Props.vending(fixtures, CFrame.new(376, 0, 55) * CFrame.Angles(0, -math.pi / 2, 0), Color3.fromRGB(150, 30, 30))
	Props.vending(fixtures, CFrame.new(376, 0, 63) * CFrame.Angles(0, -math.pi / 2, 0), Color3.fromRGB(30, 60, 140))
	-- Manager office
	Props.desk(fixtures, CFrame.new(330, 0, 220))
	for i = 1, 4 do
		Props.cabinet(fixtures, CFrame.new(284 + i * 3, 0, 296))
	end
	-- Security room: wall of CCTV monitors
	for row = 0, 2 do
		for col = 0, 4 do
			local screen = Builder.decor({ Name = "CCTV", Size = Vector3.new(0.3, 2.4, 3.6), Position = Vector3.new(378.6, 6 + row * 2.8, 330 + col * 4), Color = Color3.fromRGB(60, 90, 80), Material = Enum.Material.Neon, Transparency = 0.25, Parent = decor })
			Builder.tag(screen, "FlickerNeon")
		end
	end
	Props.desk(fixtures, CFrame.new(365, 0, 340) * CFrame.Angles(0, -math.pi / 2, 0))
	-- Janitor
	table.insert(layout.hideSpots, Props.locker(hideFolder, CFrame.new(377.7, 0, 440) * CFrame.Angles(0, math.pi / 2, 0), 20))
	Builder.part({ Name = "MopBucket", Size = Vector3.new(2, 2, 2), Position = Vector3.new(300, 1, 470), Color = Color3.fromRGB(230, 200, 40), Parent = fixtures })
	-- Storage (column B)
	for z = -190, -80, 22 do
		Props.boxStack(fixtures, CFrame.new(492, 0, z), rng:NextInteger(2, 4))
		spawnSink("Any", CFrame.new(484, 0.1, z + 8))
	end
	table.insert(layout.hideSpots, Props.boxFort(hideFolder, CFrame.new(430, 0, -100), 4))
	-- Server room
	for z = -45, 65, 14 do
		for _, x in { 430, 470 } do
			Builder.part({ Name = "ServerRack", Size = Vector3.new(4, 9, 6), Position = Vector3.new(x, 4.5, z), Color = Color3.fromRGB(25, 25, 30), Material = Enum.Material.Metal, Parent = fixtures })
			Builder.decor({ Name = "Blink", Size = Vector3.new(0.2, 0.2, 4), Position = Vector3.new(x - 2.05, 6, z), Color = Color3.fromRGB(60, 255, 120), Material = Enum.Material.Neon, Parent = decor, Tags = { "FlickerNeon" } })
		end
	end
	-- Training room
	for r = 0, 3 do
		for c = 0, 4 do
			Props.chair(fixtures, CFrame.new(413 + c * 14, 0, 110 + r * 18))
		end
	end
	-- Archive
	for z = 235, 345, 12 do
		for _, x in { 412, 440, 468 } do
			Props.cabinet(fixtures, CFrame.new(x, 0, z))
		end
	end
	-- Lounge
	Builder.part({ Name = "Couch", Size = Vector3.new(14, 3, 4), Position = Vector3.new(450, 1.5, 480), Color = Color3.fromRGB(70, 40, 40), Material = Enum.Material.Fabric, Parent = fixtures })
	Builder.decor({ Name = "TV", Size = Vector3.new(10, 6, 0.4), Position = Vector3.new(450, 8, 362), Color = Color3.fromRGB(15, 15, 20), Material = Enum.Material.Glass, Parent = decor })
	for i = 1, 2 do
		table.insert(layout.hideSpots, Props.locker(hideFolder, CFrame.new(497.7, 0, 400 + i * 3) * CFrame.Angles(0, math.pi / 2, 0), 30 + i))
	end

	----------------------------------------------------------------------
	-- WAREHOUSE
	----------------------------------------------------------------------
	wallZ(200, -500, -200, { { at = -440, width = 10, height = 10 }, { at = -260, width = 10, height = 10 } }, COLORS.WarehouseWall, Enum.Material.Concrete)
	door("Z", 200, -440, 10, nil, Color3.fromRGB(100, 100, 100))
	door("Z", 200, -260, 10, nil, Color3.fromRGB(100, 100, 100))
	door("X", -200, -450, 10, "COLD STORAGE", Color3.fromRGB(150, 160, 170))
	-- racks
	local rackRows = { -472, -427, -382, -337, -292 }
	local rackXs = { -440, -330, -220, -110, 0, 110 }
	for _, z in rackRows do
		for _, x in rackXs do
			Props.palletRack(fixtures, CFrame.new(x, 0, z), 5, spawnSink)
		end
	end
	for _, z in { -450, -405, -360, -315, -262 } do
		for x = -480, 180, 55 do
			waypoint(x, z, "Warehouse")
		end
	end
	for _, x in { -385, -275, -165, -55, 55, 165 } do
		for _, z in rackRows do
			waypoint(x, z, "Warehouse")
		end
	end
	-- loading docks (closed roll-up doors)
	for i, x in { -400, -250, -100, 50 } do
		Builder.decor({ Name = "DockDoor", Size = Vector3.new(16, 16, 0.4), Position = Vector3.new(x, 8, -498.8), Color = Color3.fromRGB(130, 125, 110), Material = Enum.Material.CorrodedMetal, Parent = decor })
		Props.wallSign(decor, CFrame.new(x, 18, -498.7), Vector2.new(8, 2), "DOCK " .. i, Color3.fromRGB(20, 20, 20), Color3.fromRGB(230, 190, 40))
		for _, side in { -9, 9 } do
			Builder.decor({ Name = "Bumper", Size = Vector3.new(1, 2, 1.2), Position = Vector3.new(x + side, 3, -498.6), Color = Color3.fromRGB(20, 20, 20), Material = Enum.Material.Rubber, Parent = decor })
		end
		table.insert(layout.storagePositions, Vector3.new(x, 4, -490))
	end
	-- staging area
	for i = 1, 10 do
		local x = -470 + i * 60 + rng:NextNumber(-10, 10)
		Props.boxStack(fixtures, CFrame.new(x, 0, -238 + rng:NextNumber(-8, 8)), rng:NextInteger(2, 5))
	end
	for i, pos in { Vector3.new(-420, 0, -250), Vector3.new(-160, 0, -245), Vector3.new(80, 0, -250), Vector3.new(188, 0, -382) } do
		table.insert(layout.hideSpots, Props.boxFort(hideFolder, CFrame.new(pos), 10 + i))
	end
	-- forklift
	local fork = Builder.model("Forklift", decor)
	Builder.part({ Name = "Body", Size = Vector3.new(5, 4, 8), Position = Vector3.new(-60, 2.5, -250), Color = Color3.fromRGB(220, 170, 30), Parent = fork })
	Builder.part({ Name = "Mast", Size = Vector3.new(4, 10, 0.6), Position = Vector3.new(-60, 5, -254.5), Color = Color3.fromRGB(40, 40, 40), Material = Enum.Material.Metal, Parent = fork })
	Builder.decor({ Name = "Cage", Size = Vector3.new(5, 0.3, 5), Position = Vector3.new(-60, 8.5, -249), Color = Color3.fromRGB(40, 40, 40), Parent = fork })
	-- ceiling beams + sodium lamps
	for x = -480, 180, 40 do
		Builder.decor({ Name = "Beam", Size = Vector3.new(1.2, 1.6, 300), Position = Vector3.new(x, H - 1.2, -350), Color = Color3.fromRGB(70, 70, 75), Material = Enum.Material.Metal, Parent = decor })
	end
	for x = -460, 180, 64 do
		for z = -470, -230, 60 do
			local lit = rng:NextNumber() < 0.4
			local lamp = fixture(x, z, lit, COLORS.Sodium, 55, 0.9, H - 4)
			lamp.Size = Vector3.new(2.4, 0.6, 2.4)
		end
	end
	for _, pos in { Vector3.new(-300, 18, -220), Vector3.new(0, 18, -220), Vector3.new(-250, 18, -480), Vector3.new(100, 18, -480) } do
		Props.emergencyLight(lights, pos)
	end
	table.insert(layout.storagePositions, Vector3.new(-200, 4, -330))
	table.insert(layout.storagePositions, Vector3.new(100, 4, -380))
	for i = 1, 6 do
		table.insert(layout.monsterSpawns, CFrame.new(Builder.pick({ -385, -275, -165, -55, 55 }), 6, Builder.pick({ -450, -405, -360, -315 }) + i * 0.1))
	end

	----------------------------------------------------------------------
	-- BACK ROOMS: receiving, bakery prep, meat prep, compactor
	----------------------------------------------------------------------
	wallZ(340, -500, -200, { { at = -450, width = 10, height = 10 }, { at = -250, width = 10, height = 10 } }, COLORS.StaffWall)
	wallX(-380, 200, 340, { { at = 270, width = 10, height = 10 } }, COLORS.StaffWall)
	wallX(-300, 340, 500, { { at = 420, width = 10, height = 10 } }, COLORS.StaffWall)
	door("Z", 340, -450, 10)
	door("Z", 340, -250, 10)
	door("X", -380, 270, 10)
	door("X", -300, 420, 10)
	door("X", -200, 270, 10, "STAFF ONLY", Color3.fromRGB(120, 60, 55))
	door("X", -200, 388, 10)
	-- receiving office
	Props.desk(fixtures, CFrame.new(270, 0, -460))
	for i = 1, 3 do
		Props.cabinet(fixtures, CFrame.new(210 + i * 4, 0, -495))
	end
	-- bakery prep: ovens + tables
	for i = 0, 2 do
		local oven = Builder.part({ Name = "Oven", Size = Vector3.new(8, 9, 6), Position = Vector3.new(215 + i * 12, 4.5, -370), Color = Color3.fromRGB(150, 150, 155), Material = Enum.Material.Metal, Parent = fixtures })
		local window_ = Builder.decor({ Name = "OvenGlow", Size = Vector3.new(5, 3, 0.1), Position = oven.Position + Vector3.new(0, 0, 3.05), Color = Color3.fromRGB(255, 120, 40), Material = Enum.Material.Neon, Transparency = 0.2, Parent = fixtures })
		Builder.pointLight(window_, 14, 0.8, Color3.fromRGB(255, 130, 60), false)
	end
	for _, z in { -320, -260 } do
		Builder.part({ Name = "SteelTable", Size = Vector3.new(30, 3.2, 5), Position = Vector3.new(270, 1.6, z), Color = Color3.fromRGB(180, 182, 186), Material = Enum.Material.Metal, Parent = fixtures })
		for k = -1, 1 do
			spawnSink("Bakery", CFrame.new(270 + k * 9, 3.25, z))
		end
	end
	-- meat prep
	for _, z in { -470, -420, -360 } do
		Builder.part({ Name = "SteelTable", Size = Vector3.new(30, 3.2, 5), Position = Vector3.new(420, 1.6, z), Color = Color3.fromRGB(180, 182, 186), Material = Enum.Material.Metal, Parent = fixtures })
		Builder.decor({ Name = "Blood", Size = Vector3.new(6, 0.05, 3), Position = Vector3.new(420 + rng:NextNumber(-8, 8), 3.23, z), Color = Color3.fromRGB(90, 10, 12), Parent = decor })
		spawnSink("Meat", CFrame.new(410, 3.25, z))
		spawnSink("Meat", CFrame.new(430, 3.25, z))
	end
	-- compactor
	Builder.part({ Name = "Compactor", Size = Vector3.new(30, 12, 14), Position = Vector3.new(460, 6, -250), Color = Color3.fromRGB(60, 90, 60), Material = Enum.Material.CorrodedMetal, Parent = fixtures })
	for _, room in { Vector3.new(270, 0, -440), Vector3.new(270, 0, -290), Vector3.new(420, 0, -400), Vector3.new(400, 0, -250) } do
		waypoint(room.X, room.Z, "BackRooms")
		fixture(room.X, room.Z, true, COLORS.Staff, 40, 0.6)
		table.insert(layout.monsterSpawns, CFrame.new(room.X, 6, room.Z))
	end
	table.insert(layout.batterySpawns, CFrame.new(250, 3.4, -470))
	table.insert(layout.batterySpawns, CFrame.new(470, 3.4, -230))

	----------------------------------------------------------------------
	-- Sales floor lighting: continuous strips that follow the aisles
	-- every glowing fixture carries a real light (range 50); the client
	-- culls lights beyond the quality setting's distance
	----------------------------------------------------------------------
	local aisleXs = {}
	for i = 0, 16 do
		aisleXs[#aisleXs + 1] = if i == 0 then shelfX[1] - 13 elseif i == 16 then shelfX[16] + 13 else (shelfX[i] + shelfX[i + 1]) / 2
	end
	for ai, x in aisleXs do
		local iz = 0
		for z = -160, 236, 48 do
			iz += 1
			local warm = shelfDepartments[math.clamp(ai, 1, 16)] == "Bakery"
			local f = fixture(x, z, true, if warm then Color3.fromRGB(255, 225, 180) else COLORS.Store, 50, 1.15)
			f.Size = Vector3.new(1.4, 0.3, 34)
		end
	end
	-- west departments (frozen / dairy / produce)
	for li, x in { -417, -380, -344, -300, -250 } do
		local iz = 0
		for z = -170, 320, 56 do
			iz += 1
			local produce = x >= -330 and z > 180
			local f = fixture(x, z, true, if produce then Color3.fromRGB(255, 240, 210) else COLORS.Store, 48, 1.05)
			f.Size = Vector3.new(3, 0.3, 16)
		end
	end
	-- front end: rows over the checkouts and the entrance hall
	for zi, z in { 342, 392, 452 } do
		local ix = 0
		for x = -420, 240, 60 do
			ix += 1
			local f = fixture(x, z, true, COLORS.Store, 50, 1.1)
			f.Size = Vector3.new(20, 0.3, 3)
		end
	end
	-- promo racetrack
	for x = -200, 240, 80 do
		fixture(x, 285, true, COLORS.Store, 46, 1.0)
	end
	-- emergency lights spread over the shop floor
	for x = -400, 240, 160 do
		for z = -150, 450, 150 do
			Props.emergencyLight(lights, Vector3.new(x, 22, z))
		end
	end

	-- alarm sources (speakers)
	table.insert(layout.alarmPositions, Vector3.new(0, 18, 480))
	table.insert(layout.alarmPositions, Vector3.new(-100, 18, -190))
	table.insert(layout.alarmPositions, Vector3.new(-200, 18, -350))

	for _, pos in { Vector3.new(-385, 0, -250), Vector3.new(55, 0, -262), Vector3.new(-480, 0, -120), Vector3.new(-481, 0, 60), Vector3.new(-465, 0, 450), Vector3.new(-300, 0, 444), Vector3.new(20, 0, 100) } do
		table.insert(layout.noteSpawns, CFrame.new(pos))
	end
	layout.spawnCount = spawnCount
	-- CartSpawns folder (markers, as described in the project architecture)
	local cartFolder = workspace:FindFirstChild("CartSpawns") or Builder.folder("CartSpawns", workspace)
	cartFolder:ClearAllChildren()
	for i, cf in layout.cartSpawns do
		local marker = Builder.part({ Name = "CartSpawn" .. i, Size = Vector3.new(3, 0.1, 5), CFrame = cf, Transparency = 1, CanCollide = false, CanQuery = false, Parent = cartFolder })
		marker.CastShadow = false
	end
	----------------------------------------------------------------------
	-- ARCHITECTURAL DETAIL: light housings, open ceiling structure, baseboards
	----------------------------------------------------------------------
	-- every luminaire gets a metal housing (lip around the diffuser) and, on
	-- long fixtures, parabolic louvres; housings never take part in the light
	-- system (only the tagged diffuser is switched by the client)
	for _, f in layout.lightFixtures do
		local sx, sz = f.Size.X, f.Size.Z
		-- sales-floor luminaires hang 2 studs lower on rods, under the joists
		local p = f.Position
		if p.X > -440 and p.X < 260 and p.Z > -200 and p.Z < 500 and p.Y > H - 1 then
			f.CFrame -= Vector3.new(0, 2.0, 0)
			local long = math.max(sx, sz)
			for _, k in { -0.35, 0.35 } do
				local offset = if sx > sz then Vector3.new(k * long, 0, 0) else Vector3.new(0, 0, k * long)
				Builder.decor({ Name = "HangerRod", Shape = Enum.PartType.Cylinder, Size = Vector3.new(2.3, 0.08, 0.08), CFrame = CFrame.new(f.Position + offset + Vector3.new(0, 1.45, 0)) * CFrame.Angles(0, 0, math.pi / 2), Color = Color3.fromRGB(120, 122, 126), Material = Enum.Material.Metal, Parent = lights })
			end
		end
		Builder.decor({ Name = "LightHousing", Size = Vector3.new(sx + 0.35, 0.28, sz + 0.35), CFrame = f.CFrame * CFrame.new(0, 0.2, 0), Color = Color3.fromRGB(205, 208, 212), Material = Enum.Material.Metal, Parent = lights })
		local long = math.max(sx, sz)
		if long >= 8 and f:GetAttribute("NoLight") ~= true then
			local alongX = sx > sz
			local count = math.floor(long / 3)
			for i = 1, count - 1 do
				local offset = -long / 2 + i * (long / count)
				Builder.decor({
					Name = "Louvre",
					Size = if alongX then Vector3.new(0.08, 0.18, sz + 0.1) else Vector3.new(sx + 0.1, 0.18, 0.08),
					CFrame = f.CFrame * CFrame.new(if alongX then offset else 0, -0.2, if alongX then 0 else offset),
					Color = Color3.fromRGB(190, 194, 198),
					Material = Enum.Material.Metal,
					Parent = lights,
				})
			end
		end
	end
	-- open ceiling structure over the sales floor: painted steel joists,
	-- a sprinkler main and cable trays (all above the light fixtures)
	local ceilingDecor = Builder.folder("Ceiling", decor)
	for z = -190, 490, 25 do
		Builder.decor({ Name = "Joist", Size = Vector3.new(700, 0.9, 0.45), Position = Vector3.new(-90, H - 0.45, z), Color = Color3.fromRGB(58, 60, 64), Material = Enum.Material.Metal, Parent = ceilingDecor })
		Builder.decor({ Name = "JoistChord", Size = Vector3.new(700, 0.12, 0.9), Position = Vector3.new(-90, H - 0.95, z), Color = Color3.fromRGB(58, 60, 64), Material = Enum.Material.Metal, Parent = ceilingDecor })
	end
	for _, x in { -400, -250, -100, 50, 200 } do
		Builder.decor({ Name = "SprinklerMain", Shape = Enum.PartType.Cylinder, Size = Vector3.new(690, 0.45, 0.45), CFrame = CFrame.new(x, H - 1.6, 150) * CFrame.Angles(0, math.pi / 2, 0), Color = Color3.fromRGB(170, 40, 36), Material = Enum.Material.Metal, Parent = ceilingDecor })
		for z = -180, 480, 30 do
			Builder.decor({ Name = "SprinklerHead", Size = Vector3.new(0.18, 0.5, 0.18), Position = Vector3.new(x, H - 2.0, z), Color = Color3.fromRGB(190, 170, 90), Material = Enum.Material.Metal, Parent = ceilingDecor })
		end
	end
	for _, z in { -60, 140, 300 } do
		Builder.decor({ Name = "CableTray", Size = Vector3.new(690, 0.25, 1.4), Position = Vector3.new(-90, H - 1.15, z), Color = Color3.fromRGB(150, 152, 156), Material = Enum.Material.DiamondPlate, Parent = ceilingDecor })
	end
	-- cove baseboards along the sales-floor walls (split at door openings)
	local function baseboard(axis: string, fixed: number, from: number, to: number, side: number, openings: { { number } })
		local cuts = { { from, from } }
		for _, o in openings do
			table.insert(cuts, { o[1] - o[2] / 2, o[1] + o[2] / 2 })
		end
		table.insert(cuts, { to, to })
		table.sort(cuts, function(a, b)
			return a[1] < b[1]
		end)
		for i = 1, #cuts - 1 do
			local a, b = cuts[i][2], cuts[i + 1][1]
			if b - a > 0.5 then
				local mid, len = (a + b) / 2, b - a
				local offset = fixed + side * 1.06
				Builder.decor({
					Name = "Baseboard",
					Size = if axis == "X" then Vector3.new(len, 0.55, 0.1) else Vector3.new(0.1, 0.55, len),
					Position = if axis == "X" then Vector3.new(mid, 0.33, offset) else Vector3.new(offset, 0.33, mid),
					Color = Color3.fromRGB(52, 54, 58),
					Material = Enum.Material.Rubber,
					Parent = decor,
				})
			end
		end
	end
	baseboard("X", -200, -440, 260, 1, { { -300, 14 }, { 0, 18 }, { 150, 12 } })
	baseboard("Z", -440, -200, 500, 1, { { -100, 14 }, { 150, 14 }, { 450, 10 } })
	baseboard("Z", 260, -200, 500, -1, { { -120, 10 }, { 100, 10 }, { 300, 10 }, { 440, 10 } })
	-- polished sales floor: a light reflectance on the tiles. Roblox reflects the
	-- environment (not the room), so it stays low: shine, not a mirror. A PBR
	-- MaterialVariant (MaterialPass.Variants.StoreFloor) gives the real look.
	for _, name in { "SalesFloor", "PromoFloor" } do
		local floorPart = structure:FindFirstChild(name)
		if floorPart and floorPart:IsA("BasePart") then
			floorPart.Reflectance = 0.06
		end
	end

	-- room identity + ambience sources, cold steam on the refrigeration,
	-- then one material style over everything
	RoomDressing.apply(root, H)
	local cold = 0
	for _, d in fixtures:GetChildren() do
		if d:IsA("Model") and (string.sub(d.Name, 1, 7) == "Fridge_" or d.Name == "ChestFreezer") then
			cold += 1
			if cold % 2 == 1 then -- every other unit: enough steam, half the cost
				RoomDressing.coldSteam(d)
			end
		end
	end
	MaterialPass.apply(root)
	-- hiding spots are switched off (GameConfig.HidingEnabled): box forts only
	-- existed to hide in -> removed; lockers / stalls stay as plain furniture
	if not GameConfig.HidingEnabled then
		for _, spot in layout.hideSpots do
			if string.sub(spot.Name, 1, 7) == "BoxFort" then
				spot:Destroy()
			else
				for _, markerName in { "Inside", "Exit" } do
					local marker = spot:FindFirstChild(markerName)
					if marker then
						marker:Destroy()
					end
				end
				game:GetService("CollectionService"):RemoveTag(spot, "HideSpot")
				spot:SetAttribute("HideKind", nil)
				spot:SetAttribute("Occupied", nil)
				spot.Parent = fixtures
			end
		end
		layout.hideSpots = {}
		hideFolder:Destroy()
	end
	return layout
end

return SupermarketBuilder
