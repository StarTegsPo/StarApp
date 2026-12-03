--!strict
-- Props: reusable furniture / fixtures for the supermarket and the lobby.
-- Every prop is built in local space from a CFrame `cf` whose origin is at
-- floor level. Convention: local -Z (cf.LookVector) is the prop's FRONT.

local Builder = require(script.Parent.Builder)
local StockModels = require(script.Parent.StockModels)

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
-- Per-department shelf styles: every aisle type has its own silhouette,
-- materials and kind of stock so departments read differently at a glance.
export type ShelfStyle = {
	height: number,
	levels: { number },
	frame: Color3,
	back: Color3,
	backMaterial: Enum.Material,
	levelMaterial: Enum.Material,
	stockMaterial: Enum.Material,
	facingHeight: NumberRange,
	facings: number, -- product groups per level and side
	emptyChance: number, -- partially stocked shelves look lived-in
	topper: Color3?, -- coloured header strip on top of the shelf
}

local SHELF_STYLES: { [string]: ShelfStyle } = {
	Grains = { height = 8.5, levels = { 0.8, 2.9, 5.0, 7.1 }, frame = Color3.fromRGB(45, 47, 52), back = Color3.fromRGB(210, 210, 205), backMaterial = Enum.Material.SmoothPlastic, levelMaterial = Enum.Material.Metal, stockMaterial = Enum.Material.SmoothPlastic, facingHeight = NumberRange.new(1.3, 1.9), facings = 4, emptyChance = 0.12, topper = Color3.fromRGB(230, 160, 40) },
	Canned = { height = 7.4, levels = { 0.8, 2.5, 4.2, 5.9 }, frame = Color3.fromRGB(70, 40, 38), back = Color3.fromRGB(200, 196, 188), backMaterial = Enum.Material.SmoothPlastic, levelMaterial = Enum.Material.Metal, stockMaterial = Enum.Material.Foil, facingHeight = NumberRange.new(0.8, 1.0), facings = 5, emptyChance = 0.18, topper = Color3.fromRGB(180, 40, 40) },
	Snacks = { height = 8.5, levels = { 0.8, 2.9, 5.0, 7.1 }, frame = Color3.fromRGB(40, 45, 70), back = Color3.fromRGB(215, 215, 220), backMaterial = Enum.Material.SmoothPlastic, levelMaterial = Enum.Material.Metal, stockMaterial = Enum.Material.Plastic, facingHeight = NumberRange.new(1.0, 1.5), facings = 5, emptyChance = 0.1, topper = Color3.fromRGB(240, 200, 50) },
	Drinks = { height = 10, levels = { 0.8, 3.2, 5.6, 8.0 }, frame = Color3.fromRGB(30, 50, 80), back = Color3.fromRGB(190, 200, 210), backMaterial = Enum.Material.SmoothPlastic, levelMaterial = Enum.Material.Metal, stockMaterial = Enum.Material.Glass, facingHeight = NumberRange.new(1.5, 2.0), facings = 4, emptyChance = 0.15, topper = Color3.fromRGB(40, 110, 200) },
	Bakery = { height = 6.5, levels = { 0.8, 2.7, 4.6 }, frame = Color3.fromRGB(110, 75, 45), back = Color3.fromRGB(150, 105, 65), backMaterial = Enum.Material.WoodPlanks, levelMaterial = Enum.Material.Wood, stockMaterial = Enum.Material.Fabric, facingHeight = NumberRange.new(0.8, 1.2), facings = 3, emptyChance = 0.25, topper = Color3.fromRGB(230, 190, 110) },
	Household = { height = 11, levels = { 0.8, 3.4, 6.0, 8.6 }, frame = Color3.fromRGB(55, 60, 62), back = Color3.fromRGB(180, 185, 185), backMaterial = Enum.Material.DiamondPlate, levelMaterial = Enum.Material.Metal, stockMaterial = Enum.Material.Plastic, facingHeight = NumberRange.new(1.4, 2.2), facings = 4, emptyChance = 0.2, topper = Color3.fromRGB(60, 160, 200) },
}
Props.ShelfStyles = SHELF_STYLES

