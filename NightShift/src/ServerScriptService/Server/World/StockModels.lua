--!strict
-- StockModels: DECORATIVE shelf stock (never collectable, never queried).
-- Collectable products are built by ProductModels and carry a "Product" tag +
-- ProximityPrompt; everything made here is plain decor: CanCollide/CanQuery/
-- CanTouch = false, no shadow, so it can't block players, carts, the monster
-- or the pickup line-of-sight check.
--
-- Every item is 1-2 parts on purpose: a store holds tens of thousands of them.
-- Readability comes from real proportions, per-facing colour schemes, labels
-- shared by a whole facing and a darker "depth" row behind the front row.
--
-- Convention: `cf` = bottom centre of the item, cf.LookVector = the side the
-- item shows to the customer (its label side).

local Builder = require(script.Parent.Builder)
local GameConfig = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared").Config.GameConfig)

local StockModels = {}

export type Scheme = { body: Color3, accent: Color3, cap: Color3 }

local function rgb(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end

-- Neutral invented "house brands": colour schemes per department. No real logos.
StockModels.Schemes = {
	Canned = {
		{ body = rgb(178, 38, 36), accent = rgb(240, 236, 220), cap = rgb(190, 192, 196) },
		{ body = rgb(226, 132, 40), accent = rgb(250, 240, 200), cap = rgb(190, 192, 196) },
		{ body = rgb(70, 112, 62), accent = rgb(235, 225, 160), cap = rgb(190, 192, 196) },
		{ body = rgb(52, 84, 150), accent = rgb(235, 235, 240), cap = rgb(190, 192, 196) },
		{ body = rgb(236, 226, 196), accent = rgb(170, 40, 40), cap = rgb(190, 192, 196) },
		{ body = rgb(120, 40, 60), accent = rgb(240, 200, 80), cap = rgb(190, 192, 196) },
	},
	Grains = {
		{ body = rgb(232, 168, 44), accent = rgb(40, 86, 168), cap = rgb(250, 250, 245) },
		{ body = rgb(196, 52, 44), accent = rgb(250, 230, 120), cap = rgb(250, 250, 245) },
		{ body = rgb(60, 120, 190), accent = rgb(250, 250, 250), cap = rgb(230, 60, 50) },
		{ body = rgb(240, 232, 212), accent = rgb(160, 40, 40), cap = rgb(60, 60, 60) },
		{ body = rgb(110, 160, 60), accent = rgb(250, 240, 200), cap = rgb(80, 50, 30) },
		{ body = rgb(130, 70, 140), accent = rgb(250, 210, 80), cap = rgb(250, 250, 245) },
	},
	Snacks = {
		{ body = rgb(206, 30, 40), accent = rgb(250, 210, 60), cap = rgb(250, 250, 250) },
		{ body = rgb(250, 200, 50), accent = rgb(200, 30, 40), cap = rgb(60, 40, 20) },
		{ body = rgb(80, 46, 28), accent = rgb(240, 200, 120), cap = rgb(200, 40, 50) },
		{ body = rgb(60, 160, 210), accent = rgb(250, 250, 250), cap = rgb(240, 120, 40) },
		{ body = rgb(40, 150, 80), accent = rgb(250, 240, 120), cap = rgb(250, 250, 250) },
		{ body = rgb(140, 50, 170), accent = rgb(250, 210, 230), cap = rgb(250, 250, 250) },
	},
	Drinks = {
		{ body = rgb(150, 205, 240), accent = rgb(40, 110, 200), cap = rgb(40, 110, 200) },
		{ body = rgb(70, 30, 22), accent = rgb(200, 30, 35), cap = rgb(200, 30, 35) },
		{ body = rgb(240, 150, 30), accent = rgb(60, 140, 50), cap = rgb(250, 250, 250) },
		{ body = rgb(120, 200, 80), accent = rgb(250, 250, 250), cap = rgb(40, 120, 50) },
		{ body = rgb(230, 230, 236), accent = rgb(200, 40, 40), cap = rgb(200, 40, 40) },
		{ body = rgb(40, 40, 48), accent = rgb(240, 200, 60), cap = rgb(30, 30, 30) },
	},
	Bakery = {
		{ body = rgb(198, 140, 78), accent = rgb(240, 225, 190), cap = rgb(120, 80, 40) },
		{ body = rgb(170, 110, 58), accent = rgb(235, 220, 180), cap = rgb(200, 60, 50) },
		{ body = rgb(222, 180, 120), accent = rgb(250, 240, 220), cap = rgb(60, 110, 60) },
		{ body = rgb(140, 84, 44), accent = rgb(240, 220, 160), cap = rgb(240, 200, 60) },
	},
	-- body = the fruit / vegetable colour, accent = crate liner / sticker
	Produce = {
		{ body = rgb(190, 30, 35), accent = rgb(80, 140, 50), cap = rgb(90, 60, 30) }, -- red apples
		{ body = rgb(150, 196, 70), accent = rgb(90, 140, 50), cap = rgb(90, 60, 30) }, -- green apples
		{ body = rgb(240, 140, 30), accent = rgb(70, 130, 50), cap = rgb(70, 110, 40) }, -- oranges
		{ body = rgb(245, 222, 70), accent = rgb(110, 150, 60), cap = rgb(90, 70, 30) }, -- lemons
		{ body = rgb(210, 40, 30), accent = rgb(60, 130, 50), cap = rgb(60, 120, 40) }, -- tomatoes
		{ body = rgb(170, 130, 80), accent = rgb(150, 120, 80), cap = rgb(120, 90, 60) }, -- potatoes
		{ body = rgb(120, 60, 110), accent = rgb(80, 130, 60), cap = rgb(80, 120, 60) }, -- red onions / plums
		{ body = rgb(245, 215, 60), accent = rgb(90, 70, 30), cap = rgb(90, 70, 30) }, -- bananas
		{ body = rgb(40, 110, 45), accent = rgb(200, 40, 50), cap = rgb(30, 80, 35) }, -- melons
	},
	Household = {
		{ body = rgb(60, 160, 210), accent = rgb(250, 250, 250), cap = rgb(240, 240, 240) },
		{ body = rgb(240, 240, 240), accent = rgb(60, 120, 200), cap = rgb(60, 120, 200) },
		{ body = rgb(130, 70, 170), accent = rgb(250, 230, 120), cap = rgb(250, 250, 250) },
		{ body = rgb(60, 170, 90), accent = rgb(250, 250, 250), cap = rgb(30, 90, 50) },
		{ body = rgb(240, 120, 40), accent = rgb(250, 250, 250), cap = rgb(40, 40, 40) },
	},
	Dairy = {
		{ body = rgb(245, 245, 240), accent = rgb(60, 110, 200), cap = rgb(60, 110, 200) },
		{ body = rgb(245, 245, 240), accent = rgb(200, 50, 50), cap = rgb(200, 50, 50) },
		{ body = rgb(245, 245, 240), accent = rgb(80, 160, 70), cap = rgb(80, 160, 70) },
		{ body = rgb(250, 232, 150), accent = rgb(200, 60, 50), cap = rgb(250, 250, 245) },
		{ body = rgb(236, 220, 238), accent = rgb(190, 60, 120), cap = rgb(250, 250, 250) },
	},
	Meat = {
		{ body = rgb(168, 44, 54), accent = rgb(238, 238, 238), cap = rgb(240, 200, 60) },
		{ body = rgb(188, 92, 80), accent = rgb(238, 238, 238), cap = rgb(240, 200, 60) },
		{ body = rgb(214, 150, 130), accent = rgb(238, 238, 238), cap = rgb(240, 200, 60) },
		{ body = rgb(140, 36, 40), accent = rgb(238, 238, 238), cap = rgb(240, 200, 60) },
	},
	Frozen = {
		{ body = rgb(40, 70, 150), accent = rgb(230, 230, 240), cap = rgb(220, 60, 40) },
		{ body = rgb(230, 230, 240), accent = rgb(40, 90, 170), cap = rgb(240, 180, 40) },
		{ body = rgb(200, 60, 50), accent = rgb(250, 240, 220), cap = rgb(40, 70, 150) },
		{ body = rgb(250, 220, 90), accent = rgb(40, 80, 160), cap = rgb(250, 250, 250) },
		{ body = rgb(110, 60, 40), accent = rgb(250, 230, 200), cap = rgb(250, 250, 250) },
	},
} :: { [string]: { Scheme } }

-- What a department's facings are made of (weighted list). Sizes are in studs
-- (w = along the shelf, d = into the shelf, h = height range).
export type Kind = { kind: string, w: number, d: number, h: NumberRange, weight: number }
StockModels.Kinds = {
	Canned = {
		{ kind = "can", w = 0.72, d = 0.72, h = NumberRange.new(0.85, 1.0), weight = 5 },
		{ kind = "can", w = 0.9, d = 0.9, h = NumberRange.new(0.45, 0.55), weight = 2 }, -- squat tins
		{ kind = "jar", w = 0.74, d = 0.74, h = NumberRange.new(0.9, 1.15), weight = 2 },
		{ kind = "box", w = 1.0, d = 0.5, h = NumberRange.new(1.2, 1.5), weight = 1 },
	},
	Grains = {
		{ kind = "box", w = 1.25, d = 0.48, h = NumberRange.new(1.6, 1.9), weight = 5 }, -- cereal
		{ kind = "bag", w = 1.0, d = 0.6, h = NumberRange.new(1.2, 1.5), weight = 3 }, -- rice / flour
		{ kind = "jar", w = 0.8, d = 0.8, h = NumberRange.new(1.0, 1.2), weight = 2 }, -- coffee
		{ kind = "box", w = 0.9, d = 0.35, h = NumberRange.new(1.1, 1.3), weight = 2 }, -- pasta
	},
	Snacks = {
		{ kind = "bag", w = 1.05, d = 0.5, h = NumberRange.new(1.2, 1.5), weight = 5 }, -- chips
		{ kind = "box", w = 1.1, d = 0.4, h = NumberRange.new(0.8, 1.1), weight = 3 }, -- crackers
		{ kind = "jar", w = 0.7, d = 0.7, h = NumberRange.new(0.7, 0.9), weight = 1 },
		{ kind = "tube", w = 0.55, d = 0.55, h = NumberRange.new(1.2, 1.35), weight = 1 },
	},
	Drinks = {
		{ kind = "bottle", w = 0.62, d = 0.62, h = NumberRange.new(1.7, 2.0), weight = 5 }, -- 2L
		{ kind = "bottle", w = 0.46, d = 0.46, h = NumberRange.new(1.05, 1.2), weight = 3 }, -- 0.5L
		{ kind = "pack", w = 1.4, d = 0.95, h = NumberRange.new(0.85, 0.95), weight = 2 }, -- can 6-pack
		{ kind = "carton", w = 0.85, d = 0.85, h = NumberRange.new(1.4, 1.6), weight = 2 },
	},
	Bakery = {
		{ kind = "loaf", w = 1.0, d = 1.7, h = NumberRange.new(0.7, 0.85), weight = 4 },
		{ kind = "bag", w = 1.0, d = 0.6, h = NumberRange.new(0.9, 1.2), weight = 2 }, -- buns
		{ kind = "box", w = 1.3, d = 1.0, h = NumberRange.new(0.5, 0.7), weight = 2 }, -- pastry box
	},
	Produce = {
		{ kind = "fruit", w = 0.62, d = 0.62, h = NumberRange.new(0.55, 0.65), weight = 6 },
		{ kind = "bunch", w = 1.4, d = 0.7, h = NumberRange.new(0.45, 0.55), weight = 2 },
		{ kind = "melon", w = 1.5, d = 1.5, h = NumberRange.new(1.35, 1.5), weight = 1 },
		{ kind = "bag", w = 1.0, d = 0.6, h = NumberRange.new(0.9, 1.1), weight = 2 }, -- potato / onion net bags
	},
	Household = {
		{ kind = "jug", w = 1.0, d = 0.7, h = NumberRange.new(1.6, 2.0), weight = 4 }, -- detergent
		{ kind = "bottle", w = 0.6, d = 0.6, h = NumberRange.new(1.3, 1.6), weight = 2 }, -- spray
		{ kind = "roll", w = 0.95, d = 0.95, h = NumberRange.new(1.5, 1.8), weight = 2 }, -- paper towels
		{ kind = "box", w = 1.3, d = 0.8, h = NumberRange.new(1.3, 1.7), weight = 3 },
	},
	Dairy = {
		{ kind = "jug", w = 1.0, d = 1.0, h = NumberRange.new(1.6, 1.75), weight = 4 }, -- milk
		{ kind = "carton", w = 0.8, d = 0.8, h = NumberRange.new(1.3, 1.5), weight = 3 },
		{ kind = "cup", w = 0.7, d = 0.7, h = NumberRange.new(0.6, 0.75), weight = 3 }, -- yogurt
		{ kind = "block", w = 1.0, d = 0.6, h = NumberRange.new(0.4, 0.55), weight = 2 }, -- butter / cheese
	},
	Meat = {
		{ kind = "tray", w = 1.4, d = 1.0, h = NumberRange.new(0.35, 0.45), weight = 5 },
		{ kind = "block", w = 1.2, d = 0.7, h = NumberRange.new(0.5, 0.7), weight = 2 }, -- wrapped deli
	},
	Frozen = {
		{ kind = "flatbox", w = 1.6, d = 1.6, h = NumberRange.new(0.22, 0.3), weight = 3 }, -- pizza
		{ kind = "bag", w = 1.1, d = 0.45, h = NumberRange.new(1.2, 1.4), weight = 3 },
		{ kind = "cup", w = 1.0, d = 1.0, h = NumberRange.new(0.9, 1.0), weight = 2 }, -- ice cream tub
		{ kind = "box", w = 1.2, d = 0.9, h = NumberRange.new(0.4, 0.6), weight = 3 }, -- ready meals
	},
} :: { [string]: { Kind } }

-- A department without its own stock definition must be visible, never
-- silently filled with another department's goods: warn once, then use
-- neutral plain cartons (looks like boxed stock in any aisle).
local warned: { [string]: boolean } = {}
local NEUTRAL_KINDS: { Kind } = { { kind = "box", w = 1.2, d = 0.9, h = NumberRange.new(0.9, 1.3), weight = 1 } }
local NEUTRAL_SCHEMES: { Scheme } = { { body = Color3.fromRGB(165, 125, 80), accent = Color3.fromRGB(235, 225, 205), cap = Color3.fromRGB(120, 90, 60) } }
StockModels.Unsupported = warned

local function supported(dept: string): boolean
	if StockModels.Kinds[dept] and StockModels.Schemes[dept] then
		return true
	end
	if not warned[dept] then
		warned[dept] = true
		warn("[StockModels] no decorative stock defined for department '" .. dept .. "' - using plain cartons. Add it to StockModels.Kinds / Schemes.")
	end
	return false
end
StockModels.supported = supported

function StockModels.pickKind(dept: string, rng: Random): Kind
	local list = if supported(dept) then StockModels.Kinds[dept] else NEUTRAL_KINDS
	local total = 0
	for _, k in list do
		total += k.weight
	end
	local roll = rng:NextNumber() * total
	for _, k in list do
		roll -= k.weight
		if roll <= 0 then
			return k
		end
	end
	return list[1]
end

function StockModels.pickScheme(dept: string, rng: Random): Scheme
	local list = if supported(dept) then StockModels.Schemes[dept] else NEUTRAL_SCHEMES
	return list[rng:NextInteger(1, #list)]
end

local function shade(c: Color3, k: number): Color3
	return Color3.new(math.clamp(c.R * k, 0, 1), math.clamp(c.G * k, 0, 1), math.clamp(c.B * k, 0, 1))
end
StockModels.shade = shade

local function cyl(parent: Instance, name: string, cf: CFrame, height: number, diameter: number, color: Color3, material: Enum.Material?, transparency: number?): Part
	-- upright cylinder whose bottom centre is at cf
	return Builder.decor({
		Name = name,
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(height, diameter, diameter),
		CFrame = cf * CFrame.new(0, height / 2, 0) * CFrame.Angles(0, 0, math.pi / 2),
		Color = color,
		Material = material or Enum.Material.SmoothPlastic,
		Transparency = transparency or 0,
		Parent = parent,
	})
end

local function block(parent: Instance, name: string, cf: CFrame, size: Vector3, color: Color3, material: Enum.Material?, transparency: number?): Part
	return Builder.decor({
		Name = name,
		Size = size,
		CFrame = cf * CFrame.new(0, size.Y / 2, 0),
		Color = color,
		Material = material or Enum.Material.SmoothPlastic,
		Transparency = transparency or 0,
		Parent = parent,
	})
end

-- One decorative item. Returns the number of parts created.
function StockModels.item(parent: Instance, kind: string, cf: CFrame, w: number, d: number, h: number, scheme: Scheme, rng: Random): number
	local body = scheme.body:Lerp(Color3.new(1, 1, 1), rng:NextNumber(0, 0.06))
	if kind == "fruit" or kind == "melon" then
		local fruit = Builder.decor({ Name = "Stock", Shape = Enum.PartType.Ball, Size = Vector3.one * math.min(w, h), CFrame = cf * CFrame.new(0, math.min(w, h) / 2, 0), Color = body:Lerp(Color3.new(0, 0, 0), rng:NextNumber(0, 0.12)), Material = Enum.Material.SmoothPlastic, Parent = parent })
		if kind == "melon" then
			local mesh = Instance.new("SpecialMesh")
			mesh.MeshType = Enum.MeshType.Sphere
			mesh.Scale = Vector3.new(1, 0.92, 1.15)
			mesh.Parent = fruit
		end
		return 1
	elseif kind == "bunch" then
		local bunch = block(parent, "Stock", cf, Vector3.new(w, h, d), body, Enum.Material.SmoothPlastic)
		local mesh = Instance.new("SpecialMesh")
		mesh.MeshType = Enum.MeshType.Sphere
		mesh.Scale = Vector3.new(1, 0.8, 1)
		mesh.Parent = bunch
		bunch.CFrame *= CFrame.Angles(0, 0, rng:NextNumber(-0.15, 0.15))
		return 1
	elseif kind == "can" then
		cyl(parent, "Stock", cf, h, w, body, Enum.Material.SmoothPlastic)
		return 1
	elseif kind == "jar" then
		cyl(parent, "Stock", cf, h * 0.86, w, body, Enum.Material.Glass, 0.15)
		cyl(parent, "StockLid", cf * CFrame.new(0, h * 0.86, 0), h * 0.14, w * 0.96, scheme.cap, Enum.Material.Metal)
		return 2
	elseif kind == "bottle" then
		-- body + shoulder/neck with cap in one tapered piece (ball mesh trick avoided: 2 parts)
		local glassy = d < 0.7
		cyl(parent, "Stock", cf, h * 0.72, w, body, if glassy then Enum.Material.Glass else Enum.Material.SmoothPlastic, if glassy then 0.18 else 0)
		cyl(parent, "StockNeck", cf * CFrame.new(0, h * 0.72, 0), h * 0.28, w * 0.42, scheme.cap, Enum.Material.SmoothPlastic)
		return 2
	elseif kind == "tube" then
		cyl(parent, "Stock", cf, h, w, body, Enum.Material.Foil)
		return 1
	elseif kind == "roll" then
		cyl(parent, "Stock", cf, h, w, Color3.fromRGB(245, 245, 240), Enum.Material.Fabric)
		return 1
	elseif kind == "cup" then
		cyl(parent, "Stock", cf, h, w, body, Enum.Material.SmoothPlastic)
		return 1
	elseif kind == "jug" then
		block(parent, "Stock", cf, Vector3.new(w, h * 0.82, d), body, Enum.Material.SmoothPlastic)
		cyl(parent, "StockNeck", cf * CFrame.new(w * 0.22, h * 0.82, 0), h * 0.18, w * 0.34, scheme.cap, Enum.Material.SmoothPlastic)
		return 2
	elseif kind == "carton" then
		block(parent, "Stock", cf, Vector3.new(w, h * 0.8, d), body, Enum.Material.SmoothPlastic)
		Builder.wedge({ Name = "StockRoof", Size = Vector3.new(w, h * 0.2, d * 0.5), CFrame = cf * CFrame.new(0, h * 0.9, d * 0.25), Color = shade(body, 0.92), Parent = parent })
		return 2
	elseif kind == "loaf" then
		local loaf = block(parent, "Stock", cf, Vector3.new(w, h, d), body, Enum.Material.Sand)
		local mesh = Instance.new("SpecialMesh")
		mesh.MeshType = Enum.MeshType.Sphere
		mesh.Scale = Vector3.new(1, 1.15, 1)
		mesh.Parent = loaf
		return 1
	elseif kind == "tray" then
		block(parent, "Stock", cf, Vector3.new(w, h * 0.5, d), Color3.fromRGB(236, 236, 232), Enum.Material.SmoothPlastic)
		block(parent, "StockMeat", cf * CFrame.new(0, h * 0.5, 0), Vector3.new(w * 0.86, h * 0.5, d * 0.8), body, Enum.Material.Sand)
		return 2
	elseif kind == "pack" then
		-- a shrink-wrapped six pack: 3 cans visible across the front
		block(parent, "Stock", cf, Vector3.new(w, h, d), body, Enum.Material.Foil)
		return 1
	elseif kind == "bag" then
		local bag = block(parent, "Stock", cf, Vector3.new(w, h, d), body, Enum.Material.Plastic)
		bag.CFrame *= CFrame.Angles(rng:NextNumber(-0.12, -0.02), 0, 0)
		return 1
	else -- box, flatbox, block
		block(parent, "Stock", cf, Vector3.new(w, h, d), body, if kind == "block" then Enum.Material.SmoothPlastic else Enum.Material.Cardboard)
		return 1
	end
end

-- A FACING: a row of identical products of one brand, standing side by side.
-- `rowCF` = bottom centre of the facing's FRONT edge, LookVector toward the
-- customer, RightVector along the shelf. Fills `span` studs (minus a gap),
-- then adds one shared label band (boxes / bags / cans) and a darker depth
-- row behind so the shelf reads as several products deep.
-- Level of detail (front -> back):
--   hero = true : eye-level front row, every item gets its own label
--   hero = false: front row of plain products + one shared band per facing
--   always      : one darker block fills the shelf depth behind the front row
local ROUND_LABEL = { can = true, cup = true, tube = true, bottle = true, jar = true }
local FLAT_LABEL = { box = true, bag = true, pack = true, jug = true, carton = true, block = true, flatbox = true }

local function itemLabel(parent: Instance, kind: string, cf: CFrame, w: number, d: number, h: number, scheme: Scheme, rng: Random): number
	if ROUND_LABEL[kind] then
		local bodyH = if kind == "bottle" then h * 0.72 elseif kind == "jar" then h * 0.86 else h
		local bandH = bodyH * (if kind == "bottle" then 0.38 else 0.5)
		local band = cyl(parent, "StockLabel", cf * CFrame.new(0, bodyH * 0.45 - bandH / 2, 0), bandH, w + 0.025, scheme.accent, Enum.Material.SmoothPlastic)
		local _ = band
		return 1
	elseif FLAT_LABEL[kind] and h > 0.3 then
		local labelH = h * rng:NextNumber(0.3, 0.42)
		local y = if kind == "jug" or kind == "carton" then h * 0.32 else h * rng:NextNumber(0.4, 0.55)
		Builder.decor({ Name = "StockLabel", Size = Vector3.new(w * 0.82, labelH, 0.025), CFrame = cf * CFrame.new(0, y, -d / 2 - 0.012), Color = scheme.accent, Parent = parent })
		return 1
	end
	return 0
end

function StockModels.facing(parent: Instance, rowCF: CFrame, span: number, maxHeight: number, maxDepth: number, dept: string, rng: Random, kindOverride: Kind?, hero: boolean?): number
	local kind = kindOverride or StockModels.pickKind(dept, rng)
	local scheme = StockModels.pickScheme(dept, rng)
	local h = math.min(rng:NextNumber(kind.h.Min, kind.h.Max), maxHeight)
	if h < 0.25 then
		return 0
	end
	local gap = 0.04
	local w = kind.w * math.max(1, GameConfig.ShelfStockScale or 1)
	local count = math.floor((span + gap) / (w + gap))
	if count < 1 then
		return 0
	end
	local used = count * w + (count - 1) * gap
	local start = -used / 2 + w / 2
	local d = math.min(kind.d, maxDepth)
	local parts = 0
	-- items that are taller than deep stand one behind the other: draw the
	-- front row as real items, the rows behind as ONE block (depth fill)
	for i = 0, count - 1 do
		-- a few gaps: sold out / taken
		if rng:NextNumber() < 0.04 then
			continue
		end
		local x = start + i * (w + gap)
		local itemCF = rowCF * CFrame.new(x + rng:NextNumber(-0.02, 0.02), 0, d / 2 + rng:NextNumber(0, 0.06)) * CFrame.Angles(0, rng:NextNumber(-0.04, 0.04), 0)
		parts += StockModels.item(parent, kind.kind, itemCF, w, d, h, scheme, rng)
		if hero then
			parts += itemLabel(parent, kind.kind, itemCF, w, d, h, scheme, rng)
		end
	end
	local behind = maxDepth - d
	if behind > 0.4 then
		block(parent, "StockDepth", rowCF * CFrame.new(0, 0, d + behind / 2 + 0.02), Vector3.new(used, h * 0.94, behind - 0.04), shade(scheme.body, 0.55), Enum.Material.SmoothPlastic)
		parts += 1
	end
	-- one printed band for the whole facing (cheap: one part per facing);
	-- flat fronts only - a flat strip in front of round cans would float
	if not hero and (kind.kind == "box" or kind.kind == "bag" or kind.kind == "pack") and h > 0.4 then
		local bandH = h * rng:NextNumber(0.28, 0.4)
		local bandY = h * rng:NextNumber(0.42, 0.6)
		Builder.decor({
			Name = "StockLabel",
			Size = Vector3.new(used * 0.995, bandH, 0.03),
			CFrame = rowCF * CFrame.new(0, bandY, -0.012),
			Color = scheme.accent,
			Material = Enum.Material.SmoothPlastic,
			Parent = parent,
		})
		parts += 1
	end
	return parts
end

return StockModels
