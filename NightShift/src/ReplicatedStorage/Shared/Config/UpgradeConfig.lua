--!strict
-- UpgradeConfig: team upgrades voted on between shifts. Each one changes HOW
-- the crew can play (quieter carts, more light, extra hiding spots...), never
-- just "+damage". They stack for the rest of the match.
--   kind "mult": multiplies the system default; kind "add": adds to it.

export type Upgrade = { id: string, name: string, description: string, key: string, kind: string, value: number }

local UpgradeConfig = {}

UpgradeConfig.List = {
	{ id = "OiledWheels", name = "OILED WHEELS", description = "Cart squeak -25%. Carts become a real option during the hunt.", key = "cartNoise", kind = "mult", value = 0.75 },
	{ id = "FreshBatteries", name = "FRESH BATTERIES", description = "+2 batteries hidden in the store each shift.", key = "extraBatteries", kind = "add", value = 2 },
	{ id = "SpareKeys", name = "SPARE LOCKER KEYS", description = "+15% of the hiding spots are usable.", key = "hideSpots", kind = "add", value = 0.15 },
	{ id = "StoreMap", name = "STORE MAP", description = "Product markers are visible 50% farther.", key = "markerRange", kind = "mult", value = 1.5 },
	{ id = "SoftSoles", name = "SOFT SOLES", description = "Everyone's footsteps are 10% quieter.", key = "footstepNoise", kind = "mult", value = 0.9 },
	{ id = "SecondWind", name = "SECOND WIND", description = "Stamina recovers 20% faster.", key = "staminaRegen", kind = "mult", value = 1.2 },
} :: { Upgrade }

-- no hiding spots in this build (GameConfig.HidingEnabled): no locker keys
if not require(script.Parent.GameConfig).HidingEnabled then
	for i = #UpgradeConfig.List, 1, -1 do
		if UpgradeConfig.List[i].key == "hideSpots" then
			table.remove(UpgradeConfig.List, i)
		end
	end
end

UpgradeConfig.ById = {} :: { [string]: Upgrade }
for _, upgrade in UpgradeConfig.List do
	UpgradeConfig.ById[upgrade.id] = upgrade
end

-- Combine all chosen upgrades for one key (pure, unit-tested)
function UpgradeConfig.combine(chosen: { string }, key: string, default: number): number
	local value = default
	for _, id in chosen do
		local u = UpgradeConfig.ById[id]
		if u and u.key == key then
			if u.kind == "mult" then
				value *= u.value
			else
				value += u.value
			end
		end
	end
	return value
end

-- Majority vote; ties are broken by the order of the offer (deterministic)
function UpgradeConfig.tally(offer: { string }, votes: { [any]: string }): string?
	if #offer == 0 then
		return nil
	end
	local counts: { [string]: number } = {}
	for _, id in votes do
		if table.find(offer, id) then
			counts[id] = (counts[id] or 0) + 1
		end
	end
	local best, bestCount = offer[1], -1
	for _, id in offer do
		if (counts[id] or 0) > bestCount then
			best, bestCount = id, counts[id] or 0
		end
	end
	return best
end

return UpgradeConfig
