--!strict
-- ClassConfig: player roles. Data-driven: gameplay systems ask
-- ClassConfig.mod(classId, key, default) for the values they care about, so a
-- new class is just a new entry here (no system needs rewriting).
-- Classes are bought in the shop and equipped from the inventory. They only
-- give advantages (no drawbacks); none is required to win.
--
-- modifier keys (default 1 / false):
--   staminaDrain, staminaRegen   sprint cost / recovery multipliers
--   carry                        items carried without a cart (default GameConfig.CarryCapacity)
--   cartSpeed, cartNoise         pushing speed / rolling squeak multipliers
--   footstepNoise                multiplier for movement noise
--   batteryDrain                 flashlight drain multiplier
--   breakerNoise                 loudness multiplier when restoring power
--   markerRange                  multiplier for product marker range (client)
--   xray                         product outlines visible through shelves (client)
--   technician                   quick breaker restore, can silence alarms, repairs equipment fast
--   intel                        periodic report of the creature's activity

export type ClassDef = {
	id: string,
	name: string,
	icon: string, -- short glyph shown in the class badge (UI draws it, no image asset)
	color: Color3,
	role: string,
	passive: string,
	details: { string }, -- shown in the shop's class view (big, readable)
	price: number, -- Night Tokens in the shop (0 = everyone owns it)
	mods: { [string]: any },
}

local ClassConfig = {}

ClassConfig.Order = { "Universal", "Scout", "Technician", "Courier", "Observer" }

ClassConfig.Classes = {
	Universal = {
		id = "Universal", name = "NIGHT CREW", icon = "NC", color = Color3.fromRGB(200, 200, 205), price = 0,
		role = "Fits any plan.",
		passive = "Steadier breathing and a better battery: sprinting costs 10% less, flashlight lasts 15% longer.",
		details = { "Sprinting costs 10% less stamina", "Flashlight battery lasts 15% longer", "Free - every new crew member has it" },
		mods = { staminaDrain = 0.9, batteryDrain = 0.85 },
	},
	Scout = {
		id = "Scout", name = "SCOUT", icon = "SC", color = Color3.fromRGB(110, 190, 120), price = 300,
		role = "Finds the products.",
		passive = "Sees the outlines of needed products through shelves even on Nightmare, markers twice as far, and sprints longer.",
		details = { "Needed products outlined through shelves (also on Nightmare)", "Product markers visible twice as far on Nightmare", "Sprinting costs 15% less stamina" },
		mods = { markerRange = 2, xray = true, staminaDrain = 0.85 },
	},
	Technician = {
		id = "Technician", name = "TECHNICIAN", icon = "TE", color = Color3.fromRGB(230, 180, 60), price = 400,
		role = "Keeps the store running.",
		passive = "Restores power quickly and quietly, can silence alarms at the breaker, repairs faulty equipment fast.",
		details = { "Turns the power back on in a fraction of the time", "The breaker is 70% quieter when you throw it", "Can silence store alarms", "Repairs jammed checkouts fast" },
		mods = { technician = true, breakerNoise = 0.3 },
	},
	Courier = {
		id = "Courier", name = "COURIER", icon = "CO", color = Color3.fromRGB(110, 160, 230), price = 350,
		role = "Moves the goods.",
		passive = "Pushes the cart 15% faster with a 40% quieter squeak and catches their breath 20% faster.",
		details = { "Moves 15% faster with the cart", "Cart squeak is 40% quieter", "Stamina recovers 20% faster" },
		mods = { cartSpeed = 1.15, cartNoise = 0.6, staminaRegen = 1.2 },
	},
	Observer = {
		id = "Observer", name = "OBSERVER", icon = "OB", color = Color3.fromRGB(200, 110, 210), price = 500,
		role = "Reads the creature.",
		passive = "Gets a report of what the creature is doing and roughly where, every few seconds, and has quieter footsteps.",
		details = { "Every few seconds: what the creature is doing, where and how far", "Own footsteps are 10% quieter", "Flashlight battery lasts 10% longer" },
		mods = { intel = true, footstepNoise = 0.9, batteryDrain = 0.9 },
	},
} :: { [string]: ClassDef }

function ClassConfig.get(id: string?): ClassDef
	return ClassConfig.Classes[id or "Universal"] or ClassConfig.Classes.Universal
end

function ClassConfig.isValid(id: any): boolean
	return type(id) == "string" and ClassConfig.Classes[id] ~= nil
end

function ClassConfig.mod(id: string?, key: string, default: any): any
	local value = ClassConfig.get(id).mods[key]
	if value == nil then
		return default
	end
	return value
end

return ClassConfig
