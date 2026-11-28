--!strict
-- ProductConfig: every collectable product type.
-- shape: how ProductModels builds the item ("bottle", "carton", "box", "can",
--        "sphere", "loaf", "bunch", "block", "bag", "tray", "jar")
-- department: where the product spawns (must match spawn point Department attributes)

export type Product = {
	id: string,
	displayName: string,
	department: string,
	shape: string,
	color: Color3,
	accent: Color3,
	size: Vector3,
	weight: number, -- how loud it is when dropped (0..1)
	icon: string, -- short glyph shown in the HUD list
}

local ProductConfig = {}

local function rgb(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end

ProductConfig.Departments = {
	"Dairy",
	"Bakery",
	"Produce",
	"Canned",
	"Grains",
	"Snacks",
	"Drinks",
	"Meat",
	"Frozen",
}

ProductConfig.DepartmentNames = {
	Dairy = "DAIRY",
	Bakery = "BAKERY",
	Produce = "FRESH PRODUCE",
	Canned = "CANNED GOODS",
	Grains = "CEREAL & GRAINS",
	Snacks = "SNACKS & SWEETS",
	Drinks = "BEVERAGES",
	Meat = "MEAT & DELI",
	Frozen = "FROZEN FOODS",
}

ProductConfig.List = {
	{ id = "Milk", displayName = "Milk Jug", department = "Dairy", shape = "jug", color = rgb(245, 245, 240), accent = rgb(60, 110, 200), size = Vector3.new(1.0, 1.7, 1.0), weight = 0.6, icon = "MLK" },
	{ id = "Eggs", displayName = "Eggs (12)", department = "Dairy", shape = "eggbox", color = rgb(210, 190, 160), accent = rgb(245, 240, 225), size = Vector3.new(1.6, 0.45, 0.8), weight = 0.5, icon = "EGG" },
	{ id = "Butter", displayName = "Butter", department = "Dairy", shape = "block", color = rgb(250, 235, 160), accent = rgb(220, 60, 50), size = Vector3.new(0.9, 0.45, 0.5), weight = 0.2, icon = "BTR" },
	{ id = "Cheese", displayName = "Cheese", department = "Dairy", shape = "block", color = rgb(240, 196, 60), accent = rgb(200, 150, 30), size = Vector3.new(1.2, 0.6, 0.9), weight = 0.35, icon = "CHS" },
	{ id = "Yogurt", displayName = "Yogurt", department = "Dairy", shape = "jar", color = rgb(235, 225, 240), accent = rgb(190, 60, 120), size = Vector3.new(0.7, 0.8, 0.7), weight = 0.3, icon = "YGT" },
	{ id = "Bread", displayName = "Bread", department = "Bakery", shape = "loaf", color = rgb(196, 140, 80), accent = rgb(150, 95, 45), size = Vector3.new(1.8, 0.8, 0.9), weight = 0.2, icon = "BRD" },
	{ id = "Baguette", displayName = "Baguette", department = "Bakery", shape = "baguette", color = rgb(205, 150, 85), accent = rgb(235, 225, 205), size = Vector3.new(2.6, 0.45, 0.45), weight = 0.1, icon = "BGT" },
	{ id = "Cookies", displayName = "Cookies", department = "Bakery", shape = "box", color = rgb(120, 70, 40), accent = rgb(230, 190, 120), size = Vector3.new(1.3, 0.5, 0.9), weight = 0.4, icon = "CKS" },
	{ id = "Apples", displayName = "Apples", department = "Produce", shape = "sphere", color = rgb(190, 30, 35), accent = rgb(80, 140, 50), size = Vector3.new(0.7, 0.7, 0.7), weight = 0.45, icon = "APL" },
	{ id = "Watermelon", displayName = "Watermelon", department = "Produce", shape = "sphere", color = rgb(40, 110, 45), accent = rgb(200, 40, 50), size = Vector3.new(1.6, 1.6, 1.6), weight = 1.0, icon = "WTM" },
	{ id = "Oranges", displayName = "Oranges", department = "Produce", shape = "sphere", color = rgb(245, 140, 30), accent = rgb(70, 130, 50), size = Vector3.new(0.65, 0.65, 0.65), weight = 0.4, icon = "ORG" },
	{ id = "Bananas", displayName = "Bananas", department = "Produce", shape = "bunch", color = rgb(245, 215, 60), accent = rgb(90, 70, 30), size = Vector3.new(1.4, 0.5, 0.7), weight = 0.25, icon = "BNN" },
	{ id = "CannedBeans", displayName = "Canned Beans", department = "Canned", shape = "can", color = rgb(175, 40, 40), accent = rgb(200, 200, 200), size = Vector3.new(0.7, 0.9, 0.7), weight = 0.85, icon = "CAN" },
	{ id = "Soup", displayName = "Tomato Soup", department = "Canned", shape = "can", color = rgb(220, 110, 30), accent = rgb(240, 240, 240), size = Vector3.new(0.7, 0.9, 0.7), weight = 0.85, icon = "SOP" },
	{ id = "Tuna", displayName = "Tuna", department = "Canned", shape = "flatcan", color = rgb(60, 120, 180), accent = rgb(220, 220, 220), size = Vector3.new(0.8, 0.35, 0.8), weight = 0.6, icon = "TNA" },
	{ id = "Cereal", displayName = "Cereal", department = "Grains", shape = "box", color = rgb(230, 160, 40), accent = rgb(40, 90, 170), size = Vector3.new(1.2, 1.7, 0.5), weight = 0.3, icon = "CRL" },
	{ id = "Rice", displayName = "Rice", department = "Grains", shape = "bag", color = rgb(235, 230, 215), accent = rgb(170, 40, 40), size = Vector3.new(1.0, 1.4, 0.6), weight = 0.5, icon = "RCE" },
	{ id = "Coffee", displayName = "Coffee", department = "Grains", shape = "jar", color = rgb(60, 35, 25), accent = rgb(200, 160, 90), size = Vector3.new(0.8, 1.1, 0.8), weight = 0.7, icon = "COF" },
	{ id = "Chocolate", displayName = "Chocolate", department = "Snacks", shape = "block", color = rgb(90, 50, 30), accent = rgb(170, 30, 50), size = Vector3.new(1.1, 0.2, 0.55), weight = 0.15, icon = "CHC" },
	{ id = "Chips", displayName = "Chips", department = "Snacks", shape = "bag", color = rgb(200, 30, 40), accent = rgb(250, 210, 60), size = Vector3.new(1.0, 1.3, 0.5), weight = 0.15, icon = "CHP" },
	{ id = "Water", displayName = "Water", department = "Drinks", shape = "bottle", color = rgb(150, 200, 240), accent = rgb(40, 110, 200), size = Vector3.new(0.6, 1.7, 0.6), weight = 0.6, icon = "H2O" },
	{ id = "Juice", displayName = "Orange Juice", department = "Drinks", shape = "carton", color = rgb(250, 160, 30), accent = rgb(60, 140, 50), size = Vector3.new(0.9, 1.6, 0.9), weight = 0.6, icon = "JCE" },
	{ id = "Soda", displayName = "Cola 2L", department = "Drinks", shape = "bottle", color = rgb(60, 25, 20), accent = rgb(200, 30, 35), size = Vector3.new(0.7, 2.0, 0.7), weight = 0.7, icon = "COL" },
	{ id = "Meat", displayName = "Steak", department = "Meat", shape = "tray", color = rgb(160, 40, 50), accent = rgb(235, 235, 235), size = Vector3.new(1.4, 0.4, 1.0), weight = 0.4, icon = "MT" },
	{ id = "Sausage", displayName = "Sausages", department = "Meat", shape = "tray", color = rgb(170, 80, 60), accent = rgb(240, 240, 240), size = Vector3.new(1.4, 0.4, 1.0), weight = 0.4, icon = "SSG" },
	{ id = "Fries", displayName = "Frozen Fries", department = "Frozen", shape = "bag", color = rgb(230, 200, 60), accent = rgb(40, 80, 160), size = Vector3.new(1.1, 1.4, 0.4), weight = 0.3, icon = "FRS" },
	{ id = "IceCream", displayName = "Ice Cream", department = "Frozen", shape = "jar", color = rgb(250, 230, 200), accent = rgb(110, 60, 40), size = Vector3.new(1.0, 1.0, 1.0), weight = 0.45, icon = "ICE" },
	{ id = "Pizza", displayName = "Frozen Pizza", department = "Frozen", shape = "box", color = rgb(30, 60, 140), accent = rgb(220, 60, 40), size = Vector3.new(1.6, 0.25, 1.6), weight = 0.35, icon = "PZA" },
} :: { Product }

ProductConfig.ById = {} :: { [string]: Product }
ProductConfig.ByDepartment = {} :: { [string]: { Product } }

for _, product in ProductConfig.List do
	ProductConfig.ById[product.id] = product
	local bucket = ProductConfig.ByDepartment[product.department]
	if not bucket then
		bucket = {}
		ProductConfig.ByDepartment[product.department] = bucket
	end
	table.insert(bucket, product)
end

function ProductConfig.get(id: string): Product?
	return ProductConfig.ById[id]
end

return ProductConfig
