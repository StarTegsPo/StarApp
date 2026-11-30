--!strict
-- ShopConfig: cosmetics bought with Night Tokens (earned by playing) or
-- granted by promo codes. Cosmetics never change gameplay; classes do (see
-- ClassConfig) and are bought here too.
--   kind "Flashlight": beam colour of your flashlight (seen by everyone)
--   kind "Badge":      title shown next to your name in the lobby

export type Item = { id: string, kind: string, name: string, price: number, color: Color3?, description: string, classId: string? }

local ClassConfig = require(script.Parent.ClassConfig)

local ShopConfig = {}

ShopConfig.Items = {
	{ id = "beam_warm", kind = "Flashlight", name = "Warm Beam", price = 0, color = Color3.fromRGB(255, 244, 220), description = "Standard issue. Reliable." },
	{ id = "beam_cold", kind = "Flashlight", name = "Cold LED", price = 150, color = Color3.fromRGB(200, 225, 255), description = "Crisp, blue-white light." },
	{ id = "beam_sodium", kind = "Flashlight", name = "Sodium", price = 220, color = Color3.fromRGB(255, 185, 110), description = "Parking-lot orange." },
	{ id = "beam_red", kind = "Flashlight", name = "Darkroom Red", price = 350, color = Color3.fromRGB(255, 90, 80), description = "For those who like it grim." },
	{ id = "beam_green", kind = "Flashlight", name = "Night Vision", price = 350, color = Color3.fromRGB(150, 255, 160), description = "Military surplus." },
	{ id = "beam_uv", kind = "Flashlight", name = "Ultraviolet", price = 600, color = Color3.fromRGB(190, 140, 255), description = "Shows stains you'd rather not see." },
	{ id = "badge_none", kind = "Badge", name = "No badge", price = 0, description = "Just your rank." },
	{ id = "badge_owl", kind = "Badge", name = "Night Owl", price = 120, description = "Awake when it is." },
	{ id = "badge_silent", kind = "Badge", name = "Silent Step", price = 250, description = "Shh." },
	{ id = "badge_pilot", kind = "Badge", name = "Cart Pilot", price = 250, description = "Squeak-free since day one." },
	{ id = "badge_helper", kind = "Badge", name = "Here To Help", price = 900, description = "...right?" },
	{ id = "badge_tester", kind = "Badge", name = "Night Tester", price = -1, description = "Promo-code exclusive." },
} :: { Item }

-- classes are shop items too (kind "Class"): bought once, equipped from the inventory
for _, classId in ClassConfig.Order do
	local def = ClassConfig.get(classId)
	table.insert(ShopConfig.Items, { id = "class_" .. classId, kind = "Class", name = def.name, price = def.price, color = def.color, description = def.role, classId = classId })
end

function ShopConfig.classItemId(classId: string): string
	return "class_" .. classId
end

ShopConfig.ById = {} :: { [string]: Item }
for _, item in ShopConfig.Items do
	ShopConfig.ById[item.id] = item
end

ShopConfig.Defaults = { Flashlight = "beam_warm", Badge = "badge_none", Class = "class_Universal" }
-- owned by everyone without buying
ShopConfig.Free = { beam_warm = true, badge_none = true, class_Universal = true }

-- XP / level curve: level n needs 100 * (n-1)^2 total xp
function ShopConfig.levelFor(xp: number): number
	return math.floor(math.sqrt(math.max(0, xp) / 100)) + 1
end

function ShopConfig.xpForLevel(level: number): number
	return 100 * (level - 1) ^ 2
end

return ShopConfig
