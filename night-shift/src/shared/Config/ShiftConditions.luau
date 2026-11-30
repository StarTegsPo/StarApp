--!strict
-- ShiftConditions: the catalogue of shift conditions and the rules that
-- combine them. Pure (no Roblox services): unit-tested in tests/run.luau.
--
-- Two kinds of conditions:
--   * VOTED   - the crew votes for them in the lobby before the shift
--               (ShiftPrepUI). A condition is active when at least half of
--               the room voted for it. At most MaxVoted are active.
--   * INCIDENT - rolled by the server (ShiftDirector) for a single day:
--               the crew learns about it when the day starts.
--
-- Every condition changes REAL numbers read by the game systems through
-- ShiftConditions.value(active, key, default) - nothing is cosmetic only.
-- Effect keys (who reads them):
--   extraBrokenLights  EventManager (lighting setup)      additive
--   extraQuota         RoundManager (products per day)     additive
--   timeMultiplier     RoundManager (day length)           multiplied
--   extraClosedPassages EventManager (sealed shutters)     additive
--   movementNoise      NoiseManager (player movement)      multiplied
--   monsterHearing     MonsterAI (sensitivity)             multiplied
--   batteries          FlashlightManager (batteries/day)   multiplied
--   eventGap           EventManager (time between events)  multiplied
--   weather            WeatherController / NoiseManager    "Storm" | "Steam"
--   noMusic            AudioController                     flag
--   reward             Economy (shapliki of the shift)     additive percent

export type Condition = {
	id: string,
	kind: string, -- "voted" | "incident"
	name: string,
	short: string, -- one line
	details: string, -- what exactly changes
	difficulty: number, -- 1..3
	reward: number, -- bonus percent of the shift's shapliki
	restrictions: string?,
	incompatible: { string },
	effects: { [string]: any },
	minDay: number?,
}

local ShiftConditions = {}

ShiftConditions.MaxVoted = 2

local LIST: { Condition } = {
	{
		id = "LightsOut",
		kind = "voted",
		name = "BROKEN LIGHTS",
		short = "Half of the store sits in the dark.",
		details = "A quarter more of the ceiling lights are dead. Batteries are placed 50% more often.",
		difficulty = 2,
		reward = 20,
		restrictions = "Not together with STEAM LEAK.",
		incompatible = { "SteamLeak" },
		effects = { extraBrokenLights = 0.25, batteries = 1.5 },
	},
	{
		id = "Stocktake",
		kind = "voted",
		name = "STOCKTAKE",
		short = "Two extra products on every list.",
		details = "Each day's list has 2 more products. The day is 15% longer to make up for it.",
		difficulty = 2,
		reward = 25,
		restrictions = "Not together with RUSH HOUR.",
		incompatible = { "RushHour" },
		effects = { extraQuota = 2, timeMultiplier = 1.15 },
	},
	{
		id = "WetFloors",
		kind = "voted",
		name = "WET FLOORS",
		short = "Every step squeaks.",
		details = "Footsteps are 25% louder for the whole crew. Sneaking matters more than ever.",
		difficulty = 2,
		reward = 20,
		incompatible = {},
		effects = { movementNoise = 1.25 },
	},
	{
		id = "Lockdown",
		kind = "voted",
		name = "LOCKDOWN",
		short = "Two more shutters are sealed.",
		details = "Two extra passages are closed every day: longer routes, fewer escape paths.",
		difficulty = 2,
		reward = 15,
		incompatible = {},
		effects = { extraClosedPassages = 2 },
	},
	{
		id = "Storm",
		kind = "voted",
		name = "THUNDERSTORM",
		short = "Thunder covers your noise - for a moment.",
		details = "Heavy rain outside. Every thunderclap muffles the crew's noise for a few seconds; time your sprints.",
		difficulty = 1,
		reward = 5,
		restrictions = "Not together with SILENT NIGHT.",
		incompatible = { "SilentNight" },
		effects = { weather = "Storm" },
	},
	{
		id = "SteamLeak",
		kind = "voted",
		name = "STEAM LEAK",
		short = "A broken pipe fills the store with steam.",
		details = "Thick haze cuts the view distance. The creature hears 10% better in the damp air.",
		difficulty = 2,
		reward = 20,
		restrictions = "Not together with BROKEN LIGHTS.",
		incompatible = { "LightsOut" },
		effects = { weather = "Steam", monsterHearing = 1.1 },
	},
	{
		id = "SilentNight",
		kind = "voted",
		name = "SILENT NIGHT",
		short = "No music. It hears more.",
		details = "The soundtrack is off and the creature's hearing is 15% sharper.",
		difficulty = 3,
		reward = 30,
		restrictions = "Not together with THUNDERSTORM.",
		incompatible = { "Storm" },
		effects = { noMusic = true, monsterHearing = 1.15 },
	},
	{
		id = "RushHour",
		kind = "voted",
		name = "RUSH HOUR",
		short = "20% less time.",
		details = "Every day is 20% shorter. Plan the route before you move.",
		difficulty = 3,
		reward = 25,
		restrictions = "Not together with STOCKTAKE.",
		incompatible = { "Stocktake" },
		effects = { timeMultiplier = 0.8 },
	},
	-- incidents (rolled by the server, one day at a time)
	{
		id = "FreezerFailure",
		kind = "incident",
		name = "FREEZER FAILURE",
		short = "A compressor in the cold wing is rattling.",
		details = "The broken freezer hums loudly: it covers footsteps near it, but the creature keeps checking on it.",
		difficulty = 1,
		reward = 5,
		incompatible = {},
		effects = { incident = "FreezerFailure" },
	},
	{
		id = "NightDelivery",
		kind = "incident",
		name = "NIGHT DELIVERY",
		short = "Pallets were left in the aisles.",
		details = "Stacks of delivery boxes block parts of some aisles tonight. Every product stays reachable.",
		difficulty = 1,
		reward = 5,
		incompatible = {},
		effects = { incident = "NightDelivery" },
	},
	{
		id = "Restless",
		kind = "incident",
		name = "RESTLESS",
		short = "It barely stops tonight.",
		details = "The creature patrols with fewer pauses and searches a little longer.",
		difficulty = 2,
		reward = 10,
		minDay = 2,
		incompatible = {},
		effects = { incident = "Restless", eventGap = 0.9 },
	},
}

