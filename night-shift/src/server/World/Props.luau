--!strict
-- Props: reusable furniture / fixtures for the supermarket and the lobby.
-- Every prop is built in local space from a CFrame `cf` whose origin is at
-- floor level. Convention: local -Z (cf.LookVector) is the prop's FRONT.

local Builder = require(script.Parent.Builder)

local Props = {}

local C = {
	ShelfMetal = Color3.fromRGB(190, 192, 195),
	ShelfDark = Color3.fromRGB(45, 47, 52),
	Pegboard = Color3.fromRGB(210, 210, 205),
	FridgeBody = Color3.fromRGB(225, 228, 232),
	FridgeInside = Color3.fromRGB(30, 34, 40),
	Glass = Color3.fromRGB(170, 200, 215),
	Wood = Color3.fromRGB(120, 85, 55),
	RackOrange = Color3.fromRGB(205, 100, 30),
	RackBlue = Color3.fromRGB(40, 70, 140),
	Cardboard = Color3.fromRGB(165, 125, 80),
	Pallet = Color3.fromRGB(150, 115, 70),
	LockerGray = Color3.fromRGB(95, 105, 112),
	Counter = Color3.fromRGB(60, 62, 68),
	Belt = Color3.fromRGB(20, 20, 22),
}
Props.Colors = C

local DEPT_COLORS: { [string]: { Color3 } } = {
	Dairy = { Color3.fromRGB(235, 235, 240), Color3.fromRGB(70, 120, 200), Color3.fromRGB(240, 200, 80) },
	Bakery = { Color3.fromRGB(190, 140, 80), Color3.fromRGB(150, 95, 50), Color3.fromRGB(230, 200, 150) },
	Produce = { Color3.fromRGB(80, 150, 50), Color3.fromRGB(200, 40, 40), Color3.fromRGB(240, 180, 40) },
	Canned = { Color3.fromRGB(180, 40, 40), Color3.fromRGB(220, 120, 40), Color3.fromRGB(70, 110, 60), Color3.fromRGB(200, 200, 200) },
	Grains = { Color3.fromRGB(230, 170, 50), Color3.fromRGB(60, 90, 170), Color3.fromRGB(200, 60, 50), Color3.fromRGB(240, 230, 210) },
	Snacks = { Color3.fromRGB(200, 30, 40), Color3.fromRGB(250, 200, 50), Color3.fromRGB(90, 50, 30), Color3.fromRGB(60, 160, 200) },
	Drinks = { Color3.fromRGB(40, 110, 200), Color3.fromRGB(250, 150, 30), Color3.fromRGB(30, 30, 30), Color3.fromRGB(200, 40, 40) },
	Meat = { Color3.fromRGB(160, 40, 50), Color3.fromRGB(190, 90, 80), Color3.fromRGB(230, 230, 230) },
	Frozen = { Color3.fromRGB(40, 70, 150), Color3.fromRGB(230, 230, 240), Color3.fromRGB(200, 60, 50) },
	Household = { Color3.fromRGB(60, 160, 200), Color3.fromRGB(240, 240, 240), Color3.fromRGB(120, 60, 160), Color3.fromRGB(60, 170, 90) },
}
Props.DepartmentColors = DEPT_COLORS

-- Spawn sink: Props report product spawn points through this callback.
export type SpawnSink = (department: string, worldCFrame: CFrame) -> ()

local function local_(cf: CFrame, x: number, y: number, z: number): CFrame
	return cf * CFrame.new(x, y, z)
end

local function goodsColor(dept: string): Color3
	local list = DEPT_COLORS[dept] or DEPT_COLORS.Household
	local base = Builder.pick(list)
	local rng = Builder.random()
	local k = rng:NextNumber(0.75, 1.05)
	return Color3.new(math.clamp(base.R * k, 0, 1), math.clamp(base.G * k, 0, 1), math.clamp(base.B * k, 0, 1))
end

----------------------------------------------------------------------
-- Double-sided gondola shelf. Length runs along local Z.
----------------------------------------------------------------------
function Props.shelf(parent: Instance, cf: CFrame, length: number, dept: string, spawn: SpawnSink?): Model
	local model = Builder.model("Shelf_" .. dept, parent)
	local rng = Builder.random()
	local depth, height = 5, 8.5
	Builder.part({ Name = "Kick", Size = Vector3.new(depth, 0.8, length), CFrame = local_(cf, 0, 0.4, 0), Color = C.ShelfDark, Parent = model })
	Builder.part({ Name = "Back", Size = Vector3.new(0.3, height, length), CFrame = local_(cf, 0, height / 2, 0), Color = C.Pegboard, Material = Enum.Material.SmoothPlastic, Parent = model })
	for _, side in { -1, 1 } do
		Builder.decor({ Name = "Post", Size = Vector3.new(depth, height + 0.2, 0.35), CFrame = local_(cf, 0, (height + 0.2) / 2, side * length / 2), Color = C.ShelfDark, Parent = model })
	end
	local levels = { 0.8, 2.9, 5.0, 7.1 }
	for li, y in levels do
		if li > 1 then
			Builder.part({ Name = "Level", Size = Vector3.new(depth, 0.2, length - 0.4), CFrame = local_(cf, 0, y - 0.1, 0), Color = C.ShelfMetal, Material = Enum.Material.Metal, Parent = model })
		end
		for _, side in { -1, 1 } do
			-- price strip
			Builder.decor({ Name = "PriceStrip", Size = Vector3.new(0.08, 0.3, length - 0.4), CFrame = local_(cf, side * (depth / 2 + 0.04), y - 0.15, 0), Color = Color3.fromRGB(235, 235, 225), Parent = model })
			-- decorative stock (2 blocks per level and side, set back to leave room for collectables)
			local cursor = -length / 2 + 0.4
			for block = 1, 2 do
				local segLength = (length - 0.8) / 2 - rng:NextNumber(0, 2.2)
				local h = rng:NextNumber(0.9, 1.7)
				Builder.decor({
					Name = "Stock",
					Size = Vector3.new(1.5, h, segLength),
					CFrame = local_(cf, side * 1.0, y + h / 2, cursor + segLength / 2),
					Color = goodsColor(dept),
					Material = Enum.Material.SmoothPlastic,
					Parent = model,
				})
				cursor += (length - 0.8) / 2
			end
			-- spawn points on the front lip of the three lower levels
			if spawn and li <= 3 then
				local slots = math.max(2, math.floor(length / 9))
				for s = 1, slots do
					local z = -length / 2 + (s - 0.5) * (length / slots) + rng:NextNumber(-1.2, 1.2)
					spawn(dept, local_(cf, side * 2.05, y, z) * CFrame.Angles(0, if side > 0 then math.pi / 2 else -math.pi / 2, 0))
				end
			end
		end
	end
	return model