-- Double-sided gondola shelf. Length runs along local Z.
-- Built like a real store gondola: base deck with toe kicks, a centre spine
-- (the "Back" panel - ProductManager's reach check relies on that name) with
-- slotted uprights every 8 studs, shelf boards with a front price channel and
-- price tags, full-height end panels, and a crown on top. Stock is made of
-- individual products (StockModels) grouped in brand facings.
local SECTION = 8 -- studs between uprights (one shelf "bay")

local function yawFor(side: number): CFrame
	-- LookVector toward the customer on that side (+X for side 1, -X for -1)
	return CFrame.Angles(0, -side * math.pi / 2, 0)
end

function Props.shelf(parent: Instance, cf: CFrame, length: number, dept: string, spawn: SpawnSink?): Model
	local model = Builder.model("Shelf_" .. dept, parent)
	Builder.tag(model, "NoClimb") -- shelf-like furniture: players may not stand on it
	local rng = Builder.random()
	local style = SHELF_STYLES[dept] or SHELF_STYLES.Grains
	local depth, height = 5, style.height
	local frame = style.frame
	local channel = Color3.fromRGB(232, 232, 226)
	-- base deck + recessed toe kicks (structure the player collides with)
	Builder.part({ Name = "Kick", Size = Vector3.new(depth - 0.3, 0.8, length), CFrame = local_(cf, 0, 0.4, 0), Color = frame, Parent = model })
	for _, side in { -1, 1 } do
		Builder.decor({ Name = "ToeKick", Size = Vector3.new(0.06, 0.55, length - 0.2), CFrame = local_(cf, side * (depth / 2 - 0.12), 0.3, 0), Color = Props.Colors.ShelfDark, Material = Enum.Material.Metal, Parent = model })
		Builder.decor({ Name = "BaseLip", Size = Vector3.new(0.12, 0.22, length), CFrame = local_(cf, side * (depth / 2 - 0.05), 0.72, 0), Color = channel, Material = Enum.Material.SmoothPlastic, Parent = model })
	end
	-- centre spine
	Builder.part({ Name = "Back", Size = Vector3.new(0.3, height, length), CFrame = local_(cf, 0, height / 2, 0), Color = style.back, Material = style.backMaterial, Parent = model })
	local bays = math.max(1, math.floor(length / SECTION + 0.5))
	local bay = length / bays
	for b = 0, bays do
		local z = -length / 2 + b * bay
		Builder.decor({ Name = "Upright", Size = Vector3.new(0.5, height + 0.1, 0.28), CFrame = local_(cf, 0, (height + 0.1) / 2, z), Color = frame, Material = Enum.Material.Metal, Parent = model })
	end
	-- end panels (full depth, slightly taller) with a department colour stripe
	for _, endSide in { -1, 1 } do
		Builder.part({ Name = "Post", Size = Vector3.new(depth, height + 0.3, 0.3), CFrame = local_(cf, 0, (height + 0.3) / 2, endSide * (length / 2 + 0.15)), Color = frame, Material = Enum.Material.Metal, Parent = model })
		if style.topper then
			Builder.decor({ Name = "EndStripe", Size = Vector3.new(depth * 0.7, 0.5, 0.04), CFrame = local_(cf, 0, height - 0.6, endSide * (length / 2 + 0.32)), Color = style.topper, Parent = model })
		end
		for _, side in { -1, 1 } do
			Builder.decor({ Name = "CornerGuard", Size = Vector3.new(0.12, 1.4, 0.36), CFrame = local_(cf, side * (depth / 2 - 0.04), 0.7, endSide * (length / 2 + 0.15)), Color = Props.Colors.ShelfDark, Material = Enum.Material.Rubber, Parent = model })
		end
	end
	-- crown: overhanging top cap + coloured header strip
	Builder.decor({ Name = "Crown", Size = Vector3.new(depth * 0.55, 0.18, length + 0.6), CFrame = local_(cf, 0, height + 0.55, 0), Color = frame, Material = Enum.Material.Metal, Parent = model })
	if style.topper then
		Builder.decor({ Name = "Topper", Size = Vector3.new(0.6, 0.7, length), CFrame = local_(cf, 0, height + 0.1, 0), Color = style.topper, Material = Enum.Material.SmoothPlastic, Parent = model })
	end
	local front = 1.55 -- stock front edge from the spine; listed products stand in front of it (2.05)
	local maxDepth = front - 0.17
	for li, y in style.levels do
		if li > 1 then
			Builder.part({ Name = "Level", Size = Vector3.new(depth, 0.16, length - 0.2), CFrame = local_(cf, 0, y - 0.08, 0), Color = Props.Colors.ShelfMetal, Material = style.levelMaterial, Parent = model })
		end
		local levelGap = if style.levels[li + 1] then style.levels[li + 1] - y - 0.3 else height - y - 0.25
		for _, side in { -1, 1 } do
			-- price channel on the shelf edge (the old PriceStrip name keeps MaterialPass rules)
			Builder.decor({ Name = "PriceStrip", Size = Vector3.new(0.1, 0.32, length - 0.2), CFrame = local_(cf, side * (depth / 2 + 0.02), y - 0.14, 0), Color = channel, Parent = model })
			-- facings: brand groups of individual products, a bay at a time
			for b = 0, bays - 1 do
				local bayStart = -length / 2 + b * bay + 0.25
				local usable = bay - 0.5
				local groups = rng:NextInteger(1, if usable > 6 then 3 else 2)
				local weights, total = {}, 0
				for g = 1, groups do
					weights[g] = rng:NextNumber(0.7, 1.3)
					total += weights[g]
				end
				local cursor = bayStart
				for g = 1, groups do
					local span = usable * weights[g] / total
					local center = cursor + span / 2
					if rng:NextNumber() > style.emptyChance * 0.5 then
						local rowCF = local_(cf, side * front, y, center) * yawFor(side)
						-- rowCF RightVector runs along -Z for side -1: facing() centres on it, so no sign issue
						StockModels.facing(model, rowCF, span - 0.12, levelGap, maxDepth, dept, rng, nil, y >= 1.5 and y <= 6.5)
						-- one price tag per facing, clipped into the channel
						local tag = Builder.decor({ Name = "PriceTag", Size = Vector3.new(0.04, 0.24, 0.46), CFrame = local_(cf, side * (depth / 2 + 0.08), y - 0.14, center - span / 2 + 0.4), Color = if rng:NextNumber() < 0.2 then Color3.fromRGB(250, 214, 40) else Color3.fromRGB(252, 252, 248), Parent = model })
						local _ = tag
					end
					cursor += span
				end
			end
			-- spawn points on the front lip of the three lower levels
			if spawn and li <= 3 then
				local slots = math.max(2, math.floor(length / 9))
				for sIndex = 1, slots do
					local z = -length / 2 + (sIndex - 0.5) * (length / slots) + rng:NextNumber(-1.2, 1.2)
					spawn(dept, local_(cf, side * 2.05, y, z) * yawFor(side))
				end
			end
		end
	end
	-- life in the aisle: now and then a product knocked onto the floor
	for _, side in { -1, 1 } do
		if rng:NextNumber() < 0.18 then
			local z = rng:NextNumber(-length / 2 + 2, length / 2 - 2)
			local kind = StockModels.pickKind(dept, rng)
			local scheme = StockModels.pickScheme(dept, rng)
			local itemCF = local_(cf, side * (depth / 2 + rng:NextNumber(0.6, 2.2)), 0.05, z) * CFrame.Angles(0, rng:NextNumber(0, 6.28), 0)
			-- build it upright in a scratch model, then tip it over onto its side
			local scratch = Builder.model("Fallen", model)
			StockModels.item(scratch, kind.kind, itemCF, kind.w, kind.d, rng:NextNumber(kind.h.Min, kind.h.Max), scheme, rng)
			scratch.WorldPivot = itemCF -- pivot about the item's base, not the world origin
			scratch:PivotTo(CFrame.new(itemCF.Position + Vector3.new(0, kind.w / 2, 0)) * CFrame.Angles(0, rng:NextNumber(0, 6.28), math.rad(90)))
		end
	end
	return model
end

-- Promotional end cap at the end of an aisle (faces cf.LookVector):
-- a short shelf unit with three levels of stock, a header card and a sale tag.
function Props.endcap(parent: Instance, cf: CFrame, dept: string, label: string?): Model
	local model = Builder.model("Endcap", parent)
	Builder.tag(model, "NoClimb") -- shelf-like furniture: players may not stand on it
	local rng = Builder.random()
	local style = SHELF_STYLES[dept] or SHELF_STYLES.Grains
	local width, depth, height = 4.6, 2.2, 5.6
	local promo = Color3.fromRGB(176, 28, 34)
	Builder.part({ Name = "Base", Size = Vector3.new(width, 0.7, depth), CFrame = local_(cf, 0, 0.35, 0.1), Color = promo, Parent = model })
	Builder.part({ Name = "Back", Size = Vector3.new(width, height, 0.2), CFrame = local_(cf, 0, height / 2, depth / 2), Color = style.back, Material = style.backMaterial, Parent = model })
	for _, sx in { -1, 1 } do
		Builder.decor({ Name = "Post", Size = Vector3.new(0.2, height, depth), CFrame = local_(cf, sx * (width / 2 - 0.1), height / 2, 0.1), Color = style.frame, Material = Enum.Material.Metal, Parent = model })
	end
	local levels = { 0.7, 2.35, 4.0 }
	for li, y in levels do
		if li > 1 then
			Builder.decor({ Name = "Level", Size = Vector3.new(width - 0.4, 0.12, depth - 0.2), CFrame = local_(cf, 0, y - 0.06, 0.1), Color = Props.Colors.ShelfMetal, Material = Enum.Material.Metal, Parent = model })
		end
		Builder.decor({ Name = "PriceStrip", Size = Vector3.new(width - 0.4, 0.26, 0.08), CFrame = local_(cf, 0, y - 0.12, -depth / 2 + 0.06), Color = Color3.fromRGB(250, 214, 40), Parent = model })
		local gap = (if levels[li + 1] then levels[li + 1] else height) - y - 0.25
		local rowCF = local_(cf, 0, y, -depth / 2 + 0.25)
		StockModels.facing(model, rowCF, width - 0.6, gap, depth - 0.4, dept, rng, nil, true)
	end
	local sign = Builder.decor({ Name = "SaleSign", Size = Vector3.new(3.6, 1.3, 0.1), CFrame = local_(cf, 0, height + 0.85, 0), Color = Color3.fromRGB(245, 215, 50), Parent = model })
	Builder.surfaceText(sign, Enum.NormalId.Front, label or "SALE", { color = Color3.fromRGB(150, 20, 20), font = Enum.Font.GothamBlack })
	Builder.surfaceText(sign, Enum.NormalId.Back, label or "SALE", { color = Color3.fromRGB(150, 20, 20), font = Enum.Font.GothamBlack })
	Builder.decor({ Name = "Pole", Size = Vector3.new(0.1, 0.4, 0.1), CFrame = local_(cf, 0, height + 0.1, 0), Color = Color3.fromRGB(40, 40, 40), Parent = model })
	return model
end

-- Stack of hand-held shopping baskets (entrance)
function Props.basketStack(parent: Instance, cf: CFrame, count: number): Model
	local model = Builder.model("BasketStack", parent)
	local colors = { Color3.fromRGB(170, 30, 34), Color3.fromRGB(40, 70, 140) }
	local color = colors[(count % 2) + 1]
	for i = 0, count - 1 do
		local y = 0.15 + i * 0.32
		local rim = local_(cf, 0, y + 0.9, 0) * CFrame.Angles(0, (i % 3 - 1) * 0.03, 0)
		Builder.decor({ Name = "BasketWall", Size = Vector3.new(1.7, 0.9, 1.15), CFrame = rim * CFrame.new(0, -0.45, 0), Color = color, Material = Enum.Material.Plastic, Transparency = 0.15, Parent = model })
		Builder.decor({ Name = "BasketRim", Size = Vector3.new(1.8, 0.08, 1.25), CFrame = rim, Color = color:Lerp(Color3.new(0, 0, 0), 0.25), Parent = model })
	end
	local top = local_(cf, 0, 0.15 + (count - 1) * 0.32 + 1.0, 0)
	Builder.decor({ Name = "BasketHandle", Size = Vector3.new(0.1, 0.1, 1.2), CFrame = top * CFrame.new(-0.6, 0.25, 0), Color = Color3.fromRGB(40, 40, 44), Parent = model })
	Builder.decor({ Name = "BasketHandle", Size = Vector3.new(0.1, 0.1, 1.2), CFrame = top * CFrame.new(0.6, 0.25, 0), Color = Color3.fromRGB(40, 40, 44), Parent = model })
	return model
end

-- Restock boxes on a low dolly, left at the end of an aisle by the night crew
function Props.restockBoxes(parent: Instance, cf: CFrame, dept: string): Model
	local model = Builder.model("RestockBoxes", parent)
	local rng = Builder.random()
	Builder.decor({ Name = "Dolly", Size = Vector3.new(2.4, 0.25, 3.2), CFrame = local_(cf, 0, 0.35, 0), Color = Color3.fromRGB(60, 62, 68), Material = Enum.Material.Metal, Parent = model })
	for _, wx in { -1, 1 } do
		for _, wz in { -1, 1 } do
			Builder.decor({ Name = "Caster", Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.2, 0.35, 0.35), CFrame = local_(cf, wx * 1.0, 0.18, wz * 1.3), Color = Color3.fromRGB(25, 25, 25), Material = Enum.Material.Rubber, Parent = model })
		end
	end
	local y = 0.48
	for i = 1, rng:NextInteger(2, 4) do
		local h = rng:NextNumber(0.9, 1.3)
		local box = Builder.decor({ Name = "Box", Size = Vector3.new(2.1, h, rng:NextNumber(1.4, 1.6)), CFrame = local_(cf, rng:NextNumber(-0.1, 0.1), y + h / 2, rng:NextNumber(-0.7, 0.7)) * CFrame.Angles(0, rng:NextNumber(-0.12, 0.12), 0), Color = C.Cardboard:Lerp(Color3.new(1, 1, 1), rng:NextNumber(0, 0.12)), Material = Enum.Material.Cardboard, Parent = model })
		Builder.decor({ Name = "Tape", Size = Vector3.new(0.3, 0.02, box.Size.Z + 0.01), CFrame = box.CFrame * CFrame.new(0, h / 2 + 0.005, 0), Color = Color3.fromRGB(200, 170, 110), Parent = model })
		if i == 1 then
			local label = Builder.decor({ Name = "BoxLabel", Size = Vector3.new(0.9, 0.5, 0.02), CFrame = box.CFrame * CFrame.new(0, 0, -box.Size.Z / 2 - 0.01), Color = Color3.fromRGB(245, 245, 240), Parent = model })
			Builder.surfaceText(label, Enum.NormalId.Front, string.upper(dept) .. "\nRESTOCK", { color = Color3.fromRGB(30, 30, 30), font = Enum.Font.Code, light = 0.6, pixelsPerStud = 50 })
		end
		y += h
	end
	return model
