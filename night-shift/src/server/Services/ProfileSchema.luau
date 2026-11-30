--!strict
-- ProfileSchema: profile format version + migrations of older saves.
-- Pure (no Roblox services): unit-tested in tests/run.luau.
--
-- version history
--   1  original (tokens, stats, settings)
--   2  + notes (story archive)
--   3  + xp, inventory, equipped, redeemed, class
--   4  + per-category audio settings, highlight setting; schema stored as `schema`
--   5  classes are shop items: the class a player already picked is kept (granted)
--   6  achievements, daily tasks, new stats (powerRestored, hides, chipsEaten, notesFound)
--   7  shapliki (shift currency), shift tools, reward log, shift history, collections, new stats

local ProfileSchema = {}

ProfileSchema.Current = 7

local function setDefault(t: any, k: string, v: any)
	if t[k] == nil then
		t[k] = v
	end
end

-- Each step upgrades a profile from version n to n+1. Steps only ADD or FIX
-- data; they never delete progress.
local STEPS: { [number]: (any) -> () } = {
	[1] = function(p)
		setDefault(p, "notes", {})
	end,
	[2] = function(p)
		setDefault(p, "xp", 0)
		setDefault(p, "inventory", {})
		setDefault(p, "equipped", {})
		setDefault(p, "redeemed", {})
		setDefault(p, "class", "Universal")
		-- everybody owns the default cosmetics
		p.inventory.beam_warm = true
		p.inventory.badge_none = true
	end,
	[3] = function(p)
		p.settings = p.settings or {}
		setDefault(p.settings, "ambientVolume", 0.8)
		setDefault(p.settings, "monsterVolume", 1)
		setDefault(p.settings, "captions", false)
		setDefault(p.settings, "productHighlights", true)
		-- v3 profiles stored the version in `version`; keep tokens sane
		if type(p.tokens) ~= "number" or p.tokens < 0 then
			p.tokens = 0
		end
	end,
	[4] = function(p)
		p.inventory = p.inventory or {}
		p.equipped = p.equipped or {}
		p.inventory.class_Universal = true
		-- before v5 classes were free to pick: whoever already played one keeps it
		if type(p.class) == "string" and p.class ~= "" and p.class ~= "Universal" then
			p.inventory["class_" .. p.class] = true
			setDefault(p.equipped, "Class", "class_" .. p.class)
		end
	end,
	[5] = function(p)
		p.stats = p.stats or {}
		for _, key in { "powerRestored", "hides", "chipsEaten" } do
			setDefault(p.stats, key, 0)
		end
		-- notes already found count toward the Archivist achievement
		local found = 0
		for _ in p.notes or {} do
			found += 1
		end
		setDefault(p.stats, "notesFound", found)
		setDefault(p, "achievements", {})
		setDefault(p, "daily", {})
	end,
	[6] = function(p)
		setDefault(p, "shapliki", 0)
		setDefault(p, "totalShapliki", 0)
		setDefault(p, "items", {})
		setDefault(p, "rewardLog", {})
		setDefault(p, "history", {})
		setDefault(p, "collections", {})
		p.stats = p.stats or {}
		for _, key in { "sideTasks", "conditionShifts", "noiseBombs", "signalsSent" } do
			setDefault(p.stats, key, 0)
		end
		-- collections start from what the player already found
		for noteId in p.notes or {} do
			p.collections["note_" .. tostring(noteId)] = true
		end
	end,
}

-- Returns the migrated profile and the list of applied steps.
function ProfileSchema.migrate(data: any): (any, { number })
	local applied = {}
	if type(data) ~= "table" then
		return data, applied
	end
	local version = tonumber(data.schema) or tonumber(data.version) or 1
	version = math.clamp(math.floor(version), 1, ProfileSchema.Current)
	while version < ProfileSchema.Current do
		local step = STEPS[version]
		if step then
			step(data)
			table.insert(applied, version)
		end
		version += 1
	end
	data.schema = ProfileSchema.Current
	data.version = nil
	return data, applied
end

return ProfileSchema