ShiftConditions.List = LIST
ShiftConditions.ById = {} :: { [string]: Condition }
for _, c in LIST do
	ShiftConditions.ById[c.id] = c
end

function ShiftConditions.get(id: any): Condition?
	if type(id) ~= "string" then
		return nil
	end
	return ShiftConditions.ById[id]
end

function ShiftConditions.isVotable(id: any): boolean
	local c = ShiftConditions.get(id)
	return c ~= nil and c.kind == "voted"
end

function ShiftConditions.compatible(a: string, b: string): boolean
	local ca, cb = ShiftConditions.ById[a], ShiftConditions.ById[b]
	if not ca or not cb or a == b then
		return a ~= b
	end
	return table.find(ca.incompatible, b) == nil and table.find(cb.incompatible, a) == nil
end

-- true when `id` can be added to the active list
function ShiftConditions.fits(active: { string }, id: string): boolean
	for _, other in active do
		if not ShiftConditions.compatible(other, id) then
			return false
		end
	end
	return true
end

-- votes: { [voterKey] = { [conditionId] = true } }, memberCount = room size
-- Returns the active list: conditions with >= half of the room's votes,
-- most votes first (catalogue order breaks ties), skipping incompatible
-- ones, at most MaxVoted. Deterministic: every client and the server agree.
function ShiftConditions.resolve(votes: { [any]: { [string]: boolean } }, memberCount: number): ({ string }, { [string]: number })
	local counts: { [string]: number } = {}
	for _, ballot in votes do
		for id, on in ballot do
			if on == true and ShiftConditions.isVotable(id) then
				counts[id] = (counts[id] or 0) + 1
			end
		end
	end
	local needed = math.max(1, math.ceil(math.max(1, memberCount) / 2))
	local order = {}
	for index, c in LIST do
		if (counts[c.id] or 0) >= needed then
			table.insert(order, { id = c.id, votes = counts[c.id], index = index })
		end
	end
	table.sort(order, function(a, b)
		if a.votes ~= b.votes then
			return a.votes > b.votes
		end
		return a.index < b.index
	end)
	local active = {}
	for _, entry in order do
		if #active >= ShiftConditions.MaxVoted then
			break
		end
		if ShiftConditions.fits(active, entry.id) then
			table.insert(active, entry.id)
		end
	end
	return active, counts
end

-- sanitises a list coming from TeleportData / another server
function ShiftConditions.sanitize(list: any): { string }
	local out = {}
	if type(list) ~= "table" then
		return out
	end
	for _, id in list do
		if ShiftConditions.isVotable(id) and #out < ShiftConditions.MaxVoted and ShiftConditions.fits(out, id) then
			table.insert(out, id)
		end
	end
	return out
end

-- one incident for a day (or none), never incompatible with what is active
function ShiftConditions.rollIncident(active: { string }, day: number, roll: number, pick: number): string?
	if roll > 0.6 then
		return nil -- 40% of days have no incident: not every shift is special
	end
	local options = {}
	for _, c in LIST do
		if c.kind == "incident" and day >= (c.minDay or 1) and ShiftConditions.fits(active, c.id) then
			table.insert(options, c.id)
		end
	end
	if #options == 0 then
		return nil
	end
	return options[math.clamp(math.floor(pick * #options) + 1, 1, #options)]
end

local MULTIPLIED = { timeMultiplier = true, movementNoise = true, monsterHearing = true, batteries = true, eventGap = true }

-- combined value of an effect over the active conditions
function ShiftConditions.value(active: { string }, key: string, default: any): any
	local result = default
	for _, id in active do
		local c = ShiftConditions.ById[id]
		local v = c and c.effects[key]
		if v ~= nil then
			if MULTIPLIED[key] then
				result = (result or 1) * v
			elseif type(v) == "number" then
				result = (result or 0) + v
			else
				result = v
			end
		end
	end
	return result
end

-- total reward bonus percent of the active conditions
function ShiftConditions.rewardBonus(active: { string }): number
	local total = 0
	for _, id in active do
		local c = ShiftConditions.ById[id]
		if c then
			total += c.reward
		end
	end
	return total
end

return ShiftConditions