end

-- Yellow A-frame "wet floor" sign
function Props.wetFloorSign(parent: Instance, cf: CFrame): Model
	local model = Builder.model("WetFloorSign", parent)
	for _, side in { -1, 1 } do
		local panel = Builder.decor({ Name = "Panel", Size = Vector3.new(1.4, 2.4, 0.1), CFrame = local_(cf, 0, 1.15, side * 0.3) * CFrame.Angles(side * math.rad(14), 0, 0), Color = Color3.fromRGB(240, 200, 30), Parent = model })
		Builder.surfaceText(panel, if side < 0 then Enum.NormalId.Front else Enum.NormalId.Back, "CAUTION\nWET FLOOR", { color = Color3.fromRGB(20, 20, 20), font = Enum.Font.GothamBlack })
	end
	return model
end

-- Abandoned stocking cart ("U-boat") with boxes: someone stopped mid-shift
function Props.stockingCart(parent: Instance, cf: CFrame, spilled: boolean?): Model
	local model = Builder.model("StockingCart", parent)
	local rng = Builder.random()
	Builder.part({ Name = "Deck", Size = Vector3.new(2.6, 0.3, 6), CFrame = local_(cf, 0, 0.9, 0), Color = Color3.fromRGB(70, 70, 75), Material = Enum.Material.Metal, Parent = model })
	for _, z in { -3, 3 } do
		Builder.part({ Name = "UFrame", Size = Vector3.new(2.6, 4.2, 0.2), CFrame = local_(cf, 0, 3, z), Color = Color3.fromRGB(70, 70, 75), Material = Enum.Material.Metal, Parent = model })
	end
	for i = 1, 3 do
		Builder.decor({ Name = "Box", Size = Vector3.new(2.2, 1.4, 1.6), CFrame = local_(cf, 0, 1.75 + (i - 1) * 1.42, rng:NextNumber(-1.8, 1.8)) * CFrame.Angles(0, rng:NextNumber(-0.2, 0.2), 0), Color = C.Cardboard, Material = Enum.Material.Cardboard, Parent = model })
	end
	if spilled then
		for _ = 1, 5 do
			Builder.decor({ Name = "Spilled", Size = Vector3.new(rng:NextNumber(0.5, 1), rng:NextNumber(0.3, 0.9), rng:NextNumber(0.5, 1)), CFrame = local_(cf, rng:NextNumber(-4, 4), 0.35, rng:NextNumber(-5, 5)) * CFrame.Angles(rng:NextNumber(0, 1.5), rng:NextNumber(0, 6), 0), Color = goodsColor("Snacks"), Parent = model })
		end
		Builder.decor({ Name = "FallenBox", Size = Vector3.new(2.2, 1.4, 1.6), CFrame = local_(cf, 2.2, 0.7, 1) * CFrame.Angles(0, 0.6, math.rad(90)), Color = C.Cardboard, Material = Enum.Material.Cardboard, Parent = model })
	end
	return model
end

-- Bulletin board with paper notices (SurfaceGui text, no image assets)
function Props.noticeBoard(parent: Instance, cf: CFrame, notices: { string }): Model
	local model = Builder.model("NoticeBoard", parent)
	Builder.decor({ Name = "Cork", Size = Vector3.new(8, 4.6, 0.2), CFrame = cf, Color = Color3.fromRGB(150, 110, 70), Material = Enum.Material.Fabric, Parent = model })
	for i, text in notices do
		local col = (i - 1) % 3
		local row = (i - 1) // 3
		local paper = Builder.decor({ Name = "Notice", Size = Vector3.new(2.2, 1.9, 0.05), CFrame = cf * CFrame.new(-2.6 + col * 2.6, 1.05 - row * 2.1, -0.13) * CFrame.Angles(0, 0, math.rad((i * 37) % 9 - 4)), Color = Color3.fromRGB(235, 232, 220), Parent = model })
		Builder.surfaceText(paper, Enum.NormalId.Front, text, { color = Color3.fromRGB(30, 30, 30), font = Enum.Font.SpecialElite, light = 1, pixelsPerStud = 40 })
	end
	return model
end

-- Long fabric awning (produce section)
function Props.awning(parent: Instance, cf: CFrame, length: number, color: Color3)
	local stripes = math.floor(length / 4)
	for i = 0, stripes - 1 do
		Builder.wedge({ Name = "Awning", Size = Vector3.new(4, 1.6, 4), CFrame = cf * CFrame.new(-length / 2 + 2 + i * 4, 0, 0), Color = if i % 2 == 0 then color else Color3.fromRGB(235, 235, 225), Material = Enum.Material.Fabric, Parent = parent })
	end
end

