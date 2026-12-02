--!strict
-- ShopConfig: cosmetics bought with Night Tokens (earned by playing) or
-- granted by promo codes. Cosmetics never change gameplay; classes do (see
-- ClassConfig) and are bought here too.
--   kind "Flashlight": beam colour of your flashlight (seen by everyone)
--   kind "Badge":      title shown next to your name in the lobby
--   kind "CartSkin":   paint of your shopping cart (wire frame = color,
--                      handle / seat / plate = accent). Looks only.

export type Item = { id: string, kind: string, name: string, price: number, color: Color3?, accent: Color3?, material: Enum.Material?, description: string, classId: string? }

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
	-- cart skins (visual only: same size, collision, speed and capacity)
	{ id = "cart_classic", kind = "CartSkin", name = "Store Issue", price = 0, color = Color3.fromRGB(196, 200, 206), accent = Color3.fromRGB(190, 28, 32), description = "Chrome wire, red handle." },
	{ id = "cart_midnight", kind = "CartSkin", name = "Midnight", price = 200, color = Color3.fromRGB(38, 40, 46), accent = Color3.fromRGB(40, 170, 160), description = "Powder-coated black, teal grip." },
	{ id = "cart_mint", kind = "CartSkin", name = "Diner Mint", price = 250, color = Color3.fromRGB(150, 215, 190), accent = Color3.fromRGB(245, 240, 225), description = "Fifties chrome-and-mint." },
	{ id = "cart_rust", kind = "CartSkin", name = "Back Lot", price = 300, color = Color3.fromRGB(130, 82, 52), accent = Color3.fromRGB(70, 70, 66), material = Enum.Material.CorrodedMetal, description = "Found it in the parking lot." },
	{ id = "cart_flame", kind = "CartSkin", name = "Hot Rod", price = 450, color = Color3.fromRGB(30, 30, 32), accent = Color3.fromRGB(240, 120, 30), description = "Black frame, orange handle." },
	{ id = "cart_gold", kind = "CartSkin", name = "Employee Of The Month", price = 900, color = Color3.fromRGB(212, 170, 70), accent = Color3.fromRGB(30, 30, 32), material = Enum.Material.Foil, description = "Gold wire. You earned it." },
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

ShopConfig.Defaults = { Flashlight = "beam_warm", Badge = "badge_none", Class = "class_Universal", CartSkin = "cart_classic" }
-- owned by everyone without buying
ShopConfig.Free = { beam_warm = true, badge_none = true, class_Universal = true, cart_classic = true }

----------------------------------------------------------------------
-- CART CRATE: a transparent in-game roll for cart skins.
-- * paid ONLY with Night Tokens earned by playing (no Robux, nothing to buy)
-- * the odds below are shown in the shop before you open it
-- * the server rolls; the client only plays the reveal of that result
-- * a skin you already own is never "lost": you get `duplicateRefund` tokens
-- * skins never change gameplay
----------------------------------------------------------------------
ShopConfig.CartCrate = {
	id = "crate_carts",
	name = "Cart Crate",
	price = 180,
	duplicateRefund = 90,
	pool = {
		{ itemId = "cart_midnight", weight = 30 },
		{ itemId = "cart_mint", weight = 26 },
		{ itemId = "cart_rust", weight = 22 },
		{ itemId = "cart_flame", weight = 15 },
		{ itemId = "cart_gold", weight = 7 },
	},
}

-- pure: chance (0..1) of every pool entry, in pool order
function ShopConfig.crateOdds(): { { itemId: string, chance: number } }
	local total = 0
	for _, entry in ShopConfig.CartCrate.pool do
		total += entry.weight
	end
	local out = {}
	for _, entry in ShopConfig.CartCrate.pool do
		table.insert(out, { itemId = entry.itemId, chance = entry.weight / total })
	end
	return out
end

-- pure: pick an entry with a 0..1 roll (server passes Random:NextNumber())
function ShopConfig.crateRoll(roll: number): string
	local acc = 0
	for _, entry in ShopConfig.crateOdds() do
		acc += entry.chance
		if roll < acc then
			return entry.itemId
		end
	end
	local pool = ShopConfig.CartCrate.pool
	return pool[#pool].itemId
end

-- XP / level curve: level n needs 100 * (n-1)^2 total xp
function ShopConfig.levelFor(xp: number): number
	return math.floor(math.sqrt(math.max(0, xp) / 100)) + 1
end

function ShopConfig.xpForLevel(level: number): number
	return 100 * (level - 1) ^ 2
end

return ShopConfig
