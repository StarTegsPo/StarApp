--!nocheck
-- Rules of the master-spec systems (pure modules, against the Roblox mock for
-- Vector3 / Color3): shift conditions, shapliki economy, notification queue,
-- the creature's sound memory, shift tools, optional tasks, collections,
-- music layers.
--   python3 tests/bundle.py && luau tests/systems.spec.luau
local R = require("./mock/Roblox")
local T = require("./TestKit")
local Loader = require("./mock/Loader")
local requireModule, Shared = Loader.requireModule, Loader.Shared
local V = R.Vector3.new

local ShiftConditions = requireModule(Shared.Config.ShiftConditions)
local Economy = requireModule(Shared.Util.Economy)
local NotificationQueue = requireModule(Shared.Util.NotificationQueue)
local SoundMemory = requireModule(Shared.Util.SoundMemory)
local ItemConfig = requireModule(Shared.Config.ItemConfig)
local SideTaskConfig = requireModule(Shared.Config.SideTaskConfig)
local CollectionConfig = requireModule(Shared.Config.CollectionConfig)
local MonsterConfig = requireModule(Shared.Config.MonsterConfig)
local MusicPatterns = requireModule(Shared.Config.MusicPatterns)
local DifficultyConfig = requireModule(Shared.Config.DifficultyConfig)