----------------------------------------------------------------------
-- Refrigerated wall unit, front faces cf.LookVector.
--   Dairy / Drinks / Frozen : reach-in cooler with glass doors, LED mullions
--   Meat                    : open multideck deli case (no doors, air-curtain lip)
--   Bakery                  : warm wooden bakery rack with baskets and a canopy
-- Same footprint (width x 4.5 x 10) and the same spawn points as before:
-- listed products stand on the front of the shelves at y 2.4 / 4.4 / 6.4.
-- Every unit has ONE interior light strip tagged "LightFixture": the existing
-- light system dims it with the store (blackouts, flicker, broken lights).
----------------------------------------------------------------------
local FRIDGE_STYLE: { [string]: { kind: string, body: Color3, liner: Color3, light: Color3, trim: Color3 } } = {
	Dairy = { kind = "doors", body = Color3.fromRGB(226, 229, 233), liner = Color3.fromRGB(214, 220, 226), light = Color3.fromRGB(225, 238, 255), trim = Color3.fromRGB(60, 110, 200) },
	Drinks = { kind = "doors", body = Color3.fromRGB(42, 46, 54), liner = Color3.fromRGB(196, 202, 210), light = Color3.fromRGB(220, 236, 255), trim = Color3.fromRGB(40, 110, 200) },
	Frozen = { kind = "doors", body = Color3.fromRGB(226, 229, 233), liner = Color3.fromRGB(205, 218, 232), light = Color3.fromRGB(210, 232, 255), trim = Color3.fromRGB(40, 90, 170) },
	Meat = { kind = "open", body = Color3.fromRGB(58, 60, 66), liner = Color3.fromRGB(205, 205, 205), light = Color3.fromRGB(255, 236, 232), trim = Color3.fromRGB(170, 40, 40) },
	Bakery = { kind = "bakery", body = Color3.fromRGB(120, 82, 50), liner = Color3.fromRGB(170, 122, 78), light = Color3.fromRGB(255, 214, 160), trim = Color3.fromRGB(230, 190, 110) },
}

function Props.fridge(parent: Instance, cf: CFrame, width: number, dept: string, spawn: SpawnSink?, headerColor: Color3?): Model
	local model = Builder.model("Fridge_" .. dept, parent)
	Builder.tag(model, "NoClimb") -- shelf-like furniture: players may not stand on it
	local rng = Builder.random()
	local style = FRIDGE_STYLE[dept] or FRIDGE_STYLE.Dairy
	local depth, height = 4.5, 10
	local wood = style.kind == "bakery"
	local front = -depth / 2
	-- cabinet: back (Body: cold steam + hum attach here), sides, canopy, plinth
	Builder.part({ Name = "Body", Size = Vector3.new(width, height, 0.6), CFrame = local_(cf, 0, height / 2, depth / 2 - 0.3), Color = style.body, Material = if wood then Enum.Material.WoodPlanks else Enum.Material.Metal, Parent = model })
	Builder.decor({ Name = "Inside", Size = Vector3.new(width - 0.5, height - 2.7, 0.1), CFrame = local_(cf, 0, 1.05 + (height - 2.7) / 2, depth / 2 - 0.65), Color = style.liner, Material = if wood then Enum.Material.Wood else Enum.Material.SmoothPlastic, Parent = model })
	for _, sx in { -1, 1 } do
		Builder.decor({ Name = "Side", Size = Vector3.new(0.25, height, depth), CFrame = local_(cf, sx * (width / 2 - 0.115), height / 2, 0), Color = style.body, Material = if wood then Enum.Material.Wood else Enum.Material.Metal, Parent = model })
	end
	local canopyDepth = if style.kind == "open" then depth + 0.4 else depth
	Builder.part({ Name = "Top", Size = Vector3.new(width, 1.6, canopyDepth), CFrame = local_(cf, 0, height - 0.8, -(canopyDepth - depth) / 2), Color = style.body, Material = if wood then Enum.Material.Wood else Enum.Material.Metal, Parent = model })
	Builder.part({ Name = "Bottom", Size = Vector3.new(width, 1, depth), CFrame = local_(cf, 0, 0.5, 0), Color = if wood then style.body else Props.Colors.ShelfDark, Material = if wood then Enum.Material.Wood else Enum.Material.Metal, Parent = model })
	if not wood then
		-- ventilation grille on the plinth
		for g = 0, 5 do
			Builder.decor({ Name = "Grille", Size = Vector3.new(width - 0.8, 0.06, 0.05), CFrame = local_(cf, 0, 0.2 + g * 0.12, front - 0.02), Color = Color3.fromRGB(28, 30, 34), Material = Enum.Material.Metal, Parent = model })
		end
	end
	-- illuminated header with the department colour
	local header = Builder.decor({ Name = "Header", Size = Vector3.new(width - 0.4, 0.55, 0.1), CFrame = local_(cf, 0, height - 0.75, front - (canopyDepth - depth) - 0.05), Color = headerColor or style.trim, Material = Enum.Material.Neon, Parent = model })
	Builder.tag(header, "FridgeGlow")
	Builder.decor({ Name = "HeaderTrim", Size = Vector3.new(width, 0.12, 0.14), CFrame = local_(cf, 0, height - 0.42, front - (canopyDepth - depth) - 0.05), Color = Props.Colors.ShelfMetal, Material = Enum.Material.Metal, Parent = model })
	-- the interior light strip (one per unit, part of the store light system)
	local strip = Builder.decor({ Name = "FridgeLight", Size = Vector3.new(width - 0.6, 0.1, 0.3), CFrame = local_(cf, 0, height - 1.67, front + 0.45), Color = style.light, Material = Enum.Material.Neon, Parent = model })
	strip:SetAttribute("BaseColor", strip.Color)
	local surface = Instance.new("SurfaceLight")
	surface.Name = "Light"
	surface.Face = Enum.NormalId.Bottom
	surface.Angle = 150
	surface.Range = 10
	surface.Brightness = if wood then 1.3 else 1.8
	surface.Color = style.light
	surface.Shadows = false
	surface.Parent = strip
	strip:SetAttribute("BaseBrightness", surface.Brightness)
	Builder.tag(strip, "LightFixture")
	-- shelves + stock (decor) and listed-product spawn points
	local levels = { 1.0, 2.4, 4.4, 6.4 }
	for li, y in levels do
		local shelfDepth = if style.kind == "open" then depth - 0.9 - li * 0.2 else depth - 1.0 -- open deli case: shelves step back
		if li > 1 then
			Builder.decor({ Name = "FridgeShelf", Size = Vector3.new(width - 0.5, 0.12, shelfDepth), CFrame = local_(cf, 0, y - 0.06, depth / 2 - 0.7 - shelfDepth / 2), Color = if wood then style.liner else Props.Colors.ShelfMetal, Material = if wood then Enum.Material.Wood else Enum.Material.Metal, Parent = model })
			Builder.decor({ Name = "PriceStrip", Size = Vector3.new(width - 0.5, 0.22, 0.06), CFrame = local_(cf, 0, y - 0.1, depth / 2 - 0.7 - shelfDepth - 0.03), Color = if wood then Color3.fromRGB(240, 225, 190) else Color3.fromRGB(236, 236, 230), Parent = model })
		end
		local gap = (if levels[li + 1] then levels[li + 1] else height - 1.8) - y - 0.2
		local stockFront = -0.12 -- listed products (z -0.7) stand in front of the decor stock
		local stockDepth = depth / 2 - 0.7 - stockFront
		local usable = width - 0.8
		local groups = math.max(2, math.floor(usable / 4))
		local span = usable / groups
		for g = 1, groups do
			local x = -usable / 2 + (g - 0.5) * span
			if rng:NextNumber() < 0.93 then
				local rowCF = local_(cf, x, y, stockFront)
				if wood then
					-- wicker basket under the bread
					Builder.decor({ Name = "Basket", Size = Vector3.new(span - 0.3, 0.35, stockDepth), CFrame = rowCF * CFrame.new(0, 0.175, stockDepth / 2), Color = Color3.fromRGB(176, 136, 84), Material = Enum.Material.Fabric, Parent = model })
					StockModels.facing(model, rowCF * CFrame.new(0, 0.35, 0), span - 0.4, gap - 0.35, stockDepth, "Bakery", rng, nil, true)
				else
					StockModels.facing(model, rowCF, span - 0.2, gap, stockDepth, if dept == "Drinks" or dept == "Meat" or dept == "Frozen" then dept else "Dairy", rng, nil, true)
				end
			end
		end
		if spawn and li > 1 then
			local slots = math.max(1, math.floor(width / 4))
			for s = 1, slots do
				local x = -width / 2 + (s - 0.5) * (width / slots) + rng:NextNumber(-0.6, 0.6)
				spawn(dept, local_(cf, x, y, -0.7))
			end
		end
	end
	if style.kind == "doors" then
		local doors = math.max(1, math.floor(width / 3.5))
		local doorWidth = width / doors
		local doorH = height - 2.6
		local doorY = 1 + doorH / 2
		for d = 1, doors do
			local x = -width / 2 + (d - 0.5) * doorWidth
			Builder.part({ Name = "Glass", Size = Vector3.new(doorWidth - 0.3, doorH - 0.3, 0.1), CFrame = local_(cf, x, doorY, front + 0.1), Color = Props.Colors.Glass, Material = Enum.Material.Glass, Transparency = 0.8, Reflectance = 0.1, Parent = model })
			-- door frame: stiles + rails (aluminium), gasket line, handle
			for _, sx in { -1, 1 } do
				Builder.decor({ Name = "Frame", Size = Vector3.new(0.16, doorH, 0.18), CFrame = local_(cf, x + sx * (doorWidth / 2 - 0.08), doorY, front + 0.1), Color = Props.Colors.ShelfMetal, Material = Enum.Material.Metal, Parent = model })
			end
			for _, sy in { -1, 1 } do
				Builder.decor({ Name = "Frame", Size = Vector3.new(doorWidth, 0.18, 0.18), CFrame = local_(cf, x, doorY + sy * (doorH / 2 - 0.09), front + 0.1), Color = Props.Colors.ShelfMetal, Material = Enum.Material.Metal, Parent = model })
			end
			-- door sticker: temperature / "keep closed" label on the frame
			if d % 2 == 1 then
				local sticker = Builder.decor({ Name = "DoorSticker", Size = Vector3.new(0.9, 0.35, 0.02), CFrame = local_(cf, x - doorWidth / 2 + 0.75, 7.2, front - 0.02), Color = Color3.fromRGB(235, 240, 245), Parent = model })
				Builder.surfaceText(sticker, Enum.NormalId.Front, if d % 4 == 1 then "KEEP CLOSED" else "34°F", { color = Color3.fromRGB(40, 90, 170), font = Enum.Font.GothamBold, light = 0.6, pixelsPerStud = 50 })
			end
			Builder.decor({ Name = "DoorHandle", Size = Vector3.new(0.1, 3.2, 0.1), CFrame = local_(cf, x + doorWidth / 2 - 0.42, 4.9, front - 0.12), Color = Color3.fromRGB(205, 208, 212), Material = Enum.Material.Metal, Parent = model })
			for _, hy in { 3.4, 6.4 } do
				Builder.decor({ Name = "HandleMount", Size = Vector3.new(0.1, 0.1, 0.22), CFrame = local_(cf, x + doorWidth / 2 - 0.42, hy, front - 0.02), Color = Color3.fromRGB(205, 208, 212), Material = Enum.Material.Metal, Parent = model })
			end
			-- LED mullion between doors
			if d < doors then
				Builder.decor({ Name = "Mullion", Size = Vector3.new(0.12, doorH - 0.4, 0.06), CFrame = local_(cf, x + doorWidth / 2, doorY, front + 0.22), Color = style.light, Material = Enum.Material.Neon, Transparency = 0.15, Parent = model })
			end
		end
	elseif style.kind == "open" then
		-- air-curtain lip and a stainless bumper rail; mirrored canopy underside
		Builder.decor({ Name = "AirCurtain", Size = Vector3.new(width - 0.4, 0.5, 0.35), CFrame = local_(cf, 0, 1.25, front + 0.25), Color = Color3.fromRGB(40, 42, 48), Material = Enum.Material.Metal, Parent = model })
		Builder.decor({ Name = "Bumper", Size = Vector3.new(width, 0.3, 0.2), CFrame = local_(cf, 0, 1.2, front - 0.08), Color = Color3.fromRGB(200, 204, 210), Material = Enum.Material.Metal, Reflectance = 0.1, Parent = model })
		Builder.decor({ Name = "TrimStripe", Size = Vector3.new(width, 0.25, 0.05), CFrame = local_(cf, 0, 0.75, front - 0.02), Color = style.trim, Parent = model })
	else
		-- bakery: canopy fascia with a scalloped valance
		local scallops = math.floor(width / 1.6)
		for i = 0, scallops - 1 do
			local scallop = Builder.decor({ Name = "Valance", Size = Vector3.new(1.5, 0.5, 0.5), CFrame = local_(cf, -width / 2 + 0.8 + i * (width / scallops), height - 1.85, front - 0.05), Color = if i % 2 == 0 then style.trim else Color3.fromRGB(245, 238, 225), Material = Enum.Material.Fabric, Parent = model })
			local mesh = Instance.new("SpecialMesh")
			mesh.MeshType = Enum.MeshType.Sphere
			mesh.Scale = Vector3.new(1, 1, 0.3)
			mesh.Parent = scallop
		end
		Builder.decor({ Name = "TrimStripe", Size = Vector3.new(width, 0.25, 0.05), CFrame = local_(cf, 0, 0.75, front - 0.02), Color = style.trim, Material = Enum.Material.Wood, Parent = model })
	end
	return model
