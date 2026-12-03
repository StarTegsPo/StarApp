--!strict
-- SectorMemory (AI phase 1, option 1B): the creature's LIMITED, FADING memory
-- of where things happened in the store - per 25-stud sector (SectorGrid ids).
--
-- Pure data + math (no Instances): unit-testable and cheap.
--
--   activity   exponential decay: value(t) = value(t0) * 2^(-(t - t0) / HalfLife)
--              -> frame-rate independent, a loud recent sound weighs more than
--              a faint old one, nothing snaps to zero at a sector border
--   episodes   repeated sounds of one kind in one sector within MergeWindow are
--              ONE episode (a running player is not 30 separate "events")
--   checks     when it searched a sector and found nothing, that sector gets a
--              penalty that itself fades (it won't re-check it again and again,
--              but a NEW sound there lifts the interest right back)
--   bounded    at most MaxSectors entries; the weakest are dropped
--
-- It stores ACTIVITY, never a player's position: it says "this area has been
-- busy", not "someone is standing here".

local SectorMemory = {}
SectorMemory.__index = SectorMemory

export type Config = {
	HalfLife: number, -- seconds for activity to halve
	MergeWindow: number, -- seconds: same kind + sector = one episode
	MaxSectors: number,
	CheckPenalty: number, -- 0..1 interest removed right after a fruitless check
	PenaltyHalfLife: number,
	VisualWeight: number, -- a confirmed sighting counts this much activity
	KindWeights: { [string]: number },
	Fresh: number, -- seconds: freshness bands (see :freshness)
	Recent: number,
	Stale: number,
}

export type Entry = {
	value: number,
	at: number, -- time `value` refers to
	lastSound: number,
	lastSeen: number,
	lastChecked: number,
	lastVisited: number,
	penalty: number,
	penaltyAt: number,
	episodes: number,
	kinds: { [string]: number }, -- kind -> time of its last episode
}

export type Memory = typeof(setmetatable({} :: { cfg: Config, cells: { [number]: Entry }, count: number }, SectorMemory))

function SectorMemory.new(cfg: Config): Memory
	return setmetatable({ cfg = cfg, cells = {}, count = 0 }, SectorMemory)
end

local function decayed(value: number, from: number, to: number, halfLife: number): number
	if to <= from then
		return value
	end
	return value * 2 ^ (-(to - from) / halfLife)
end

function SectorMemory.entry(self: Memory, id: number, t: number): Entry
	local e = self.cells[id]
	if not e then
		e = { value = 0, at = t, lastSound = -math.huge, lastSeen = -math.huge, lastChecked = -math.huge, lastVisited = -math.huge, penalty = 0, penaltyAt = t, episodes = 0, kinds = {} }
		self.cells[id] = e
		self.count += 1
		if self.count > self.cfg.MaxSectors then
			self:prune(t)
		end
	end
	return e
end

-- a heard sound (strength = what the creature actually perceived, 0..1+)
function SectorMemory.record(self: Memory, id: number, kind: string, strength: number, t: number)
	local e = self:entry(id, t)
	e.value = decayed(e.value, e.at, t, self.cfg.HalfLife)
	e.at = t
	local weight = self.cfg.KindWeights[kind] or 0.5
	local lastOfKind = e.kinds[kind]
	if lastOfKind and t - lastOfKind < self.cfg.MergeWindow then
		-- same episode: it adds, but only a fraction (a series is not N events)
		e.value += strength * weight * 0.35
	else
		e.value += strength * weight
		e.episodes += 1
	end
	e.kinds[kind] = t
	e.lastSound = t
	e.value = math.min(e.value, 5) -- bounded
end

-- a confirmed SIGHTING in this sector
function SectorMemory.recordSighting(self: Memory, id: number, t: number)
	local e = self:entry(id, t)
	e.value = math.min(decayed(e.value, e.at, t, self.cfg.HalfLife) + self.cfg.VisualWeight, 5)
	e.at = t
	e.lastSeen = t
end

function SectorMemory.markVisited(self: Memory, id: number, t: number)
	local e = self.cells[id]
	if e then
		e.lastVisited = t
	end
end

-- it searched the sector: found = true clears the penalty, false adds one
function SectorMemory.markChecked(self: Memory, id: number, t: number, found: boolean)
	local e = self:entry(id, t)
	e.lastChecked = t
	local current = decayed(e.penalty, e.penaltyAt, t, self.cfg.PenaltyHalfLife)
	e.penalty = if found then 0 else math.min(1, current + self.cfg.CheckPenalty)
	e.penaltyAt = t
end

function SectorMemory.activity(self: Memory, id: number, t: number): number
	local e = self.cells[id]
	return if e then decayed(e.value, e.at, t, self.cfg.HalfLife) else 0
end

-- how worth visiting: activity minus the fading "already checked" penalty;
-- a sound AFTER the last check removes the penalty (new evidence wins)
function SectorMemory.interest(self: Memory, id: number, t: number): number
	local e = self.cells[id]
	if not e then
		return 0
	end
	local value = decayed(e.value, e.at, t, self.cfg.HalfLife)
	local penalty = decayed(e.penalty, e.penaltyAt, t, self.cfg.PenaltyHalfLife)
	if math.max(e.lastSound, e.lastSeen) > e.lastChecked then
		penalty = 0
	end
	return value * (1 - penalty)
end

-- "fresh" | "recent" | "stale" | "expired" (by the newest evidence)
function SectorMemory.freshness(self: Memory, id: number, t: number): string
	local e = self.cells[id]
	if not e then
		return "expired"
	end
	local age = t - math.max(e.lastSound, e.lastSeen)
	if age <= self.cfg.Fresh then
		return "fresh"
	elseif age <= self.cfg.Recent then
		return "recent"
	elseif age <= self.cfg.Stale then
		return "stale"
	end
	return "expired"
end

-- the n most interesting sectors right now: { { id, interest } }
function SectorMemory.top(self: Memory, t: number, n: number, minInterest: number?): { { id: number, interest: number } }
	local list = {}
	for id in self.cells do
		local value = self:interest(id, t)
		if value >= (minInterest or 0.02) then
			table.insert(list, { id = id, interest = value })
		end
	end
	table.sort(list, function(a, b)
		return a.interest > b.interest
	end)
	while #list > n do
		table.remove(list)
	end
	return list
end

-- keep the memory bounded: drop expired and the weakest entries
function SectorMemory.prune(self: Memory, t: number)
	local keep = {}
	for id, e in self.cells do
		table.insert(keep, { id = id, v = decayed(e.value, e.at, t, self.cfg.HalfLife), e = e })
	end
	table.sort(keep, function(a, b)
		return a.v > b.v
	end)
	local cells, count = {}, 0
	for _, k in keep do
		if count < math.floor(self.cfg.MaxSectors * 0.8) and (k.v > 0.005 or t - k.e.lastChecked < 120) then
			cells[k.id] = k.e
			count += 1
		end
	end
	self.cells, self.count = cells, count
end

return SectorMemory