end

----------------------------------------------------------------------
-- Wall fridge (multi-door), front faces cf.LookVector
----------------------------------------------------------------------
function Props.fridge(parent: Instance, cf: CFrame, width: number, dept: string, spawn: SpawnSink?, headerColor: Color3?): Model
	local model = Builder.model("Fridge_" .. dept, parent)
	local depth, height = 4.5, 10
	Builder.part({ Name = "Body", Size = Vector3.new(width, height, 0.6), CFrame = local_(cf, 0, height / 2, depth / 2 - 0.3), Color = C.FridgeBody, Parent = model })
	Builder.part({ Name = "Top", Size = Vector3.new(width, 1.6, depth), CFrame = local_(cf, 0, height - 0.8, 0), Color = C.FridgeBody, Parent = model })
	Builder.part({ Name = "Bottom", Size = Vector3.new(width, 1, depth), CFrame = local_(cf, 0, 0.5, 0), Color = C.ShelfDark, Parent = model })
	Builder.decor({ Name = "Inside", Size = Vector3.new(width - 0.2, height - 2.6, depth - 0.8), CFrame = local_(cf, 0, 1 + (height - 2.6) / 2, 0.2), Color = C.FridgeInside, Transparency = 0.3, Parent = model })
	local header = Builder.decor({ Name = "Header", Size = Vector3.new(width - 0.4, 0.5, 0.1), CFrame = local_(cf, 0, height - 0.6, -depth / 2 - 0.05), Color = headerColor or Color3.fromRGB(140, 200, 255), Material = Enum.Material.Neon, Parent = model })
	Builder.tag(header, "FridgeGlow")
	-- glass doors
	local doors = math.max(1, math.floor(width / 3.5))
	local doorWidth = width / doors
	for d = 1, doors do
		local x = -width / 2 + (d - 0.5) * doorWidth
		Builder.part({ Name = "Glass", Size = Vector3.new(doorWidth - 0.15, height - 2.6, 0.15), CFrame = local_(cf, x, 1 + (height - 2.6) / 2, -depth / 2 + 0.1), Color = C.Glass, Material = Enum.Material.Glass, Transparency = 0.72, Reflectance = 0.12, Parent = model })
		Builder.decor({ Name = "Frame", Size = Vector3.new(0.15, height - 2.6, 0.25), CFrame = local_(cf, x - doorWidth / 2, 1 + (height - 2.6) / 2, -depth / 2 + 0.1), Color = C.ShelfMetal, Material = Enum.Material.Metal, Parent = model })
		Builder.decor({ Name = "Handle", Size = Vector3.new(0.12, 2.2, 0.2), CFrame = local_(cf, x + doorWidth / 2 - 0.4, 4.8, -depth / 2 - 0.05), Color = C.ShelfMetal, Material = Enum.Material.Metal, Parent = model })
	end
	-- shelves + stock
	local rng = Builder.random()
	for _, y in { 2.4, 4.4, 6.4 } do
		Builder.decor({ Name = "FridgeShelf", Size = Vector3.new(width - 0.3, 0.15, depth - 1), CFrame = local_(cf, 0, y - 0.08, 0.3), Color = C.ShelfMetal, Material = Enum.Material.Metal, Parent = model })
		local h = rng:NextNumber(0.9, 1.4)
		Builder.decor({ Name = "Stock", Size = Vector3.new(width - 0.8, h, 1.4), CFrame = local_(cf, 0, y + h / 2, 1.0), Color = goodsColor(dept), Parent = model })
		if spawn then
			for s = 1, math.max(1, math.floor(width / 4)) do
				local x = -width / 2 + (s - 0.5) * (width / math.max(1, math.floor(width / 4))) + rng:NextNumber(-0.6, 0.6)
				spawn(dept, local_(cf, x, y, -0.7))
			end
		end
	end
	return model
end

----------------------------------------------------------------------
-- Chest freezer island. Length along local Z.
----------------------------------------------------------------------
function Props.chestFreezer(parent: Instance, cf: CFrame, length: number, dept: string, spawn: SpawnSink?): Model
	local model = Builder.model("ChestFreezer", parent)
	local width, height = 5, 3.2
	Builder.part({ Name = "Body", Size = Vector3.new(width, height, length), CFrame = local_(cf, 0, height / 2, 0), Color = C.FridgeBody, Parent = model })
	Builder.decor({ Name = "Trim", Size = Vector3.new(width + 0.1, 0.3, length + 0.1), CFrame = local_(cf, 0, 0.15, 0), Color = Color3.fromRGB(40, 90, 160), Parent = model })
	Builder.part({ Name = "Lid", Size = Vector3.new(width - 0.3, 0.12, length - 0.3), CFrame = local_(cf, 0, height + 0.06, 0), Color = C.Glass, Material = Enum.Material.Glass, Transparency = 0.6, Reflectance = 0.15, Parent = model })
	Builder.decor({ Name = "Stock", Size = Vector3.new(width - 0.8, 0.6, length - 0.8), CFrame = local_(cf, 0, height - 0.5, 0), Color = goodsColor(dept), Parent = model })
	if spawn then
		local rng = Builder.random()
		for s = 1, math.max(2, math.floor(length / 6)) do
			local z = -length / 2 + s * (length / (math.floor(length / 6) + 1))
			spawn(dept, local_(cf, rng:NextNumber(-1.2, 1.2), height + 0.12, z))
		end
	end
	return model