end

----------------------------------------------------------------------
-- Open "coffin" freezer island. Length along local Z.
-- Listed products lie INSIDE the well (reachable over the low glass guard).
----------------------------------------------------------------------
function Props.chestFreezer(parent: Instance, cf: CFrame, length: number, dept: string, spawn: SpawnSink?): Model
	local model = Builder.model("ChestFreezer", parent)
	Builder.tag(model, "NoClimb") -- shelf-like furniture: players may not stand on it
	local rng = Builder.random()
	local width, height = 5, 3.2
	local wellFloor = height - 1.1
	Builder.part({ Name = "Body", Size = Vector3.new(width, wellFloor, length), CFrame = local_(cf, 0, wellFloor / 2, 0), Color = Props.Colors.FridgeBody, Material = Enum.Material.Metal, Parent = model })
	-- the walls of the well (collide: the cart bumps into the island)
	for _, sx in { -1, 1 } do
		Builder.part({ Name = "FreezerWall", Size = Vector3.new(0.3, height - wellFloor, length), CFrame = local_(cf, sx * (width / 2 - 0.15), wellFloor + (height - wellFloor) / 2, 0), Color = Props.Colors.FridgeBody, Material = Enum.Material.Metal, Parent = model })
		Builder.decor({ Name = "Guard", Size = Vector3.new(0.08, 0.8, length - 0.4), CFrame = local_(cf, sx * (width / 2 - 0.1), height + 0.4, 0), Color = Props.Colors.Glass, Material = Enum.Material.Glass, Transparency = 0.7, Reflectance = 0.1, Parent = model })
		Builder.decor({ Name = "GuardRail", Size = Vector3.new(0.14, 0.1, length - 0.3), CFrame = local_(cf, sx * (width / 2 - 0.1), height + 0.82, 0), Color = Props.Colors.ShelfMetal, Material = Enum.Material.Metal, Parent = model })
		Builder.decor({ Name = "Bumper", Size = Vector3.new(0.2, 0.28, length + 0.1), CFrame = local_(cf, sx * (width / 2 + 0.06), 0.55, 0), Color = Color3.fromRGB(40, 90, 160), Material = Enum.Material.Rubber, Parent = model })
	end
	for _, sz in { -1, 1 } do
		Builder.part({ Name = "EndWall", Size = Vector3.new(width, height - wellFloor, 0.3), CFrame = local_(cf, 0, wellFloor + (height - wellFloor) / 2, sz * (length / 2 - 0.15)), Color = Props.Colors.FridgeBody, Material = Enum.Material.Metal, Parent = model })
	end
	Builder.decor({ Name = "Trim", Size = Vector3.new(width + 0.1, 0.3, length + 0.1), CFrame = local_(cf, 0, 0.15, 0), Color = Color3.fromRGB(40, 90, 160), Material = Enum.Material.Metal, Parent = model })
	Builder.decor({ Name = "Liner", Size = Vector3.new(width - 0.6, 0.05, length - 0.6), CFrame = local_(cf, 0, wellFloor + 0.03, 0), Color = Color3.fromRGB(205, 218, 232), Parent = model })
	-- dividers make bins; each bin holds one product line, lying flat
	local bins = math.max(2, math.floor(length / 6))
	local binLen = (length - 0.6) / bins
	for b = 1, bins - 1 do
		Builder.decor({ Name = "Divider", Size = Vector3.new(width - 0.6, 0.6, 0.06), CFrame = local_(cf, 0, wellFloor + 0.3, -length / 2 + 0.3 + b * binLen), Color = Props.Colors.ShelfMetal, Material = Enum.Material.Metal, Parent = model })
	end
	for b = 1, bins do
		local zc = -length / 2 + 0.3 + (b - 0.5) * binLen
		-- stock rows run along X inside the bin, leaving a free lane in the middle for listed products
		for _, sx in { -1, 1 } do
			-- label side faces the centre lane, depth runs out to the wall
			local rowCF = local_(cf, sx * 0.7, wellFloor + 0.05, zc) * CFrame.Angles(0, sx * math.pi / 2, 0)
			StockModels.facing(model, rowCF, binLen - 0.4, 0.9, 1.3, dept, rng)
		end
	end
	-- frost on the guard rails + the inner cold light
	local strip = Builder.decor({ Name = "FridgeLight", Size = Vector3.new(0.1, 0.1, length - 1), CFrame = local_(cf, 0, height + 0.9, 0), Color = Color3.fromRGB(215, 235, 255), Material = Enum.Material.Neon, Transparency = 0.2, Parent = model })
	strip:SetAttribute("BaseColor", strip.Color)
	local surface = Instance.new("SurfaceLight")
	surface.Name = "Light"
	surface.Face = Enum.NormalId.Bottom
	surface.Angle = 120
	surface.Range = 5
	surface.Brightness = 1.2
	surface.Color = Color3.fromRGB(215, 235, 255)
	surface.Shadows = false
	surface.Parent = strip
	strip:SetAttribute("BaseBrightness", surface.Brightness)
	Builder.tag(strip, "LightFixture")
	Builder.decor({ Name = "LightBar", Size = Vector3.new(0.12, 0.9, 0.12), CFrame = local_(cf, 0, height + 0.45, length / 2 - 0.4), Color = Props.Colors.ShelfMetal, Material = Enum.Material.Metal, Parent = model })
	Builder.decor({ Name = "LightBar", Size = Vector3.new(0.12, 0.9, 0.12), CFrame = local_(cf, 0, height + 0.45, -length / 2 + 0.4), Color = Props.Colors.ShelfMetal, Material = Enum.Material.Metal, Parent = model })
	if spawn then
		for s = 1, math.max(2, math.floor(length / 6)) do
			local z = -length / 2 + s * (length / (math.floor(length / 6) + 1))
			spawn(dept, local_(cf, rng:NextNumber(-0.3, 0.3), wellFloor + 0.08, z) * CFrame.Angles(0, if rng:NextNumber() < 0.5 then math.pi / 2 else -math.pi / 2, 0))
		end
	end
	return model
