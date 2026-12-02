--!strict
-- RoomLogic: pure matchmaking state machine (no Roblox APIs).
-- LobbyManager wraps it with networking, countdowns and teleports.
-- Unit-tested in tests/RoomLogic.spec.luau
--
-- Room status flow:  Open -> Countdown -> Launching -> InGame
--                    (Countdown returns to Open if someone unreadies/leaves)

export type Room = {
	id: string,
	code: string,
	name: string,
	host: any,
	members: { any },
	ready: { [any]: boolean },
	isPrivate: boolean,
	difficulty: string,
	mode: string,
	status: string,
	createdAt: number,
}

local RoomLogic = {}
RoomLogic.__index = RoomLogic

local CODE_CHARS = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"

export type Options = {
	maxPlayers: number?,
	codeLength: number?,
	random: Random?,
	isValidDifficulty: ((string) -> boolean)?,
}

function RoomLogic.new(options: Options?)
	local opts = options or {}
	local self = setmetatable({}, RoomLogic)
	self.maxPlayers = opts.maxPlayers or 4
	self.codeLength = opts.codeLength or 4
	self.random = opts.random or Random.new()
	self.isValidDifficulty = opts.isValidDifficulty or function(_d: string)
		return true
	end
	self.rooms = {} :: { [string]: Room }
	self.byCode = {} :: { [string]: Room }
	self.playerRoom = {} :: { [any]: Room }
	self.nextId = 0
	return self
end