end

----------------------------------------------------------------------
-- Produce stand (angled table with fruit)
----------------------------------------------------------------------
function Props.produceStand(parent: Instance, cf: CFrame, spawn: SpawnSink?): Model
	local model = Builder.model("ProduceStand", parent)
	local rng = Builder.random()
	Builder.part({ Name = "Base", Size = Vector3.new(7, 2.6, 10), CFrame = local_(cf, 0, 1.3, 0), Color = C.Wood, Material = Enum.Material.WoodPlanks, Parent = model })
	for _, side in { -1, 1 } do
		local crate = Builder.part({ Name = "Crate", Size = Vector3.new(3.2, 0.8, 9.4), CFrame = local_(cf, side * 1.7, 3.0, 0) * CFrame.Angles(0, 0, side * math.rad(12)), Color = Color3.fromRGB(140, 100, 60), Material = Enum.Material.Wood, Parent = model })
		local fruitColor = Builder.pick({ Color3.fromRGB(190, 30, 35), Color3.fromRGB(245, 215, 60), Color3.fromRGB(240, 140, 30), Color3.fromRGB(90, 160, 50) })
		for i = 1, 5 do
			Builder.decor({ Name = "Fruit", Shape = Enum.PartType.Ball, Size = Vector3.one * rng:NextNumber(0.9, 1.3), CFrame = crate.CFrame * CFrame.new(rng:NextNumber(-0.9, 0.9), 0.75, -4.6 + i * 1.6), Color = fruitColor, Parent = model })
		end
		if spawn then
			spawn("Produce", crate.CFrame * CFrame.new(0, 0.45, -2.5))
			spawn("Produce", crate.CFrame * CFrame.new(0, 0.45, 2.5))
		end
	end
	return model
end

----------------------------------------------------------------------
-- Checkout lane. Front (customer side) faces cf.LookVector.
----------------------------------------------------------------------
function Props.register(parent: Instance, cf: CFrame, laneNumber: number): Model
	local model = Builder.model("Checkout_" .. laneNumber, parent)
	Builder.part({ Name = "Counter", Size = Vector3.new(3.5, 3.4, 14), CFrame = local_(cf, 0, 1.7, 0), Color = C.Counter, Parent = model })
	Builder.decor({ Name = "Belt", Size = Vector3.new(2.6, 0.1, 8), CFrame = local_(cf, 0, 3.45, -2.5), Color = C.Belt, Material = Enum.Material.Rubber, Parent = model })
	Builder.decor({ Name = "Scanner", Size = Vector3.new(2.6, 0.15, 1.6), CFrame = local_(cf, 0, 3.47, 2.5), Color = Color3.fromRGB(30, 30, 35), Material = Enum.Material.Glass, Parent = model })
	local screen = Builder.decor({ Name = "Screen", Size = Vector3.new(0.2, 1.4, 1.8), CFrame = local_(cf, 1.4, 4.6, 4.6) * CFrame.Angles(0, math.rad(-25), 0), Color = Color3.fromRGB(15, 15, 20), Parent = model })
	Builder.surfaceText(screen, Enum.NormalId.Left, "LANE CLOSED", { color = Color3.fromRGB(200, 60, 50), background = Color3.fromRGB(10, 10, 12), backgroundTransparency = 0, font = Enum.Font.Code, light = 0 })
	Builder.decor({ Name = "ScreenStand", Size = Vector3.new(0.3, 1.2, 0.3), CFrame = local_(cf, 1.4, 3.8, 4.6), Color = C.ShelfDark, Parent = model })
	Builder.part({ Name = "CandyRack", Size = Vector3.new(1.2, 5, 4), CFrame = local_(cf, -2.6, 2.5, 3), Color = C.ShelfDark, Parent = model })
	for i = 1, 4 do
		Builder.decor({ Name = "Candy", Size = Vector3.new(0.4, 0.7, 3.6), CFrame = local_(cf, -2.0, 0.6 + i * 1.05, 3), Color = goodsColor("Snacks"), Parent = model })
	end
	local pole = Builder.decor({ Name = "LanePole", Size = Vector3.new(0.3, 9, 0.3), CFrame = local_(cf, 1.2, 4.5, -6.5), Color = C.ShelfDark, Material = Enum.Material.Metal, Parent = model })
	local sign = Builder.decor({ Name = "LaneSign", Size = Vector3.new(0.4, 1.8, 1.8), CFrame = pole.CFrame * CFrame.new(0, 5.2, 0), Color = Color3.fromRGB(25, 25, 28), Parent = model })
	Builder.surfaceText(sign, Enum.NormalId.Front, tostring(laneNumber), { color = Color3.fromRGB(230, 60, 50), font = Enum.Font.GothamBlack })
	Builder.surfaceText(sign, Enum.NormalId.Back, tostring(laneNumber), { color = Color3.fromRGB(230, 60, 50), font = Enum.Font.GothamBlack })
	local lamp = Builder.decor({ Name = "LaneLamp", Size = Vector3.new(0.5, 0.25, 0.5), CFrame = pole.CFrame * CFrame.new(0, 6.3, 0), Color = Color3.fromRGB(255, 70, 60), Material = Enum.Material.Neon, Parent = model })
	Builder.tag(lamp, "FlickerNeon")
	return model
end

