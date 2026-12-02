--!strict
-- SoundMemory: what the blind creature remembers about what it HEARD.
-- Pure (Vector3 + numbers only): MonsterAI owns one, tests check it.
--
--   * every heard sound is classified (MonsterConfig.SoundKinds): how likely
--     it is that a PERSON made it, and whether it is a repetitive / mechanical
--     noise it gets used to (habituation)
--   * each memory has a confidence that fades with age, and a level:
--       exact     loud + close + fresh: it knows the spot quite well
--       approx    an area around the spot
--       direction it only knows roughly where it came from / went
--       stale     old: no longer used
--   * two sounds of the same source a few seconds apart give the source's
--     DIRECTION of movement (used to place search points ahead of it)
--   * failed searches are remembered so it does not search the same corner
--     again and again

local SoundMemory = {}
SoundMemory.__index = SoundMemory

export type KindDef = { class: string, likelihood: number, habituate: boolean }
export type Entry = {
	position: Vector3,
	strength: number,
	confidence: number,
	kind: string,
	source: any,
	time: number,
	error: number,
	direction: Vector3?,
}

SoundMemory.Defaults = {
	size = 10,
	duration = 240,
	habituationWindow = 40,
	habituationRadius = 35,
	habituationStep = 0.7, -- each recent similar sound multiplies interest by this
	habituationFloor = 0.3,
	failedWindow = 70,
	failedRadius = 30,
	directionWindow = 8,
}

function SoundMemory.new(kinds: { [string]: KindDef }, options: { [string]: number }?)
	local self = setmetatable({}, SoundMemory)
	self.kinds = kinds
	self.options = table.clone(SoundMemory.Defaults)
	local overrides: { [string]: number } = options or {}
	for k, v in overrides do
		self.options[k] = v
	end
	self.entries = {} :: { Entry }
	self.recent = {} :: { { kind: string, position: Vector3, time: number } }
	self.failed = {} :: { { position: Vector3, time: number } }
	return self
end

function SoundMemory:kindOf(kind: string): KindDef
	return self.kinds[kind] or { class = "normal", likelihood = 0.6, habituate = false }
end

-- how interested it is in this sound right now (0.3..1): person-like sounds
-- keep full interest; repetitive / mechanical ones fade when they repeat
function SoundMemory:interest(kind: string, position: Vector3, now: number): number
	local def = self:kindOf(kind)
	local base = 0.6 + 0.4 * def.likelihood
	if not def.habituate then
		return base
	end
	local o = self.options
	local similar = 0
	for _, r in self.recent do
		if r.kind == kind and now - r.time <= o.habituationWindow and (r.position - position).Magnitude <= o.habituationRadius then
			similar += 1
		end
	end
	return base * math.max(o.habituationFloor, o.habituationStep ^ similar)
end

-- registers a heard sound (after the hearing check). `error` = how far the
-- guessed position may be from the real one.
function SoundMemory:add(position: Vector3, strength: number, kind: string, source: any, now: number, error: number): Entry
	local def = self:kindOf(kind)
	table.insert(self.recent, 1, { kind = kind, position = position, time = now })
	while #self.recent > 24 do
		table.remove(self.recent)
	end
	local entry: Entry = {
		position = position,
		strength = strength,
		confidence = math.clamp(strength * (0.4 + 0.6 * def.likelihood), 0, 1),
		kind = kind,
		source = source,
		time = now,
		error = error,
		direction = nil,
	}
	-- direction of movement: same source heard again shortly after, elsewhere
	if source ~= nil then
		for _, prev in self.entries do
			if prev.source == source and now - prev.time <= self.options.directionWindow then
				local delta = Vector3.new(position.X - prev.position.X, 0, position.Z - prev.position.Z)
				if delta.Magnitude > 4 then
					entry.direction = delta.Unit
				end
				break
			end
		end
	end
	table.insert(self.entries, 1, entry)
	while #self.entries > self.options.size do
		table.remove(self.entries)
	end
	return entry
end

-- confidence left after aging (linear fade over the memory duration)
function SoundMemory:confidenceOf(entry: Entry, now: number): number
	local age = now - entry.time
	return math.max(0, entry.confidence * (1 - age / self.options.duration))
end

function SoundMemory:level(entry: Entry, now: number): string
	local age = now - entry.time
	if age > self.options.duration * 0.5 or self:confidenceOf(entry, now) < 0.03 then
		return "stale"
	end
	if age <= 6 and entry.error <= 5 then
		return "exact"
	end
	if age <= 25 and entry.error <= 14 then
		return "approx"
	end
	return "direction"
end

function SoundMemory:decay(now: number)
	for i = #self.entries, 1, -1 do
		if now - self.entries[i].time > self.options.duration then
			table.remove(self.entries, i)
		end
	end
	for i = #self.failed, 1, -1 do
		if now - self.failed[i].time > self.options.failedWindow then
			table.remove(self.failed, i)
		end
	end
end

-- a search around `position` found nothing
function SoundMemory:markFailed(position: Vector3, now: number)
	table.insert(self.failed, { position = position, time = now })
	while #self.failed > 6 do
		table.remove(self.failed, 1)
	end
	-- memories of that corner lose most of their weight
	for _, e in self.entries do
		if (e.position - position).Magnitude <= self.options.failedRadius then
			e.confidence *= 0.35
		end
	end
end

function SoundMemory:recentlyFailed(position: Vector3, now: number): boolean
	for _, f in self.failed do
		if now - f.time <= self.options.failedWindow and (f.position - position).Magnitude <= self.options.failedRadius then
			return true
		end
	end
	return false
end

-- the most promising memory to revisit (not stale, not a failed corner)
function SoundMemory:best(now: number): Entry?
	local best, bestScore = nil, 0.03
	for _, e in self.entries do
		if self:level(e, now) ~= "stale" and not self:recentlyFailed(e.position, now) then
			local score = self:confidenceOf(e, now)
			if score > bestScore then
				best, bestScore = e, score
			end
		end
	end
	return best
end

-- search points around a center: expanding rings (near first, then wider),
-- pushed ahead along the source's direction of movement when it is known
function SoundMemory.searchPoints(center: Vector3, count: number, radius: number, direction: Vector3?, rng: Random): { Vector3 }
	local points = {}
	local ahead = if direction then Vector3.new(direction.X, 0, direction.Z) * radius * 0.45 else Vector3.zero
	for i = 1, count do
		local ring = radius * (0.3 + 0.7 * (i / count)) -- widening
		local angle = rng:NextNumber(0, math.pi * 2)
		local offset = Vector3.new(math.cos(angle) * ring, 0, math.sin(angle) * ring)
		-- later points drift further along the direction it was heading
		table.insert(points, center + offset * 0.8 + ahead * (i / count))
	end
	return points
end

function SoundMemory:clear()
	self.entries = {}
	self.recent = {}
	self.failed = {}
end

return SoundMemory
