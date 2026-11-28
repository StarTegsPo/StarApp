--!strict
-- ClassConfig: player roles. Data-driven: gameplay systems ask
-- ClassConfig.mod(classId, key, default) for the values they care about, so a
-- new class is just a new entry here (no system needs rewriting).
-- Every class has a real advantage AND a real limitation; none is required to win.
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
	limitation: string,
	mods: { [string]: any },
}

local ClassConfig = {}

ClassConfig.Order = { "Universal", "Scout", "Technician", "Courier", "Observer" }

ClassConfig.Classes = {
	Universal = {
		id = "Universal", name = "NIGHT CREW", icon = "NC", color = Color3.fromRGB(200, 200, 205),
		role = "Fits any plan.",
		passive = "Steadier breathing and a better battery: sprinting costs 10% less, flashlight lasts 15% longer.",
		limitation = "No special tools or information.",
		mods = { staminaDrain = 0.9, batteryDrain = 0.85 },
	},
	Scout = {
		id = "Scout", name = "SCOUT", icon = "SC", color = Color3.fromRGB(110, 190, 120),
		role = "Finds the products.",
		passive = "Sees product markers twice as far and the outlines of needed products through shelves.",
		limitation = "Light on their feet but out of breath fast: sprinting costs 25% more.",
		mods = { markerRange = 2, xray = true, staminaDrain = 1.25 },
	},
	Technician = {
		id = "Technician", name = "TECHNICIAN", icon = "TE", color = Color3.fromRGB(230, 180, 60),
		role = "Keeps the store running.",
		passive = "Restores power quickly and quietly, can silence alarms at the breaker, repairs faulty equipment fast.",
		limitation = "Heavy toolbelt: can carry only 2 items by hand.",
		mods = { technician = true, breakerNoise = 0.3, carry = 2 },
	},
	Courier = {
		id = "Courier", name = "COURIER", icon = "CO", color = Color3.fromRGB(110, 160, 230),
		role = "Moves the goods.",
		passive = "Carries 5 items by hand; pushes carts 15% faster with a 40% quieter squeak.",
		limitation = "Slow to catch their breath: stamina regenerates 30% slower.",
		mods = { carry = 5, cartSpeed = 1.15, cartNoise = 0.6, staminaRegen = 0.7 },
	},
	Observer = {
		id = "Observer", name = "OBSERVER", icon = "OB", color = Color3.fromRGB(200, 110, 210),
		role = "Reads the creature.",
		passive = "Gets a report of what the creature is doing and roughly where, every few seconds, and can warn the team.",
		limitation = "Distracted: own footsteps are 15% louder.",
		mods = { intel = true, footstepNoise = 1.15 },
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