----------------------------------------------------------------------
-- Warehouse pallet rack. Length along local X, depth along Z.
----------------------------------------------------------------------
function Props.palletRack(parent: Instance, cf: CFrame, bays: number, spawn: SpawnSink?): Model
	local model = Builder.model("PalletRack", parent)
	local rng = Builder.random()
	local bayWidth, depth = 11, 6
	local length = bays * bayWidth
	for b = 0, bays do
		local x = -length / 2 + b * bayWidth
		for _, z in { -depth / 2, depth / 2 } do
			Builder.part({ Name = "Upright", Size = Vector3.new(0.5, 18, 0.5), CFrame = local_(cf, x, 9, z), Color = C.RackBlue, Material = Enum.Material.Metal, Parent = model })
		end
	end
	for _, y in { 6, 12 } do
		for _, z in { -depth / 2, depth / 2 } do
			Builder.decor({ Name = "Beam", Size = Vector3.new(length, 0.6, 0.35), CFrame = local_(cf, 0, y, z), Color = C.RackOrange, Material = Enum.Material.Metal, Parent = model })
		end
		Builder.part({ Name = "Deck", Size = Vector3.new(length, 0.2, depth), CFrame = local_(cf, 0, y + 0.3, 0), Color = Color3.fromRGB(130, 130, 130), Material = Enum.Material.DiamondPlate, Parent = model })
	end
	for b = 1, bays do
		local x = -length / 2 + (b - 0.5) * bayWidth
		for level, y in { 0, 6.4, 12.4 } do
			if rng:NextNumber() < 0.85 then
				Builder.decor({ Name = "Pallet", Size = Vector3.new(bayWidth - 1.5, 0.5, depth - 0.6), CFrame = local_(cf, x, y + 0.25, 0), Color = C.Pallet, Material = Enum.Material.WoodPlanks, Parent = model })
				local boxH = rng:NextNumber(2.5, 4.8)
				Builder.decor({ Name = "Boxes", Size = Vector3.new(bayWidth - 2.2, boxH, depth - 1.2), CFrame = local_(cf, x, y + 0.5 + boxH / 2, 0.2), Color = C.Cardboard, Material = Enum.Material.Cardboard, Parent = model, CastShadow = true })
				if spawn and level <= 2 then
					spawn("Any", local_(cf, x + rng:NextNumber(-3, 3), y + 0.5, -depth / 2 + 0.4))
				end
			end
		end
	end
	return model
end

function Props.boxStack(parent: Instance, cf: CFrame, count: number): Model
	local model = Builder.model("BoxStack", parent)
	local rng = Builder.random()
	local y = 0
	for _ = 1, count do
		local size = Vector3.new(rng:NextNumber(2.5, 4), rng:NextNumber(1.6, 2.6), rng:NextNumber(2.5, 4))
		Builder.part({ Name = "Box", Size = size, CFrame = local_(cf, rng:NextNumber(-0.4, 0.4), y + size.Y / 2, rng:NextNumber(-0.4, 0.4)) * CFrame.Angles(0, rng:NextNumber(-0.3, 0.3), 0), Color = C.Cardboard, Material = Enum.Material.Cardboard, Parent = model })
		y += size.Y
	end
	return model
end

----------------------------------------------------------------------
-- Hiding spots
----------------------------------------------------------------------
-- Returns the model; the model carries attributes used by HidingManager.
local function hideSpotModel(parent: Instance, name: string, insideCFrame: CFrame, exitCFrame: CFrame, kind: string): Model
	local model = Builder.model(name, parent)
	model:SetAttribute("HideKind", kind)
	model:SetAttribute("Occupied", false)
	local inside = Builder.part({ Name = "Inside", Size = Vector3.new(1, 1, 1), CFrame = insideCFrame, Transparency = 1, CanCollide = false, CanQuery = false, Parent = model })
	local exit = Builder.part({ Name = "Exit", Size = Vector3.new(1, 1, 1), CFrame = exitCFrame, Transparency = 1, CanCollide = false, CanQuery = false, Parent = model })
	inside.CastShadow = false
	exit.CastShadow = false
	Builder.tag(model, "HideSpot")
	return model
end

function Props.locker(parent: Instance, cf: CFrame, index: number): Model
	local inside = local_(cf, 0, 3, 0.2)
	local exit = local_(cf, 0, 3, -3.2)
	local model = hideSpotModel(parent, "Locker_" .. index, inside, exit, "Locker")
	Builder.part({ Name = "Back", Size = Vector3.new(2.6, 7.6, 0.2), CFrame = local_(cf, 0, 3.8, 1.2), Color = C.LockerGray, Material = Enum.Material.Metal, Parent = model })
	for _, side in { -1, 1 } do
		Builder.part({ Name = "Side", Size = Vector3.new(0.15, 7.6, 2.6), CFrame = local_(cf, side * 1.3, 3.8, 0), Color = C.LockerGray, Material = Enum.Material.Metal, Parent = model })
	end
	Builder.part({ Name = "Top", Size = Vector3.new(2.6, 0.2, 2.6), CFrame = local_(cf, 0, 7.6, 0), Color = C.LockerGray, Material = Enum.Material.Metal, Parent = model })
	local door = Builder.part({ Name = "Door", Size = Vector3.new(2.5, 7.4, 0.15), CFrame = local_(cf, 0, 3.8, -1.25), Color = C.LockerGray:Lerp(Color3.new(1, 1, 1), 0.08), Material = Enum.Material.Metal, Parent = model })
	for v = 1, 3 do
		Builder.decor({ Name = "Vent", Size = Vector3.new(1.4, 0.12, 0.05), CFrame = door.CFrame * CFrame.new(0, 2.4 + v * 0.35, -0.1), Color = Color3.fromRGB(20, 20, 20), Parent = model })
	end
	model.PrimaryPart = door
	return model
end

