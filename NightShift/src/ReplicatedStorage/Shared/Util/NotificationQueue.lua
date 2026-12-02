--!strict
-- NotificationQueue: the rules of EVERY temporary message in NIGHT SHIFT.
-- Pure (no Roblox): NotificationController renders it, tests check it.
--
--   * every notification has a kind -> default duration + priority
--   * nothing stays forever: duration is clamped to [MinDuration, MaxDuration]
--   * the same text within DedupeWindow is not shown twice (it refreshes)
--   * at most MaxVisible on screen; the rest wait in a queue ordered by
--     priority; a higher priority message pushes out the lowest visible one
--     (which still had at least MinReadTime on screen)
--   * clear(scope) removes everything at once (end of shift, screen change)

local NotificationQueue = {}
NotificationQueue.__index = NotificationQueue

NotificationQueue.Kinds = {
	-- kind = { duration, priority }
	info = { 4, 1 },
	system = { 4, 1 },
	success = { 3, 2 },
	purchase = { 3, 2 },
	reward = { 4, 3 },
	task = { 5, 3 },
	event = { 5, 3 },
	team = { 4, 4 },
	warning = { 5.5, 4 },
	error = { 4, 4 },
	danger = { 6, 5 },
}
NotificationQueue.MinDuration = 2
NotificationQueue.MaxDuration = 8
NotificationQueue.MinReadTime = 1.5
NotificationQueue.DedupeWindow = 4
NotificationQueue.MaxVisible = 3
NotificationQueue.MaxQueued = 8

export type Note = { id: number, text: string, kind: string, priority: number, duration: number, shownAt: number?, expiresAt: number?, createdAt: number }

function NotificationQueue.new()
	local self = setmetatable({}, NotificationQueue)
	self.visible = {} :: { Note }
	self.queue = {} :: { Note }
	self.lastShown = {} :: { [string]: number }
	self.nextId = 0
	return self
end

function NotificationQueue.normalize(kind: any, duration: any): (string, number, number)
	local k = if type(kind) == "string" and NotificationQueue.Kinds[kind] then kind else "info"
	local def = NotificationQueue.Kinds[k]
	local d = if type(duration) == "number" and duration == duration then duration else def[1]
	return k, math.clamp(d, NotificationQueue.MinDuration, NotificationQueue.MaxDuration), def[2]
end

-- returns the events the renderer must perform: { { "show" :: any, note } | { "hide" :: any, note } | { "refresh" :: any, note } }
function NotificationQueue:push(text: string, kind: any, duration: any, now: number): { { any } }
	local events = {}
	if type(text) ~= "string" or text == "" then
		return events
	end
	local k, d, priority = NotificationQueue.normalize(kind, duration)
	-- duplicate on screen: refresh its timer instead of stacking
	for _, note in self.visible do
		if note.text == text then
			note.expiresAt = math.max(note.expiresAt or now, now + d)
			table.insert(events, { "refresh" :: any, note })
			return events
		end
	end
	local last = self.lastShown[text]
	if last and now - last < NotificationQueue.DedupeWindow then
		return events
	end
	for _, note in self.queue do
		if note.text == text then
			return events
		end
	end
	self.nextId += 1
	local note: Note = { id = self.nextId, text = text, kind = k, priority = priority, duration = d, createdAt = now }
	table.insert(self.queue, note)
	table.sort(self.queue, function(a, b)
		if a.priority ~= b.priority then
			return a.priority > b.priority
		end
		return a.id < b.id
	end)
	while #self.queue > NotificationQueue.MaxQueued do
		table.remove(self.queue) -- drop the least important waiting message
	end
	for _, e in self:update(now) do
		table.insert(events, e)
	end
	return events
end

-- expire / promote; call regularly
function NotificationQueue:update(now: number): { { any } }
	local events = {}
	for i = #self.visible, 1, -1 do
		local note = self.visible[i]
		if now >= (note.expiresAt or 0) then
			table.remove(self.visible, i)
			table.insert(events, { "hide" :: any, note })
		end
	end
	-- queued messages too old to matter are dropped (never shown late)
	for i = #self.queue, 1, -1 do
		if now - self.queue[i].createdAt > NotificationQueue.MaxDuration * 2 then
			table.remove(self.queue, i)
		end
	end
	while #self.queue > 0 do
		local nextNote = self.queue[1]
		if #self.visible >= ((self :: any).maxVisible or NotificationQueue.MaxVisible) then
			-- preempt the lowest priority visible note that was readable long enough
			local lowestIndex, lowest = nil, nil
			for i, note in self.visible do
				if note.priority < nextNote.priority and now - (note.shownAt or now) >= NotificationQueue.MinReadTime and (not lowest or note.priority < lowest.priority) then
					lowestIndex, lowest = i, note
				end
			end
			if not lowestIndex then
				break
			end
			table.remove(self.visible, lowestIndex)
			table.insert(events, { "hide" :: any, lowest })
		end
		table.remove(self.queue, 1)
		nextNote.shownAt = now
		nextNote.expiresAt = now + nextNote.duration
		self.lastShown[nextNote.text] = now
		table.insert(self.visible, nextNote)
		table.insert(events, { "show" :: any, nextNote })
	end
	return events
end

function NotificationQueue:dismiss(id: number): { { any } }
	for i, note in self.visible do
		if note.id == id then
			table.remove(self.visible, i)
			return { { "hide" :: any, note } }
		end
	end
	return {}
end

-- removes everything (visible + queued)
function NotificationQueue:clear(): { { any } }
	local events = {}
	for _, note in self.visible do
		table.insert(events, { "hide" :: any, note })
	end
	self.visible = {}
	self.queue = {}
	return events
end

return NotificationQueue
