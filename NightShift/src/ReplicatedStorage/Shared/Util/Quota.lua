--!strict
-- Quota: pure generator for the daily shopping list.
-- Unit-tested in tests/Quota.spec.luau
--
-- generate(total, productIds, rng, maxTypes) -> { {id=..., need=n}, ... }
-- The total is split across a random selection of product types so that
-- every day asks for a different mix (e.g. 2x Milk, 1x Bread, 2x Apples).

local Quota = {}

export type Entry = { id: string, need: number }

local function shuffle<T>(list: { T }, rng: Random): { T }
	local copy = table.clone(list)
	for i = #copy, 2, -1 do
		local j = rng:NextInteger(1, i)
		copy[i], copy[j] = copy[j], copy[i]
	end
	return copy
end

function Quota.typeCountFor(total: number): number
	-- 5 -> 3 types, 8 -> 4, 12 -> 6, 16 -> 7, 20 -> 8
	return math.clamp(math.floor(total * 0.38 + 1), 1, 9)
end

function Quota.generate(total: number, productIds: { string }, rng: Random, maxTypes: number?): { Entry }
	assert(total >= 1, "quota must be positive")
	assert(#productIds >= 1, "no products")
	local typeCount = math.min(maxTypes or Quota.typeCountFor(total), #productIds, total)
	local chosen = shuffle(productIds, rng)
	local entries: { Entry } = {}
	for i = 1, typeCount do
		entries[i] = { id = chosen[i], need = 1 }
	end
	local remaining = total - typeCount
	while remaining > 0 do
		local entry = entries[rng:NextInteger(1, typeCount)]
		-- cap per type so lists stay varied
		if entry.need < math.max(2, math.ceil(total / typeCount) + 1) then
			entry.need += 1
			remaining -= 1
		end
	end
	table.sort(entries, function(a, b)
		return a.id < b.id
	end)
	return entries
end

function Quota.total(entries: { Entry }): number
	local sum = 0
	for _, entry in entries do
		sum += entry.need
	end
	return sum
end

-- Scales the base day quota by difficulty, never below 1.
function Quota.scaled(base: number, multiplier: number): number
	return math.max(1, math.floor(base * multiplier + 0.5))
end

return Quota