function Props.boxFort(parent: Instance, cf: CFrame, index: number): Model
	local model = hideSpotModel(parent, "BoxFort_" .. index, local_(cf, 0, 2.6, 0), local_(cf, 0, 3, -5), "Boxes")
	for _, data in { { -2.4, 0, 0, 1.2, 4.8, 4.4 }, { 2.4, 0, 0, 1.2, 4.8, 4.4 }, { 0, 0, 2.2, 3.6, 4.8, 1 }, { 0, 4.8, 0, 6, 0.8, 5.4 } } do
		Builder.part({ Name = "Box", Size = Vector3.new(data[4], data[5], data[6]), CFrame = local_(cf, data[1], data[2] + data[5] / 2, data[3]), Color = C.Cardboard, Material = Enum.Material.Cardboard, Parent = model })
	end
	local flap = Builder.part({ Name = "Door", Size = Vector3.new(3.6, 4.6, 0.3), CFrame = local_(cf, 0, 2.3, -2.2), Color = C.Cardboard:Lerp(Color3.new(0, 0, 0), 0.1), Material = Enum.Material.Cardboard, CanCollide = false, Parent = model })
	model.PrimaryPart = flap
	return model
end

function Props.stall(parent: Instance, cf: CFrame, index: number): Model
	local model = hideSpotModel(parent, "Stall_" .. index, local_(cf, 0, 3, 0.8), local_(cf, 0, 3, -3.4), "Stall")
	for _, side in { -1, 1 } do
		Builder.part({ Name = "Panel", Size = Vector3.new(0.2, 7, 5), CFrame = local_(cf, side * 2, 4, 0), Color = Color3.fromRGB(110, 120, 125), Parent = model })
	end
	Builder.decor({ Name = "Toilet", Size = Vector3.new(1.6, 1.6, 2), CFrame = local_(cf, 0, 0.8, 1.4), Color = Color3.fromRGB(235, 235, 235), Material = Enum.Material.Marble, Parent = model })
	local door = Builder.part({ Name = "Door", Size = Vector3.new(3.8, 6.4, 0.15), CFrame = local_(cf, 0, 3.9, -2.5), Color = Color3.fromRGB(100, 110, 115), Parent = model })
	model.PrimaryPart = door
	return model
end

----------------------------------------------------------------------
-- Interactive hinged door. `cf` is the CENTER of the opening at floor level,
-- with LookVector pointing through the opening.
----------------------------------------------------------------------
function Props.door(parent: Instance, cf: CFrame, width: number, height: number, label: string?, color: Color3?): Model
	local model = Builder.model("Door", parent)
	local hinge = local_(cf, -width / 2, 0, 0)
	local panel = Builder.part({
		Name = "Panel",
		Size = Vector3.new(width - 0.2, height - 0.2, 0.35),
		CFrame = hinge * CFrame.new(width / 2, height / 2, 0),
		Color = color or Color3.fromRGB(110, 115, 120),
		Material = Enum.Material.Metal,
		Parent = model,
	})
	Builder.decor({ Name = "Window", Size = Vector3.new(1.2, 2.2, 0.38), CFrame = panel.CFrame * CFrame.new(0, height * 0.18, 0), Color = Color3.fromRGB(25, 30, 35), Material = Enum.Material.Glass, Transparency = 0.3, Parent = model })
	Builder.decor({ Name = "PushBar", Size = Vector3.new(width * 0.6, 0.25, 0.5), CFrame = panel.CFrame * CFrame.new(0, -0.6, 0), Color = Color3.fromRGB(170, 170, 170), Material = Enum.Material.Metal, Parent = model })
	if label then
		local plate = Builder.decor({ Name = "Plate", Size = Vector3.new(math.min(width - 1, 4), 0.8, 0.4), CFrame = panel.CFrame * CFrame.new(0, height * 0.36, 0), Color = Color3.fromRGB(150, 30, 30), Parent = model })
		Builder.surfaceText(plate, Enum.NormalId.Front, label, { color = Color3.new(1, 1, 1), font = Enum.Font.GothamBold })
		Builder.surfaceText(plate, Enum.NormalId.Back, label, { color = Color3.new(1, 1, 1), font = Enum.Font.GothamBold })
	end
	-- the window / plates follow the panel through welds so tweening the panel moves everything
	for _, child in model:GetChildren() do
		if child:IsA("BasePart") and child ~= panel then
			child.Anchored = false
			local weld = Instance.new("WeldConstraint")
			weld.Part0 = panel
			weld.Part1 = child
			weld.Parent = child
		end
	end
	-- Pathfinding treats the door as passable: the monster bursts doors open.
	local modifier = Instance.new("PathfindingModifier")
	modifier.PassThrough = true
	modifier.Parent = panel
	model.PrimaryPart = panel
	model:SetAttribute("Open", false)
	model:SetAttribute("Width", width)
	model:SetAttribute("Height", height)
	-- store the hinge transform as separate attributes (portable)
	model:SetAttribute("HingePosition", hinge.Position)
	model:SetAttribute("HingeYaw", math.atan2(-hinge.LookVector.X, -hinge.LookVector.Z))
	Builder.tag(model, "Door")
	return model
end

-- Roll-down shutter that the "Closed passages" event lowers.
function Props.shutter(parent: Instance, cf: CFrame, width: number, height: number): Model
	local model = Builder.model("Shutter", parent)
	local panel = Builder.part({
		Name = "Panel",
		Size = Vector3.new(width, height, 0.5),
		CFrame = local_(cf, 0, height * 1.5 + 0.2, 0),
		Color = Color3.fromRGB(120, 115, 105),
		Material = Enum.Material.CorrodedMetal,
		Parent = model,
	})
	panel:SetAttribute("OpenY", panel.Position.Y)
	panel:SetAttribute("ClosedY", cf.Position.Y + height / 2)
	Builder.decor({ Name = "Housing", Size = Vector3.new(width + 1, 1.6, 1.6), CFrame = local_(cf, 0, height + 0.8, -0.9), Color = Color3.fromRGB(80, 80, 80), Material = Enum.Material.Metal, Parent = model })
	-- stripes
	local warn_ = Builder.decor({ Name = "Warning", Size = Vector3.new(width, 0.6, 0.55), CFrame = panel.CFrame * CFrame.new(0, -height / 2 + 0.3, 0), Color = Color3.fromRGB(220, 180, 30), Anchored = false, Parent = model })
	local weld = Instance.new("WeldConstraint")
	weld.Part0 = panel
	weld.Part1 = warn_
	weld.Parent = warn_
	model.PrimaryPart = panel
	model:SetAttribute("Closed", false)
	Builder.tag(model, "Shutter")
	return model