print("ShiftConditions")
T.test("votes: half of the crew activates a condition, at most 2, never incompatible ones", function()
	-- 4 players: 2 votes needed
	local votes = {
		a = { Stocktake = true, RushHour = true },
		b = { Stocktake = true, RushHour = true },
		c = { WetFloors = true },
		d = {},
	}
	local active, counts = ShiftConditions.resolve(votes, 4)
	T.eq(counts.Stocktake, 2)
	T.eq(#active, 1, "Stocktake and RushHour are incompatible: only one runs")
	T.eq(active[1], "Stocktake", "tie -> catalogue order")
	T.ok(table.find(active, "WetFloors") == nil, "1 vote of 4 is not enough")
	-- max 2
	local many = { a = { LightsOut = true, WetFloors = true }, b = { Lockdown = true, WetFloors = true } }
	local two = ShiftConditions.resolve(many, 2)
	T.ok(#two <= ShiftConditions.MaxVoted, "never more than " .. ShiftConditions.MaxVoted)
	T.eq(two[1], "WetFloors", "most votes first")
	-- incidents can't be voted
	local none = ShiftConditions.resolve({ a = { FreezerFailure = true } }, 1)
	T.eq(#none, 0)
end)
T.test("every incompatibility is declared both ways and every pair checked", function()
	for _, c in ShiftConditions.List do
		for _, other in c.incompatible do
			T.ok(ShiftConditions.get(other), c.id .. " names an unknown condition " .. other)
			T.eq(ShiftConditions.compatible(c.id, other), false)
			T.eq(ShiftConditions.compatible(other, c.id), false)
		end
		T.ok(c.details ~= "" and c.short ~= "" and c.difficulty >= 1 and c.difficulty <= 3, c.id .. " fully described")
		T.ok(next(c.effects) ~= nil, c.id .. " changes something real")
	end
end)
T.test("effects combine: multiplied, added, flags; sanitize drops forged lists", function()
	T.eq(ShiftConditions.value({ "Stocktake" }, "extraQuota", 0), 2)
	T.eq(ShiftConditions.value({ "Stocktake" }, "timeMultiplier", 1), 1.15)
	T.eq(ShiftConditions.value({ "RushHour" }, "timeMultiplier", 1), 0.8)
	T.eq(ShiftConditions.value({}, "timeMultiplier", 1), 1, "no condition = default")
	T.eq(ShiftConditions.value({ "SilentNight" }, "noMusic", false), true)
	local h = ShiftConditions.value({ "SilentNight", "SteamLeak" }, "monsterHearing", 1)
	T.ok(math.abs(h - 1.15 * 1.1) < 1e-6, "multiplied " .. h)
	T.eq(ShiftConditions.rewardBonus({ "Stocktake", "WetFloors" }), 45)
	local clean = ShiftConditions.sanitize({ "Stocktake", "RushHour", "FreezerFailure", "Nope", 5, "WetFloors", "Lockdown" })
	T.eq(#clean, 2)
	T.eq(clean[1], "Stocktake")
	T.eq(clean[2], "WetFloors")
	T.eq(#ShiftConditions.sanitize("garbage"), 0)
end)
T.test("incidents: compatible with the vote, respect their first day, sometimes none", function()
	local none = 0
	for i = 0, 99 do
		local id = ShiftConditions.rollIncident({ "LightsOut" }, 1, (i % 10) / 10, i / 100)
		if id == nil then
			none += 1
		else
			local c = ShiftConditions.get(id)
			T.eq(c.kind, "incident")
			T.ok((c.minDay or 1) <= 1, id .. " before its first day")
			T.ok(ShiftConditions.fits({ "LightsOut" }, id))
		end
	end
	T.ok(none > 20 and none < 60, "about 40% of days without an incident: " .. none)
	T.ok(DifficultyConfig.get("Nightmare").advanced ~= nil, "Nightmare has the advanced director")
	for _, id in { "Easy", "Normal", "Hard" } do
		T.eq(DifficultyConfig.get(id).advanced, nil, id .. " is never changed by it")
	end
end)

print("Economy (shapliki)")
T.test("a shift pays for what was done; a failed shift pays nothing", function()
	local base = { completed = true, products = 4, sideTasks = 1, livesLost = 0, teamAllAlive = true, victory = false, conditionBonus = 0, difficultyMultiplier = 1 }
	local total, lines = Economy.shiftReward(base)
	local R2 = Economy.Rules
	T.eq(total, R2.Completed + 4 * R2.PerProduct + R2.SideTask + R2.NoLivesLost + R2.TeamAllAlive)
	T.ok(#lines >= 4, "breakdown for the results screen")
	local failed = table.clone(base)
	failed.completed = false
	T.eq((Economy.shiftReward(failed)), 0, "no reward for just joining / losing")
	local hard = table.clone(base)
	hard.conditionBonus = 50
	hard.difficultyMultiplier = 1.75
	T.ok((Economy.shiftReward(hard)) > total, "conditions and difficulty pay more")
	local huge = table.clone(base)
	huge.products = 10000
	T.eq((Economy.shiftReward(huge)), R2.MaxPerShift, "capped")
end)
T.test("a reward id is paid once; the log stays bounded", function()
	local log = {}
	T.eq(Economy.alreadyPaid(log, "run1:d1"), false)
	Economy.markPaid(log, "run1:d1")
	T.eq(Economy.alreadyPaid(log, "run1:d1"), true)
	T.eq(Economy.alreadyPaid(log, "run1:d2"), false)
	for i = 1, 200 do
		Economy.markPaid(log, "x" .. i)
	end
	T.eq(#log, Economy.LogSize)
end)

print("NotificationQueue")
T.test("every message disappears by itself, duplicates refresh, max 3 visible", function()
	local q = NotificationQueue.new()
	local now = 0
	q:push("A", "info", nil, now)
	q:push("A", "info", nil, now + 0.5) -- duplicate on screen: refresh, no stacking
	T.eq(#q.visible, 1)
	q:push("B", "warning", 99, now) -- duration clamped
	q:push("C", "success", 0, now)
	q:push("D", "info", nil, now)
	T.eq(#q.visible, 3, "max 3 on screen")
	T.eq(#q.queue, 1, "the 4th waits")
	for _, n in q.visible do
		T.ok(n.duration >= NotificationQueue.MinDuration and n.duration <= NotificationQueue.MaxDuration, "duration clamped")
	end
	-- after the longest possible duration everything is gone
	for t = 1, 40 do
		q:update(now + t)
	end
	T.eq(#q.visible, 0, "nothing stays on screen")
	T.eq(#q.queue, 0)
end)
T.test("priorities: a danger message pushes out an old low one; clear() empties all", function()
	local q = NotificationQueue.new()
	q:push("i1", "info", 8, 0)
	q:push("i2", "info", 8, 0)
	q:push("i3", "info", 8, 0)
	local events = q:push("RUN", "danger", nil, 0.5) -- too early to replace (min read time)
	T.eq(#q.visible, 3)
	q:update(2)
	local shown = false
	for _, n in q.visible do
		if n.text == "RUN" then
			shown = true
		end
	end
	T.ok(shown, "danger replaced an info after its minimum read time")
	local hide = q:clear()
	T.ok(#hide >= 3)
	T.eq(#q.visible, 0)
	-- the same text right after it was shown (and gone) is not repeated
	q:push("X", "success", 2, 10)
	q:update(12.5)
	T.eq(#q.visible, 0, "expired")
	q:push("X", "success", 2, 13)
	T.eq(#q.visible + #q.queue, 0, "no spam of the same text within the dedupe window")
	q:push("X", "success", 2, 15)
	T.eq(#q.visible, 1, "shown again later")
	local _ = events
end)

print("SoundMemory")
T.test("person-like sounds keep its interest; repeated decoys bore it", function()
	local mem = SoundMemory.new(MonsterConfig.SoundKinds)
	local pos = V(10, 0, 10)
	local steps = mem:interest("Movement", pos, 0)
	T.eq(steps, 1, "footsteps: full interest")
	local first = mem:interest("Decoy", pos, 0)
	for i = 1, 3 do
		mem:add(pos, 0.5, "Decoy", nil, i, 3)
	end
	local later = mem:interest("Decoy", pos, 4)
	T.ok(later < first * 0.5, string.format("habituated %.2f -> %.2f", first, later))
	T.ok(later >= first * mem.options.habituationFloor - 1e-6, "never zero: a decoy still works a little")
	T.ok(mem:interest("Decoy", V(300, 0, 300), 4) == first, "a decoy elsewhere is fresh again")
	T.ok(mem:interest("Decoy", pos, 200) == first, "it forgets after a while")
	T.ok(mem:interest("Mechanical", pos, 0) < mem:interest("Body", pos, 0), "a machine is less interesting than a person")
end)
T.test("memory levels fade; direction from two sounds of the same source; failed searches", function()
	local mem = SoundMemory.new(MonsterConfig.SoundKinds, { duration = 100 })
	local src = {}
	mem:add(V(0, 0, 0), 0.8, "Movement", src, 0, 2)
	local e = mem:add(V(10, 0, 0), 0.8, "Movement", src, 2, 2)
	T.ok(e.direction and e.direction.X > 0.9, "direction of movement")
	T.eq(mem:level(e, 3), "exact")
	T.eq(mem:level(e, 20), "approx")
	T.eq(mem:level(e, 40), "direction")
	T.eq(mem:level(e, 70), "stale")
	T.ok(mem:confidenceOf(e, 50) < mem:confidenceOf(e, 3), "confidence fades")
	T.ok(mem:best(10) ~= nil)
	mem:markFailed(V(10, 0, 0), 10)
	T.ok(mem:recentlyFailed(V(15, 0, 0), 20), "that corner was just searched")
	T.eq(mem:best(20), nil, "it does not go back to a corner it searched in vain")
	T.eq(mem:recentlyFailed(V(15, 0, 0), 200), false, "...for a while")
end)
T.test("search points: expanding rings, pushed ahead along the direction", function()
	local rng = T.Random.new(3)
	local pts = SoundMemory.searchPoints(V(0, 0, 0), 5, 26, V(1, 0, 0), rng)
	T.eq(#pts, 5)
	local sum = 0
	for _, p in pts do
		sum += p.X
	end
	T.ok(sum / 5 > 3, "ahead of the source on average: " .. sum / 5)
	T.ok((pts[5] - V(0, 0, 0)).Magnitude > 4, "later points spread wider")
end)
T.test("every noise kind the game emits is classified", function()
	for _, kind in { "Movement", "Body", "Cart", "Drop", "Door", "Hazard", "Event", "Hide", "Interact", "Mechanical", "Decoy" } do
		local def = MonsterConfig.SoundKinds[kind]
		T.ok(def and def.likelihood > 0 and def.likelihood <= 1, kind)
	end
end)

print("Items / optional tasks / collections / music")
T.test("noise bomb: buy rules (balance, stack) and use rules (limit, cooldown)", function()
	local bomb = ItemConfig.get("NoiseBomb")
	T.ok(bomb and bomb.cost > 0 and bomb.perShift >= 1 and bomb.cooldown > 0)
	T.eq((ItemConfig.canBuy(bomb, bomb.cost - 1, 0)), false, "not enough shapliki")
	T.eq((ItemConfig.canBuy(bomb, 9999, bomb.maxOwned)), false, "stack full")
	T.eq((ItemConfig.canBuy(bomb, bomb.cost, 0)), true)
	T.eq((ItemConfig.canBuy(nil, 9999, 0)), false, "unknown item")
	T.eq((ItemConfig.canUse(bomb, 0, 0, 100, -math.huge)), false, "none owned")
	T.eq((ItemConfig.canUse(bomb, 3, bomb.perShift, 100, -math.huge)), false, "shift limit")
	T.eq((ItemConfig.canUse(bomb, 3, 0, 100, 95)), false, "cooldown")
	T.eq((ItemConfig.canUse(bomb, 3, 0, 100, 100 - bomb.cooldown)), true)
end)
T.test("optional tasks: different types and zones, deterministic per seed", function()
	local a = SideTaskConfig.plan(42, 2, SideTaskConfig.Zones)
	local b = SideTaskConfig.plan(42, 2, SideTaskConfig.Zones)
	T.eq(#a, 2)
	T.ok(a[1].type ~= a[2].type and a[1].zone ~= a[2].zone, "different")
	T.eq(a[1].type, b[1].type)
	T.eq(a[2].zone, b[2].zone, "same seed, same tasks")
	for _, id in SideTaskConfig.Order do
		T.ok(SideTaskConfig.Types[id], id)
	end
end)
T.test("collections are built from the real content and count progress", function()
	local have, total = CollectionConfig.progress({ note_N01 = true, note_N02 = true }, "Notes")
	T.eq(have, 2)
	T.eq(total, 12)
	local _, products = CollectionConfig.progress({}, "Products")
	T.ok(products >= 20, "every product of the store: " .. products)
	local _, conds = CollectionConfig.progress({}, "Conditions")
	T.eq(conds, #ShiftConditions.List)
	for _, e in CollectionConfig.Entries do
		T.ok(e.id ~= "" and e.name ~= "" and e.how ~= "", "complete entry " .. e.id)
	end
end)
T.test("music: silent stretches in the store theme; tension layers join only when tense", function()
	local p = MusicPatterns.Patterns.Shopping
	local calm, tense = 0, 0
	for step = 1, p.stepsPerBar * 8 do
		calm += #MusicPatterns.notesAt(p, step, 0)
		tense += #MusicPatterns.notesAt(p, step, 1)
	end
	T.ok(tense > calm, "more notes when tense")
	local silent = 0
	for step = p.stepsPerBar * 8 + 1, p.stepsPerBar * 12 do
		silent += #MusicPatterns.notesAt(p, step, 1)
	end
	T.eq(silent, 0, "bars 9-12 are silence")
end)

local failures = T.summary()
if failures > 0 then error("system tests failed") end
