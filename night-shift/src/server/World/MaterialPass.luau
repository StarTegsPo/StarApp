--!strict
-- MaterialPass: one visual style for NIGHT SHIFT. Runs once after the store
-- is built and gives every surface a deliberate Roblox material (no plain
-- default plastic left on structure / equipment): brushed metal for frames
-- and equipment, laminate for counters, reflective glass for doors and
-- fridges, rubber for wheels. Built-in materials only (no texture assets),
-- so the cost is zero. Rules match by part name; colours are kept.

local MaterialPass = {}

type Rule = { material: Enum.Material, reflectance: number? }

-- exact part names -> material
local RULES: { [string]: Rule } = {
	-- shelving
	Kick = { material = Enum.Material.Metal },
	Post = { material = Enum.Material.Metal },
	Level = { material = Enum.Material.Metal, reflectance = 0.04 },
	PriceStrip = { material = Enum.Material.SmoothPlastic },
	Topper = { material = Enum.Material.Plastic },
	-- refrigeration
	Body = { material = Enum.Material.Metal, reflectance = 0.06 },
	Frame = { material = Enum.Material.Metal },
	Trim = { material = Enum.Material.Metal, reflectance = 0.08 },
	Glass = { material = Enum.Material.Glass, reflectance = 0.12 },
	Lid = { material = Enum.Material.Glass, reflectance = 0.12 },
	FridgeShelf = { material = Enum.Material.Metal },
	-- front end / staff
	Counter = { material = Enum.Material.Plastic },
	DeskTop = { material = Enum.Material.Plastic },
	ServiceDesk = { material = Enum.Material.Plastic },
	Belt = { material = Enum.Material.Rubber },
	Door = { material = Enum.Material.Metal },
	DoorPanel = { material = Enum.Material.Metal },
	ServerRack = { material = Enum.Material.Metal, reflectance = 0.03 },
	Cabinet = { material = Enum.Material.Metal },
	Generator = { material = Enum.Material.Metal },
	SteelTable = { material = Enum.Material.Metal, reflectance = 0.1 },
	Oven = { material = Enum.Material.Metal, reflectance = 0.06 },
	Bench = { material = Enum.Material.Wood },
	-- carts
	Base = { material = Enum.Material.Metal },
	Rail = { material = Enum.Material.Metal, reflectance = 0.15 },
	Bar = { material = Enum.Material.Metal, reflectance = 0.1 },
	Handle = { material = Enum.Material.Plastic },
	Bumper = { material = Enum.Material.Rubber },
}

-- name prefix rules (models / numbered parts)
local PREFIX: { { string } } = {
	{ "Wheel", "Rubber" },
	{ "Rack", "Metal" },
	{ "Pipe", "Metal" },
	{ "Duct", "Metal" },
}

function MaterialPass.apply(root: Instance): number
	local changed = 0
	for _, d in root:GetDescendants() do
		if not d:IsA("BasePart") or d.Transparency >= 1 then
			continue
		end
		local rule = RULES[d.Name]
		if not rule then
			for _, entry in PREFIX do
				if string.sub(d.Name, 1, #entry[1]) == entry[1] then
					rule = { material = (Enum.Material :: any)[entry[2]] }
					break
				end
			end
		end
		-- only replace the untextured defaults: explicit materials chosen by
		-- the builders (wood floors, tiles, cardboard...) stay as they are
		if rule and (d.Material == Enum.Material.SmoothPlastic or d.Material == Enum.Material.Plastic or d.Material == rule.material) then
			if d.Material ~= rule.material then
				d.Material = rule.material
				changed += 1
			end
			if rule.reflectance and d.Reflectance == 0 then
				d.Reflectance = rule.reflectance
			end
		end
	end
	return changed
end

MaterialPass.Rules = RULES
return MaterialPass