end

----------------------------------------------------------------------
-- Ceiling light fixture. Lights are tagged so the client can cull,
-- flicker and switch them for power outages.
----------------------------------------------------------------------
function Props.ceilingLight(parent: Instance, position: Vector3, withLight: boolean, color: Color3?, range: number?, brightness: number?): Part
	local fixture = Builder.decor({
		Name = "LightFixture",
		Size = Vector3.new(3, 0.3, 9),
		CFrame = CFrame.new(position),
		Color = color or Color3.fromRGB(210, 225, 240),
		Material = Enum.Material.Neon,
		Parent = parent,
	})
	fixture:SetAttribute("BaseColor", fixture.Color)
	if withLight then
		local light = Builder.pointLight(fixture, range or 38, brightness or 1.1, color or Color3.fromRGB(200, 220, 255), false)
		light.Name = "Light"
		fixture:SetAttribute("BaseBrightness", light.Brightness)
	end
	Builder.tag(fixture, "LightFixture")
	return fixture
end

function Props.emergencyLight(parent: Instance, position: Vector3): Part
	local lamp = Builder.decor({ Name = "EmergencyLight", Size = Vector3.new(1.2, 0.6, 0.6), CFrame = CFrame.new(position), Color = Color3.fromRGB(90, 20, 20), Material = Enum.Material.SmoothPlastic, Parent = parent })
	local light = Builder.pointLight(lamp, 34, 0, Color3.fromRGB(255, 40, 30), false)
	light.Name = "Light"
	Builder.tag(lamp, "EmergencyLight")
	return lamp
end

----------------------------------------------------------------------
-- Hanging department sign (double sided)
----------------------------------------------------------------------
function Props.hangingSign(parent: Instance, position: Vector3, text: string, yaw: number?, color: Color3?): Part
	local cf = CFrame.new(position) * CFrame.Angles(0, yaw or 0, 0)
	local board = Builder.decor({ Name = "Sign", Size = Vector3.new(14, 2.6, 0.3), CFrame = cf, Color = Color3.fromRGB(28, 28, 32), Parent = parent })
	Builder.decor({ Name = "Stripe", Size = Vector3.new(14, 0.35, 0.34), CFrame = cf * CFrame.new(0, -1.3, 0), Color = color or Color3.fromRGB(160, 35, 35), Material = Enum.Material.Neon, Parent = parent })
	for _, side in { -5.5, 5.5 } do
		Builder.decor({ Name = "Wire", Size = Vector3.new(0.08, 26 - position.Y, 0.08), CFrame = CFrame.new(cf * Vector3.new(side, (26 - position.Y) / 2 + 1.3, 0)), Color = Color3.fromRGB(30, 30, 30), Parent = parent })
	end
	Builder.surfaceText(board, Enum.NormalId.Front, text, { color = Color3.fromRGB(235, 235, 230), font = Enum.Font.GothamBlack })
	Builder.surfaceText(board, Enum.NormalId.Back, text, { color = Color3.fromRGB(235, 235, 230), font = Enum.Font.GothamBlack })
	return board
end

function Props.wallSign(parent: Instance, cf: CFrame, size: Vector2, text: string, textColor: Color3?, bg: Color3?): Part
	local board = Builder.decor({ Name = "WallSign", Size = Vector3.new(size.X, size.Y, 0.2), CFrame = cf, Color = bg or Color3.fromRGB(25, 25, 28), Parent = parent })
	Builder.surfaceText(board, Enum.NormalId.Front, text, { color = textColor or Color3.new(1, 1, 1), font = Enum.Font.GothamBlack })
	return board
end

----------------------------------------------------------------------
-- Furniture
----------------------------------------------------------------------
function Props.table(parent: Instance, cf: CFrame, w: number, d: number): Model
	local model = Builder.model("Table", parent)
	Builder.part({ Name = "Top", Size = Vector3.new(w, 0.3, d), CFrame = local_(cf, 0, 3.1, 0), Color = Color3.fromRGB(200, 195, 185), Parent = model })
	for _, sx in { -1, 1 } do
		for _, sz in { -1, 1 } do
			Builder.part({ Name = "Leg", Size = Vector3.new(0.3, 3, 0.3), CFrame = local_(cf, sx * (w / 2 - 0.4), 1.5, sz * (d / 2 - 0.4)), Color = C.ShelfDark, Material = Enum.Material.Metal, Parent = model })
		end
	end
	return model
end

function Props.chair(parent: Instance, cf: CFrame): Model
	local model = Builder.model("Chair", parent)
	Builder.part({ Name = "Seat", Size = Vector3.new(2, 0.3, 2), CFrame = local_(cf, 0, 2, 0), Color = Color3.fromRGB(60, 60, 70), Parent = model })
	Builder.decor({ Name = "Back", Size = Vector3.new(2, 2.2, 0.25), CFrame = local_(cf, 0, 3.2, 0.9), Color = Color3.fromRGB(60, 60, 70), Parent = model })
	Builder.decor({ Name = "Leg", Size = Vector3.new(0.3, 2, 0.3), CFrame = local_(cf, 0, 1, 0), Color = C.ShelfDark, Parent = model })
	return model