function RoomLogic:_generateCode(): string
	for _ = 1, 100 do
		local chars = table.create(self.codeLength)
		for i = 1, self.codeLength do
			local index = self.random:NextInteger(1, #CODE_CHARS)
			chars[i] = string.sub(CODE_CHARS, index, index)
		end
		local code = table.concat(chars)
		if not self.byCode[code] then
			return code
		end
	end
	-- astronomically unlikely, fall back to id-based code
	return "R" .. tostring(self.nextId)
end

function RoomLogic:roomOf(player: any): Room?
	return self.playerRoom[player]
end

function RoomLogic:get(roomId: string): Room?
	return self.rooms[roomId]
end

function RoomLogic:isFull(room: Room): boolean
	return #room.members >= self.maxPlayers
end

function RoomLogic:create(host: any, name: string?, isPrivate: boolean?, difficulty: string?): (Room?, string?)
	if self.playerRoom[host] then
		return nil, "You are already in a room"
	end
	local diff = difficulty or "Normal"
	if not self.isValidDifficulty(diff) then
		diff = "Normal"
	end
	self.nextId += 1
	local room: Room = {
		id = "room" .. tostring(self.nextId),
		code = self:_generateCode(),
		name = name or "Night Crew",
		host = host,
		members = { host },
		ready = {},
		isPrivate = isPrivate == true,
		difficulty = diff,
		mode = "Chapter1",
		status = "Open",
		createdAt = os.clock(),
	}
	self.rooms[room.id] = room
	self.byCode[room.code] = room
	self.playerRoom[host] = room
	return room, nil
end

function RoomLogic:findByCode(code: string): Room?
	return self.byCode[string.upper(code)]
end

function RoomLogic:join(player: any, room: Room?): (boolean, string?)
	if not room or not self.rooms[room.id] then
		return false, "Room not found"
	end
	if self.playerRoom[player] then
		if self.playerRoom[player] == room then
			return false, "Already in this room"
		end
		return false, "Leave your current room first"
	end
	if room.status ~= "Open" and room.status ~= "Countdown" then
		return false, "This shift has already started"
	end
	if self:isFull(room) then
		return false, "Room is full"
	end
	table.insert(room.members, player)
	self.playerRoom[player] = room
	-- a new member is never ready -> cancel any running countdown
	if room.status == "Countdown" then
		room.status = "Open"
	end
	return true, nil
end

-- Returns (room, disbanded). Transfers host when needed.
function RoomLogic:leave(player: any): (Room?, boolean)
	local room = self.playerRoom[player]
	if not room then
		return nil, false
	end
	self.playerRoom[player] = nil
	local index = table.find(room.members, player)
	if index then
		table.remove(room.members, index)
	end
	room.ready[player] = nil
	if #room.members == 0 then
		self.rooms[room.id] = nil
		self.byCode[room.code] = nil
		return room, true
	end
	if room.host == player then
		room.host = room.members[1]
	end
	if room.status == "Countdown" then
		room.status = "Open"
	end
	return room, false
end

function RoomLogic:setReady(player: any, ready: boolean): (boolean, string?)
	local room = self.playerRoom[player]
	if not room then
		return false, "Not in a room"
	end
	if room.status ~= "Open" and room.status ~= "Countdown" then
		return false, "Shift already starting"
	end
	room.ready[player] = ready
	if not ready and room.status == "Countdown" then
		room.status = "Open"
	end
	return true, nil
end

function RoomLogic:setDifficulty(player: any, difficulty: string): (boolean, string?)
	local room = self.playerRoom[player]
	if not room then
		return false, "Not in a room"
	end
	if room.host ~= player then
		return false, "Only the host can change difficulty"
	end
	if room.status ~= "Open" then
		return false, "Cannot change now"
	end
	if not self.isValidDifficulty(difficulty) then
		return false, "Unknown difficulty"
	end
	room.difficulty = difficulty
	-- changing the rules un-readies everyone except the host
	for member in room.ready do
		if member ~= room.host then
			room.ready[member] = false
		end
	end
	return true, nil
end

-- host picks the game mode (validated by the caller-supplied predicate)
function RoomLogic:setMode(player: any, mode: string, isValid: (string) -> boolean): (boolean, string?)
	local room = self.playerRoom[player]
	if not room then
		return false, "Not in a room"
	end
	if room.host ~= player then
		return false, "Only the host can change the mode"
	end
	if room.status ~= "Open" then
		return false, "Cannot change now"
	end
	if not isValid(mode) then
		return false, "Unknown mode"
	end
	room.mode = mode
	for member in room.ready do
		if member ~= room.host then
			room.ready[member] = false
		end
	end
	return true, nil
end

function RoomLogic:allReady(room: Room): boolean
	for _, member in room.members do
		if member ~= room.host and not room.ready[member] then
			return false
		end
	end
	return true
end

function RoomLogic:canStart(player: any, minPlayers: number?): (boolean, string?)
	local room = self.playerRoom[player]
	if not room then
		return false, "Not in a room"
	end
	if room.host ~= player then
		return false, "Only the host can start"
	end
	if room.status ~= "Open" then
		return false, "Already starting"
	end
	if #room.members < (minPlayers or 1) then
		return false, "Not enough players"
	end
	if not self:allReady(room) then
		return false, "Everyone must be ready"
	end
	return true, nil
end

function RoomLogic:setStatus(room: Room, status: string)
	room.status = status
end

-- Quick play: join the fullest open public room, else create one.
function RoomLogic:quickPlay(player: any, difficulty: string?): (Room?, string?)
	if self.playerRoom[player] then
		return self.playerRoom[player], nil
	end
	local best: Room? = nil
	for _, room in self.rooms do
		if not room.isPrivate and room.status == "Open" and not self:isFull(room) then
			if (difficulty == nil or room.difficulty == difficulty) then
				if not best or #room.members > #best.members or (#room.members == #best.members and room.createdAt < best.createdAt) then
					best = room
				end
			end
		end
	end
	if best then
		local ok, err = self:join(player, best)
		if ok then
			return best, nil
		end
		return nil, err
	end
	return self:create(player, "Quick Shift", false, difficulty)
end

-- Remove a whole room (after launching a match). Members are freed.
function RoomLogic:dissolve(room: Room)
	for _, member in room.members do
		if self.playerRoom[member] == room then
			self.playerRoom[member] = nil
		end
	end
	self.rooms[room.id] = nil
	self.byCode[room.code] = nil
end

function RoomLogic:publicRooms(): { Room }
	local list = {}
	for _, room in self.rooms do
		if not room.isPrivate then
			table.insert(list, room)
		end
	end
	table.sort(list, function(a, b)
		return a.createdAt < b.createdAt
	end)
	return list
end

return RoomLogic