end

----------------------------------------------------------------------
-- Produce stand: a wooden market table with two angled crates of loose
-- fruit / veg, a lower crate shelf, price cards and a sign post.
----------------------------------------------------------------------
local PRODUCE = {
	{ name = "Apples", color = Color3.fromRGB(190, 30, 35), size = 0.62, shape = "ball" },
	{ name = "Green apples", color = Color3.fromRGB(150, 196, 70), size = 0.6, shape = "ball" },
	{ name = "Oranges", color = Color3.fromRGB(240, 140, 30), size = 0.6, shape = "ball" },
	{ name = "Lemons", color = Color3.fromRGB(245, 222, 70), size = 0.5, shape = "oval" },
	{ name = "Tomatoes", color = Color3.fromRGB(210, 40, 30), size = 0.5, shape = "ball" },
	{ name = "Potatoes", color = Color3.fromRGB(170, 130, 80), size = 0.55, shape = "oval" },
	{ name = "Onions", color = Color3.fromRGB(190, 120, 70), size = 0.55, shape = "ball" },
	{ name = "Limes", color = Color3.fromRGB(90, 160, 50), size = 0.42, shape = "ball" },
	{ name = "Peppers", color = Color3.fromRGB(240, 190, 30), size = 0.55, shape = "oval" },
	{ name = "Cabbage", color = Color3.fromRGB(120, 170, 90), size = 0.95, shape = "ball" },
}