end

function Props.desk(parent: Instance, cf: CFrame): Model
	local model = Builder.model("Desk", parent)
	Builder.part({ Name = "Top", Size = Vector3.new(7, 0.4, 3.5), CFrame = local_(cf, 0, 3.2, 0), Color = Color3.fromRGB(95, 70, 50), Material = Enum.Material.Wood, Parent = model })
	Builder.part({ Name = "Drawers", Size = Vector3.new(2.2, 3, 3.2), CFrame = local_(cf, 2.2, 1.5, 0), Color = Color3.fromRGB(80, 60, 45), Material = Enum.Material.Wood, Parent = model })
	local monitor = Builder.decor({ Name = "Monitor", Size = Vector3.new(2.6, 1.7, 0.2), CFrame = local_(cf, 0, 4.4, 0.8), Color = Color3.fromRGB(15, 15, 18), Parent = model })
	Builder.decor({ Name = "Screen", Size = Vector3.new(2.3, 1.4, 0.05), CFrame = monitor.CFrame * CFrame.new(0, 0, -0.12), Color = Color3.fromRGB(40, 70, 90), Material = Enum.Material.Neon, Transparency = 0.35, Parent = model, Tags = { "FlickerNeon" } })
	Props.chair(parent, local_(cf, 0, 0, -2.3))
	return model
end

function Props.vending(parent: Instance, cf: CFrame, color: Color3): Model
	local model = Builder.model("Vending", parent)
	Builder.part({ Name = "Body", Size = Vector3.new(4, 8, 3), CFrame = local_(cf, 0, 4, 0), Color = color, Parent = model })
	local glass = Builder.decor({ Name = "Front", Size = Vector3.new(2.6, 5.5, 0.1), CFrame = local_(cf, -0.5, 4.8, -1.55), Color = Color3.fromRGB(180, 230, 255), Material = Enum.Material.Neon, Transparency = 0.55, Parent = model })
	Builder.tag(glass, "FlickerNeon")
	Builder.pointLight(glass, 10, 0.5, Color3.fromRGB(170, 220, 255), false)
	return model
end

function Props.cabinet(parent: Instance, cf: CFrame): Part
	return Builder.part({ Name = "FilingCabinet", Size = Vector3.new(2.2, 5, 2.6), CFrame = local_(cf, 0, 2.5, 0), Color = Color3.fromRGB(120, 125, 125), Material = Enum.Material.Metal, Parent = parent })
end

----------------------------------------------------------------------
-- Shopping cart (physical). Returns the model with a "Base" primary part.
----------------------------------------------------------------------
function Props.cart(parent: Instance, cf: CFrame, index: number): Model
	local model = Builder.model("Cart_" .. index, parent)
	local metal = Color3.fromRGB(175, 178, 182)
	local base = Builder.part({
		Name = "Base",
		Size = Vector3.new(3.2, 1.0, 5.2),
		CFrame = cf * CFrame.new(0, 1.0, 0),
		Color = Color3.fromRGB(60, 60, 64),
		Material = Enum.Material.Metal,
		Anchored = false,
		CanTouch = true,
		Parent = model,
	})
	base.CustomPhysicalProperties = PhysicalProperties.new(2.2, 0.08, 0, 1, 1)
	local function welded(props: Builder.PartProps): Part
		props.Anchored = false
		props.Massless = true
		props.CanCollide = props.CanCollide == true
		props.CanQuery = false
		props.CanTouch = false
		props.CastShadow = false
		props.Parent = model
		local p = Builder.part(props)
		local weld = Instance.new("WeldConstraint")
		weld.Part0 = base
		weld.Part1 = p
		weld.Parent = p
		return p
	end
	local basketCF = cf * CFrame.new(0, 3.4, 0)
	-- collision hull of the basket (single box, invisible) keeps physics stable
	welded({ Name = "Hull", Size = Vector3.new(3.4, 2.6, 5.4), CFrame = basketCF, Transparency = 1, CanCollide = true })
	welded({ Name = "BasketBottom", Size = Vector3.new(3.2, 0.15, 5), CFrame = basketCF * CFrame.new(0, -1.2, 0), Color = metal, Material = Enum.Material.Metal, Transparency = 0.25 })
	for _, side in { -1, 1 } do
		welded({ Name = "BasketSide", Size = Vector3.new(0.1, 2.4, 5), CFrame = basketCF * CFrame.new(side * 1.6, 0, 0), Color = metal, Material = Enum.Material.Metal, Transparency = 0.45 })
		welded({ Name = "Rail", Size = Vector3.new(0.18, 0.18, 5.2), CFrame = basketCF * CFrame.new(side * 1.62, 1.2, 0), Color = metal, Material = Enum.Material.Metal })
		welded({ Name = "Leg", Size = Vector3.new(0.2, 2.2, 0.2), CFrame = cf * CFrame.new(side * 1.4, 1.6, 2.2), Color = metal, Material = Enum.Material.Metal })
		welded({ Name = "Leg", Size = Vector3.new(0.2, 2.2, 0.2), CFrame = cf * CFrame.new(side * 1.4, 1.6, -2.2), Color = metal, Material = Enum.Material.Metal })
	end
	welded({ Name = "BasketFront", Size = Vector3.new(3.2, 2.4, 0.1), CFrame = basketCF * CFrame.new(0, 0, -2.5), Color = metal, Material = Enum.Material.Metal, Transparency = 0.45 })
	welded({ Name = "BasketBack", Size = Vector3.new(3.2, 2.4, 0.1), CFrame = basketCF * CFrame.new(0, 0, 2.5), Color = metal, Material = Enum.Material.Metal, Transparency = 0.45 })
	welded({ Name = "Handle", Size = Vector3.new(3.4, 0.3, 0.3), CFrame = cf * CFrame.new(0, 5.1, 3.2), Color = Color3.fromRGB(170, 30, 30), Material = Enum.Material.SmoothPlastic })
	for _, side in { -1, 1 } do
		welded({ Name = "HandleArm", Size = Vector3.new(0.15, 0.15, 1), CFrame = cf * CFrame.new(side * 1.55, 4.9, 2.75), Color = metal, Material = Enum.Material.Metal })
	end
	-- wheels: separate parts joined with Motor6D so the client can spin them locally
	local wheelIndex = 0
	for _, sx in { -1, 1 } do
		for _, sz in { -1, 1 } do
			wheelIndex += 1
			local wheel = Builder.part({
				Name = "Wheel" .. wheelIndex,
				Shape = Enum.PartType.Cylinder,
				Size = Vector3.new(0.35, 0.9, 0.9),
				CFrame = cf * CFrame.new(sx * 1.4, 0.45, sz * 2.2),
				Color = Color3.fromRGB(25, 25, 25),
				Material = Enum.Material.Rubber,
				Anchored = false,
				CanCollide = false,
				CanQuery = false,
				Massless = true,
				Parent = model,
			})
			local motor = Instance.new("Motor6D")
			motor.Name = "WheelJoint"
			motor.Part0 = base
			motor.Part1 = wheel
			motor.C0 = base.CFrame:ToObjectSpace(wheel.CFrame)
			motor.C1 = CFrame.identity
			motor.Parent = wheel
		end
	end
	-- item container (visual items are welded here)
	local contents = Instance.new("Folder")
	contents.Name = "Contents"
	contents.Parent = model
	-- number plate
	local plate = welded({ Name = "Plate", Size = Vector3.new(1.4, 0.6, 0.05), CFrame = basketCF * CFrame.new(0, 0.3, -2.58), Color = Color3.fromRGB(160, 30, 30) })
	Builder.surfaceText(plate, Enum.NormalId.Front, "CART " .. index, { color = Color3.new(1, 1, 1), font = Enum.Font.GothamBold })
	model.PrimaryPart = base
	model:SetAttribute("CartIndex", index)
	model:SetAttribute("Items", 0)
	Builder.tag(model, "Cart")
	return model
end

----------------------------------------------------------------------
-- Outdoor props for the lobby
----------------------------------------------------------------------
function Props.lampPost(parent: Instance, position: Vector3, color: Color3?): Model
	local model = Builder.model("LampPost", parent)
	Builder.part({ Name = "Pole", Size = Vector3.new(0.6, 18, 0.6), Position = position + Vector3.new(0, 9, 0), Color = Color3.fromRGB(40, 42, 45), Material = Enum.Material.Metal, Parent = model })
	Builder.decor({ Name = "Arm", Size = Vector3.new(0.4, 0.4, 4), Position = position + Vector3.new(0, 17.8, -1.8), Color = Color3.fromRGB(40, 42, 45), Parent = model })
	local head = Builder.decor({ Name = "Head", Size = Vector3.new(1.6, 0.5, 2.2), Position = position + Vector3.new(0, 17.5, -3.6), Color = color or Color3.fromRGB(255, 190, 120), Material = Enum.Material.Neon, Parent = model })
	Builder.spotLight(head, Enum.NormalId.Bottom, 45, 100, 2.2, color or Color3.fromRGB(255, 180, 110), true)
	Builder.tag(head, "LobbyLamp")
	return model
end

function Props.tree(parent: Instance, position: Vector3): Model
	local model = Builder.model("Tree", parent)
	local rng = Builder.random()
	local h = rng:NextNumber(10, 16)
	Builder.part({ Name = "Trunk", Shape = Enum.PartType.Cylinder, Size = Vector3.new(h, 1.4, 1.4), CFrame = CFrame.new(position + Vector3.new(0, h / 2, 0)) * CFrame.Angles(0, 0, math.pi / 2), Color = Color3.fromRGB(70, 50, 35), Material = Enum.Material.Wood, Parent = model })
	for i = 1, 3 do
		Builder.decor({ Name = "Leaves", Shape = Enum.PartType.Ball, Size = Vector3.one * rng:NextNumber(6, 9), Position = position + Vector3.new(rng:NextNumber(-2, 2), h + rng:NextNumber(-1, 2) + i * 0.5, rng:NextNumber(-2, 2)), Color = Color3.fromRGB(30, 50, 32), Material = Enum.Material.LeafyGrass, Parent = model, CastShadow = true })
	end
	return model
end

function Props.car(parent: Instance, cf: CFrame, color: Color3): Model
	local model = Builder.model("Car", parent)
	Builder.part({ Name = "Body", Size = Vector3.new(6.4, 2.6, 13), CFrame = local_(cf, 0, 2.2, 0), Color = color, Material = Enum.Material.SmoothPlastic, Reflectance = 0.1, Parent = model })
	Builder.part({ Name = "Cabin", Size = Vector3.new(5.8, 2.2, 7), CFrame = local_(cf, 0, 4.6, 0.6), Color = Color3.fromRGB(20, 22, 26), Material = Enum.Material.Glass, Transparency = 0.15, Reflectance = 0.2, Parent = model })
	for _, sx in { -1, 1 } do
		for _, sz in { -1, 1 } do
			Builder.decor({ Name = "Wheel", Shape = Enum.PartType.Cylinder, Size = Vector3.new(1, 2.4, 2.4), CFrame = local_(cf, sx * 3.1, 1.2, sz * 4.2), Color = Color3.fromRGB(20, 20, 20), Parent = model })
		end
	end
	for _, sx in { -1, 1 } do
		Builder.decor({ Name = "TailLight", Size = Vector3.new(1.2, 0.5, 0.1), CFrame = local_(cf, sx * 2.4, 2.8, 6.55), Color = Color3.fromRGB(120, 10, 10), Material = Enum.Material.Neon, Parent = model })
	end
	return model
end

return Props