function Props.produceStand(parent: Instance, cf: CFrame, spawn: SpawnSink?): Model
	local model = Builder.model("ProduceStand", parent)
	Builder.tag(model, "NoClimb") -- shelf-like furniture: players may not stand on it
	local rng = Builder.random()
	local wood = Props.Colors.Wood
	-- table body: a slatted wooden cabinet with legs
	Builder.part({ Name = "Base", Size = Vector3.new(7, 2.6, 10), CFrame = local_(cf, 0, 1.3, 0), Color = wood:Lerp(Color3.new(0, 0, 0), 0.25), Material = Enum.Material.WoodPlanks, Parent = model })
	for _, sx in { -1, 1 } do
		for s = 0, 3 do
			Builder.decor({ Name = "Slat", Size = Vector3.new(0.06, 0.5, 9.9), CFrame = local_(cf, sx * 3.52, 0.45 + s * 0.6, 0), Color = wood, Material = Enum.Material.Wood, Parent = model })
		end
		-- lower open crate shelf with sacks / extra stock
		local low = PRODUCE[rng:NextInteger(1, #PRODUCE)]
		for i = 0, 3 do
			local sack = Builder.decor({ Name = "Sack", Size = Vector3.new(1.2, 0.9, 1.6), CFrame = local_(cf, sx * 3.0, 0.45, -3.6 + i * 2.4) * CFrame.Angles(0, rng:NextNumber(-0.2, 0.2), 0), Color = Color3.fromRGB(170, 140, 95), Material = Enum.Material.Fabric, Parent = model })
			local mesh = Instance.new("SpecialMesh")
			mesh.MeshType = Enum.MeshType.Sphere
			mesh.Parent = sack
			Builder.decor({ Name = "SackTop", Shape = Enum.PartType.Ball, Size = Vector3.one * low.size, CFrame = sack.CFrame * CFrame.new(0, 0.4, 0), Color = low.color, Parent = model })
		end
	end
	for _, side in { -1, 1 } do
		local crate = Builder.part({ Name = "Crate", Size = Vector3.new(3.2, 0.8, 9.4), CFrame = local_(cf, side * 1.7, 3.0, 0) * CFrame.Angles(0, 0, side * math.rad(12)), Color = Color3.fromRGB(140, 100, 60), Material = Enum.Material.Wood, Parent = model })
		-- crate rims (slats around the edge)
		for _, rz in { -1, 1 } do
			Builder.decor({ Name = "CrateRim", Size = Vector3.new(3.2, 0.35, 0.15), CFrame = crate.CFrame * CFrame.new(0, 0.5, rz * 4.62), Color = Color3.fromRGB(160, 118, 72), Material = Enum.Material.Wood, Parent = model })
		end
		Builder.decor({ Name = "CrateRim", Size = Vector3.new(0.15, 0.35, 9.4), CFrame = crate.CFrame * CFrame.new(side * 1.53, 0.5, 0), Color = Color3.fromRGB(160, 118, 72), Material = Enum.Material.Wood, Parent = model })
		-- two produce types per crate, heaped loose (two layers, the front half
		-- of each crate is left a bit lower so listed products stay visible)
		for half = -1, 1, 2 do
			local p = PRODUCE[rng:NextInteger(1, #PRODUCE)]
			local cols = math.max(2, math.floor(2.8 / (p.size * 0.95)))
			local rowsN = math.max(3, math.floor(4.3 / (p.size * 0.95)))
			for layer = 0, 1 do
				for r = 0, rowsN - 1 do
					for c = 0, cols - 1 do
						if layer == 1 and rng:NextNumber() < 0.45 then
							continue
						end
						local px = -1.4 + (c + 0.5) * (2.8 / cols) + rng:NextNumber(-0.06, 0.06)
						local pz = half * 2.35 + (r - (rowsN - 1) / 2) * (4.3 / rowsN) + rng:NextNumber(-0.06, 0.06)
						local fruit = Builder.decor({ Name = "Fruit", Shape = Enum.PartType.Ball, Size = Vector3.one * p.size * rng:NextNumber(0.9, 1.08), CFrame = crate.CFrame * CFrame.new(px, 0.4 + p.size * 0.45 + layer * p.size * 0.7, pz), Color = p.color:Lerp(Color3.new(0, 0, 0), rng:NextNumber(0, 0.12)), Material = Enum.Material.SmoothPlastic, Parent = model })
						if p.shape == "oval" then
							local mesh = Instance.new("SpecialMesh")
							mesh.MeshType = Enum.MeshType.Sphere
							mesh.Scale = Vector3.new(0.85, 0.85, 1.25)
							mesh.Parent = fruit
						end
					end
				end
			end
			-- price card on a stick at the crate's outer edge
			local card = Builder.decor({ Name = "PriceCard", Size = Vector3.new(0.05, 0.7, 1.1), CFrame = crate.CFrame * CFrame.new(side * 1.75, 1.0, half * 2.35) * CFrame.Angles(0, 0, side * math.rad(-12)), Color = Color3.fromRGB(250, 248, 236), Parent = model })
			Builder.surfaceText(card, if side > 0 then Enum.NormalId.Right else Enum.NormalId.Left, string.upper(p.name) .. "\n$" .. string.format("%.2f", rng:NextNumber(0.5, 3.5)) .. " /lb", { color = Color3.fromRGB(30, 90, 40), font = Enum.Font.GothamBold, light = 1, pixelsPerStud = 50 })
		end
		if spawn then
			-- on top of the heap (fruit is up to ~1.2 studs deep), not buried in it
			spawn("Produce", crate.CFrame * CFrame.new(0, 1.25, -2.5))
			spawn("Produce", crate.CFrame * CFrame.new(0, 1.25, 2.5))
		end
	end
	return model
end

----------------------------------------------------------------------
-- Checkout lane. Front (customer side) faces cf.LookVector.
----------------------------------------------------------------------
function Props.register(parent: Instance, cf: CFrame, laneNumber: number): Model
	local model = Builder.model("Checkout_" .. laneNumber, parent)
	Builder.tag(model, "NoClimb") -- shelf-like furniture: players may not stand on it
	Builder.part({ Name = "Counter", Size = Vector3.new(3.5, 3.4, 14), CFrame = local_(cf, 0, 1.7, 0), Color = C.Counter, Parent = model })
	Builder.decor({ Name = "Belt", Size = Vector3.new(2.6, 0.1, 8), CFrame = local_(cf, 0, 3.45, -2.5), Color = C.Belt, Material = Enum.Material.Rubber, Parent = model })
	Builder.decor({ Name = "Scanner", Size = Vector3.new(2.6, 0.15, 1.6), CFrame = local_(cf, 0, 3.47, 2.5), Color = Color3.fromRGB(30, 30, 35), Material = Enum.Material.Glass, Parent = model })
	local screen = Builder.decor({ Name = "Screen", Size = Vector3.new(0.2, 1.4, 1.8), CFrame = local_(cf, 1.4, 4.6, 4.6) * CFrame.Angles(0, math.rad(-25), 0), Color = Color3.fromRGB(15, 15, 20), Parent = model })
	Builder.surfaceText(screen, Enum.NormalId.Left, "LANE CLOSED", { color = Color3.fromRGB(200, 60, 50), background = Color3.fromRGB(10, 10, 12), backgroundTransparency = 0, font = Enum.Font.Code, light = 0 })
	Builder.decor({ Name = "ScreenStand", Size = Vector3.new(0.3, 1.2, 0.3), CFrame = local_(cf, 1.4, 3.8, 4.6), Color = C.ShelfDark, Parent = model })
	Builder.part({ Name = "CandyRack", Size = Vector3.new(1.2, 5, 4), CFrame = local_(cf, -2.6, 2.5, 3), Color = C.ShelfDark, Parent = model })
	-- impulse rack: four small shelves of sweets / gum facing the queue
	local rng = Builder.random()
	for i = 1, 4 do
		local y = 0.35 + i * 1.05
		Builder.decor({ Name = "Level", Size = Vector3.new(0.3, 0.06, 3.8), CFrame = local_(cf, -1.9, y - 0.03, 3), Color = C.ShelfMetal, Material = Enum.Material.Metal, Parent = model })
		-- flat bars / packs in the gap between the rack face (x -2.0) and the counter
		StockModels.facing(model, local_(cf, -1.78, y, 3) * CFrame.Angles(0, -math.pi / 2, 0), 3.5, 0.75, 0.22, "Snacks", rng)
	end
	-- belt end roller, divider bar, stainless edges
	Builder.decor({ Name = "BeltRoller", Shape = Enum.PartType.Cylinder, Size = Vector3.new(2.6, 0.22, 0.22), CFrame = local_(cf, 0, 3.42, 1.55), Color = Color3.fromRGB(150, 152, 156), Material = Enum.Material.Metal, Parent = model })
	Builder.decor({ Name = "Divider", Size = Vector3.new(0.18, 0.18, 1.6), CFrame = local_(cf, 0.6, 3.6, -3.5) * CFrame.Angles(0, math.rad(90), 0), Color = Color3.fromRGB(40, 40, 44), Parent = model })
	for _, sx in { -1, 1 } do
		Builder.decor({ Name = "CounterEdge", Size = Vector3.new(0.12, 0.2, 14), CFrame = local_(cf, sx * 1.72, 3.4, 0), Color = C.ShelfMetal, Material = Enum.Material.Metal, Parent = model })
	end
	Builder.decor({ Name = "KickPlate", Size = Vector3.new(3.55, 0.5, 14.05), CFrame = local_(cf, 0, 0.25, 0), Color = Color3.fromRGB(30, 30, 34), Material = Enum.Material.Metal, Parent = model })
	-- card reader on a short stem, cash drawer + keypad, receipt printer
	Builder.decor({ Name = "ReaderStem", Size = Vector3.new(0.12, 0.7, 0.12), CFrame = local_(cf, -1.2, 3.75, 3.9), Color = C.ShelfDark, Parent = model })
	local reader = Builder.decor({ Name = "CardReader", Size = Vector3.new(0.55, 0.75, 0.18), CFrame = local_(cf, -1.2, 4.3, 3.9) * CFrame.Angles(math.rad(-20), math.rad(90), 0), Color = Color3.fromRGB(28, 28, 32), Parent = model })
	Builder.decor({ Name = "ReaderScreen", Size = Vector3.new(0.4, 0.3, 0.02), CFrame = reader.CFrame * CFrame.new(0, 0.15, -0.1), Color = Color3.fromRGB(40, 90, 120), Material = Enum.Material.Neon, Transparency = 0.4, Parent = model })
	Builder.decor({ Name = "Drawer", Size = Vector3.new(1.6, 0.45, 1.6), CFrame = local_(cf, 1.0, 3.62, 5.4), Color = Color3.fromRGB(36, 36, 40), Parent = model })
	Builder.decor({ Name = "Keypad", Size = Vector3.new(0.9, 0.1, 0.6), CFrame = local_(cf, 1.0, 3.9, 5.2) * CFrame.Angles(math.rad(12), 0, 0), Color = Color3.fromRGB(55, 55, 60), Parent = model })
	Builder.decor({ Name = "Printer", Size = Vector3.new(0.6, 0.45, 0.7), CFrame = local_(cf, 0.2, 3.62, 6.3), Color = Color3.fromRGB(230, 230, 228), Parent = model })
	-- bagging carousel at the far end
	Builder.decor({ Name = "BagCarousel", Shape = Enum.PartType.Cylinder, Size = Vector3.new(2.6, 0.18, 0.18), CFrame = local_(cf, 0, 4.7, 6.5) * CFrame.Angles(0, 0, math.pi / 2), Color = C.ShelfMetal, Material = Enum.Material.Metal, Parent = model })
	for b = 0, 2 do
		local a = b * math.pi * 2 / 3
		Builder.decor({ Name = "Bag", Size = Vector3.new(0.9, 1.3, 0.04), CFrame = local_(cf, math.cos(a) * 0.55, 5.2, 6.5 + math.sin(a) * 0.55) * CFrame.Angles(0, -a, 0), Color = Color3.fromRGB(238, 238, 234), Material = Enum.Material.Plastic, Transparency = 0.35, Parent = model })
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
	Builder.tag(model, "NoClimb") -- shelf-like furniture: players may not stand on it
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
	if not withLight then
		-- a lamp with no light source is a switched-off housing - never a
		-- glowing white block that lights nothing
		fixture.Material = Enum.Material.SmoothPlastic
		fixture.Color = Color3.fromRGB(58, 60, 64)
		fixture:SetAttribute("NoLight", true)
	end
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
	light.Enabled = false -- the client switches emergency lights on during outages
	Builder.tag(lamp, "EmergencyLight")
	return lamp
end

----------------------------------------------------------------------
-- Hanging department sign (double sided)
----------------------------------------------------------------------
function Props.hangingSign(parent: Instance, position: Vector3, text: string, yaw: number?, color: Color3?): Part
	local cf = CFrame.new(position) * CFrame.Angles(0, yaw or 0, 0)
	local board = Builder.decor({ Name = "Sign", Size = Vector3.new(14, 2.6, 0.3), CFrame = cf, Color = Color3.fromRGB(28, 28, 32), Parent = parent })
	-- still never collides, but spatial queries see it: the tall creature
	-- measures overhead clearance and ducks its neck under hanging signs
	board.CanQuery = true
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
	Builder.tag(model, "NoClimb") -- shelf-like furniture: players may not stand on it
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
-- Shopping cart (origin = floor under the cart's centre, handle towards +Z).
-- Compact and low: carried in front of the player, the basket rim stays
-- below eye level and the wire walls are see-through, so it barely blocks
-- the view. Five product slots (GameConfig.CartCapacity).
Props.CartSlots = {
	CFrame.new(-0.55, 2.35, -0.9), CFrame.new(0.55, 2.35, -0.9),
	CFrame.new(-0.55, 2.35, 0.25), CFrame.new(0.55, 2.35, 0.25),
	CFrame.new(0, 2.35, 1.3),
}
function Props.cart(parent: Instance, cf: CFrame, index: number): Model
	local model = Builder.model("Cart_" .. index, parent)
	local wire = Color3.fromRGB(196, 200, 206)
	local red = Color3.fromRGB(190, 28, 32)
	local base = Builder.part({
		Name = "Base",
		Size = Vector3.new(2.2, 0.25, 3.6),
		CFrame = cf * CFrame.new(0, 0.75, 0),
		Color = Color3.fromRGB(70, 72, 78),
		Material = Enum.Material.Metal,
		Anchored = false,
		CanCollide = false,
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
	local at = function(x: number, y: number, z: number): CFrame
		return cf * CFrame.new(x, y, z)
	end
	-- invisible collision hull: the cart bumps into shelves (crash = noise)
	welded({ Name = "Hull", Size = Vector3.new(2.5, 1.7, 3.9), CFrame = at(0, 2.35, 0), Transparency = 1, CanCollide = true })
	-- basket: solid floor, wire walls made of a frame + thin bars
	welded({ Name = "BasketBottom", Size = Vector3.new(2.3, 0.08, 3.6), CFrame = at(0, 1.75, 0), Color = wire, Material = Enum.Material.DiamondPlate })
	for _, side in { -1, 1 } do
		welded({ Name = "Rail", Size = Vector3.new(0.12, 0.12, 3.7), CFrame = at(side * 1.15, 3.1, 0), Color = wire, Material = Enum.Material.Metal })
		welded({ Name = "RailLow", Size = Vector3.new(0.08, 0.08, 3.6), CFrame = at(side * 1.15, 2.4, 0), Color = wire, Material = Enum.Material.Metal, Transparency = 0.2 })
		for b = -3, 3 do
			welded({ Name = "Bar", Size = Vector3.new(0.05, 1.35, 0.05), CFrame = at(side * 1.15, 2.43, b * 0.55), Color = wire, Material = Enum.Material.Metal, Transparency = 0.15 })
		end
		-- chassis + caster wheels
		welded({ Name = "Frame", Size = Vector3.new(0.12, 0.12, 3.8), CFrame = at(side * 0.95, 0.65, 0), Color = Color3.fromRGB(90, 92, 98), Material = Enum.Material.Metal })
		welded({ Name = "Leg", Size = Vector3.new(0.1, 1.1, 0.1), CFrame = at(side * 1.05, 1.2, 1.7), Color = wire, Material = Enum.Material.Metal })
		welded({ Name = "Leg", Size = Vector3.new(0.1, 1.1, 0.1), CFrame = at(side * 1.05, 1.2, -1.7), Color = wire, Material = Enum.Material.Metal })
	end
	for _, z in { -1.8, 1.8 } do
		welded({ Name = "RailEnd", Size = Vector3.new(2.3, 0.12, 0.12), CFrame = at(0, 3.1, z), Color = wire, Material = Enum.Material.Metal })
		for b = -2, 2 do
			welded({ Name = "Bar", Size = Vector3.new(0.05, 1.35, 0.05), CFrame = at(b * 0.45, 2.43, z), Color = wire, Material = Enum.Material.Metal, Transparency = 0.15 })
		end
	end
	-- bottom tray
	welded({ Name = "Tray", Size = Vector3.new(1.9, 0.06, 3.2), CFrame = at(0, 0.95, 0), Color = wire, Material = Enum.Material.DiamondPlate, Transparency = 0.3 })
	-- red plastic handle with grip, low enough to stay at the bottom of the view
	local handle = welded({ Name = "Handle", Size = Vector3.new(2.3, 0.22, 0.22), CFrame = at(0, 3.35, 2.25), Color = red, Material = Enum.Material.SmoothPlastic })
	handle.Shape = Enum.PartType.Cylinder
	handle.Size = Vector3.new(2.3, 0.24, 0.24)
	for _, side in { -1, 1 } do
		welded({ Name = "HandleArm", Size = Vector3.new(0.1, 0.1, 0.55), CFrame = at(side * 1.1, 3.25, 2.0), Color = wire, Material = Enum.Material.Metal })
	end
	-- fold-down child seat flap and the store logo plate on the front
	welded({ Name = "SeatFlap", Size = Vector3.new(1.6, 0.05, 0.6), CFrame = at(0, 2.9, 1.55) * CFrame.Angles(math.rad(-25), 0, 0), Color = red, Material = Enum.Material.SmoothPlastic, Transparency = 0.1 })
	local plate = welded({ Name = "Plate", Size = Vector3.new(1.3, 0.5, 0.04), CFrame = at(0, 2.7, -1.84), Color = red })
	Builder.surfaceText(plate, Enum.NormalId.Front, "CART " .. index, { color = Color3.new(1, 1, 1), font = Enum.Font.GothamBold })
	welded({ Name = "Bumper", Size = Vector3.new(2.4, 0.2, 0.2), CFrame = at(0, 0.7, -1.95), Color = Color3.fromRGB(40, 40, 44), Material = Enum.Material.Rubber })
	-- caster wheels (Motor6D so the client can spin them)
	local wheelIndex = 0
	for _, sx in { -1, 1 } do
		for _, sz in { -1, 1 } do
			wheelIndex += 1
			local wheel = Builder.part({
				Name = "Wheel" .. wheelIndex,
				Shape = Enum.PartType.Cylinder,
				Size = Vector3.new(0.25, 0.6, 0.6),
				CFrame = at(sx * 1.0, 0.3, sz * 1.7),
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
	local contents = Instance.new("Model") -- a Model so the client can outline it with one Highlight
	contents.Name = "Contents"
	contents.Parent = model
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
