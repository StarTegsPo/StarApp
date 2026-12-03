--!strict
-- LobbyManager: rooms / matchmaking on top of the pure RoomLogic module.
--   Create (public/private with a 4-letter code), Join (list or code),
--   Quick Play (auto-assign), Ready, Start (host), Difficulty (host), Leave.
--   Countdown before launch; it cancels if someone leaves or unreadies.
--
-- Launch:
--   multi-place  -> TeleportService:TeleportAsync into a reserved server of
--                   the game place with TeleportData {difficulty, expected}
--   single-place -> GameManager:StartMatch (one match per server; other rooms
--                   wait in a queue until the store is free)

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TeleportService = game:GetService("TeleportService")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local GameConfig = require(Shared.Config.GameConfig)
local DifficultyConfig = require(Shared.Config.DifficultyConfig)
local RoomLogic = require(Shared.Util.RoomLogic)
local ShiftConditions = require(Shared.Config.ShiftConditions)
local Net = require(Shared.Util.Net)

local LobbyManager = {}
local S: any

local registry = RoomLogic.new({
	maxPlayers = GameConfig.MaxPlayersPerRoom,
	codeLength = GameConfig.RoomCodeLength,
	isValidDifficulty = DifficultyConfig.isValid,
})
local countdownTokens: { [string]: number } = {}
local queue: { RoomLogic.Room } = {}
local dirty = true

-- the place crews are sent to: a separate game place, or (default) a reserved
-- server of this same place - either way every crew gets its own store
local function gamePlaceId(): number
	if GameConfig.GamePlaceId ~= 0 then
		return GameConfig.GamePlaceId
	end
	return if GameConfig.ReserveSamePlace then game.PlaceId else 0
end

-- rejoin store (MemoryStore: shared by all lobby servers, expires by itself)
local MemoryStoreService = game:GetService("MemoryStoreService")
local REJOIN_SECONDS = 600
local rejoinMap: any = nil
local function getRejoinMap(): any
	if rejoinMap == nil then
		local ok, map = pcall(function()
			return MemoryStoreService:GetSortedMap("NightShiftRejoin")
		end)
		rejoinMap = if ok then map else false
	end
	return if rejoinMap then rejoinMap else nil
end
local function rememberShift(members: { Player }, code: string)
	local map = getRejoinMap()
	if not map then
		return
	end
	for _, member in members do
		task.spawn(function()
			pcall(function()
				map:SetAsync(tostring(member.UserId), code, REJOIN_SECONDS)
			end)
		end)
	end
end
local pendingRejoin: { [Player]: string } = {}

local function teleportEnabled(): boolean
	return GameConfig.UseTeleport and gamePlaceId() ~= 0 and not RunService:IsStudio()
end

local function memberInfo(room: RoomLogic.Room)
	local members = {}
	for _, player in room.members do
		local profile = S.DataManager:PublicProfile(player)
		table.insert(members, {
			name = player.DisplayName,
			userId = player.UserId,
			ready = room.ready[player] == true or room.host == player,
			host = room.host == player,
			title = if profile then profile.title else "Trainee",
			class = player:GetAttribute("Class") or "Universal",
		})
	end
	return members
end

-- shift-condition votes: votes[roomId][player] = { [conditionId] = true }
-- The result is resolved by ShiftConditions.resolve (deterministic), so the
-- whole crew always sees the same, compatible set of conditions.
local votes: { [string]: { [Player]: { [string]: boolean } } } = {}

local function conditionsFor(room: RoomLogic.Room): ({ string }, { [string]: number })
	local roomVotes = votes[room.id] or {}
	-- only current members count
	local valid = {}
	for player, ballot in roomVotes do
		if table.find(room.members, player) then
			valid[player] = ballot
		end
	end
	return ShiftConditions.resolve(valid, #room.members)
end

local function roomSummary(room: RoomLogic.Room)
	return {
		id = room.id,
		name = room.name,
		host = if room.host then room.host.DisplayName else "?",
		players = #room.members,
		max = GameConfig.MaxPlayersPerRoom,
		difficulty = room.difficulty,
		mode = room.mode,
		status = room.status,
	}
end

local function snapshotFor(player: Player)
	local rooms = {}
	for _, room in registry:publicRooms() do
		table.insert(rooms, roomSummary(room))
	end
	local mine = registry:roomOf(player)
	local myRoom = nil
	if mine then
		myRoom = roomSummary(mine)
		myRoom.code = mine.code
		myRoom.isPrivate = mine.isPrivate
		myRoom.members = memberInfo(mine)
		myRoom.isHost = mine.host == player
		myRoom.queued = table.find(queue, mine) ~= nil
		myRoom.canStart = (registry:canStart(player, GameConfig.MinPlayersToStart))
		local active, counts = conditionsFor(mine)
		myRoom.conditions = active
		myRoom.conditionVotes = counts
		myRoom.myVotes = table.clone((votes[mine.id] or {})[player] or {})
	end
	return {
		rooms = rooms,
		myRoom = myRoom,
		storeBusy = S.GameManager:IsMatchActive(),
		mode = if teleportEnabled() then "Teleport" else "Single",
		maxPlayers = GameConfig.MaxPlayersPerRoom,
	}
end

local function broadcast()
	dirty = true
end

function LobbyManager:MarkDirty()
	dirty = true
end

local function flush()
	if not dirty then
		return
	end
	dirty = false
	for _, player in Players:GetPlayers() do
		if not S.GameManager:IsInMatch(player) then
			Net.fireClient("LobbyUpdate", player, snapshotFor(player))
		end
	end
end

-- de-duplicated: the same message to the same player within 2 s is sent once
local lastNotice: { [Player]: { text: string, time: number } } = {}
local function notify(player: Player, text: string, kind: string?)
	local last = lastNotice[player]
	if last and last.text == text and os.clock() - last.time < 2 then
		return
	end
	lastNotice[player] = { text = text, time = os.clock() }
	Net.fireClient("Notify", player, text, kind or "info", 3)
end

----------------------------------------------------------------------
-- launching
----------------------------------------------------------------------
local function cancelCountdown(room: RoomLogic.Room)
	countdownTokens[room.id] = (countdownTokens[room.id] or 0) + 1
	Net.fireClients("Countdown", room.members, -1)
end

local function launch(room: RoomLogic.Room)
	local members = table.clone(room.members)
	if #members == 0 then
		return
	end
	if teleportEnabled() then
		registry:setStatus(room, "Launching")
		broadcast()
		Net.fireClients("Transition", members, "CLOCKING IN", "Heading to the store...", 6)
		local expected = {}
		for _, member in members do
			table.insert(expected, member.UserId)
		end
		local options = Instance.new("TeleportOptions")
		options.ShouldReserveServer = true
		options:SetTeleportData({ difficulty = room.difficulty, mode = room.mode, expected = expected, roomCode = room.code, conditions = (conditionsFor(room)) })
		local result: any = nil
		local ok, err = pcall(function()
			result = TeleportService:TeleportAsync(gamePlaceId(), members, options)
		end)
		if ok then
			registry:dissolve(room)
			-- remember the crew's reserved server for a while: a member who
			-- disconnects can come back to the SAME shift from the lobby
			local code = result and result.ReservedServerAccessCode
			if type(code) == "string" and code ~= "" then
				rememberShift(members, code)
			end
		else
			warn("[LobbyManager] teleport failed: " .. tostring(err))
			registry:setStatus(room, "Open")
			Net.fireClients("Transition", members, "", "", 0)
			for _, member in members do
				notify(member, "Teleport failed, please try again.", "danger")
			end
		end
		broadcast()
		return
	end
	-- single server (Studio): drop into the running shift if the crew fits
	if S.GameManager:IsMatchActive() and GameConfig.AllowDropIn and S.GameManager:CanDropIn(#members) then
		registry:dissolve(room)
		local index = table.find(queue, room)
		if index then
			table.remove(queue, index)
		end
		broadcast()
		Net.fireClients("Transition", members, "CLOCKING IN", "Joining the crew on shift...", 3)
		task.wait(1.4)
		for _, member in members do
			if not S.GameManager:AddDropIn(member) then
				notify(member, "Could not join the shift.", "danger")
			end
		end
		return
	end
	if S.GameManager:IsMatchActive() then
		registry:setStatus(room, "Queued")
		if not table.find(queue, room) then
			table.insert(queue, room)
		end
		for _, member in members do
			notify(member, "Another crew is on shift. You're next in line.", "info")
		end
		broadcast()
		return
	end
	registry:setStatus(room, "Launching")
	local difficulty = room.difficulty
	local modeId = room.mode
	local conditions = (conditionsFor(room))
	votes[room.id] = nil
	registry:dissolve(room)
	local index = table.find(queue, room)
	if index then
		table.remove(queue, index)
	end
	broadcast()
	Net.fireClients("Transition", members, "CLOCKING IN", "Your shift is about to begin...", 3)
	task.wait(1.4)
	if not S.GameManager:StartMatch(members, difficulty, modeId, conditions) then
		for _, member in members do
			notify(member, "Could not start the shift.", "danger")
			S.GameManager:SendToLobby(member)
		end
	end
end

local function startCountdown(room: RoomLogic.Room)
	registry:setStatus(room, "Countdown")
	local token = (countdownTokens[room.id] or 0) + 1
	countdownTokens[room.id] = token
	broadcast()
	task.spawn(function()
		for remaining = GameConfig.StartCountdown, 1, -1 do
			if countdownTokens[room.id] ~= token or room.status ~= "Countdown" then
				return
			end
			Net.fireClients("Countdown", room.members, remaining)
			task.wait(1)
		end
		if countdownTokens[room.id] ~= token or room.status ~= "Countdown" or #room.members == 0 then
			return
		end
		Net.fireClients("Countdown", room.members, 0)
		launch(room)
	end)
end

function LobbyManager:OnMatchEnded()
	-- start the next queued room
	task.delay(2, function()
		while #queue > 0 do
			local room = table.remove(queue, 1) :: RoomLogic.Room
			if registry:get(room.id) and #room.members > 0 then
				registry:setStatus(room, "Countdown")
				startCountdown(room)
				return
			end
		end
	end)
	broadcast()
end

----------------------------------------------------------------------
-- requests
----------------------------------------------------------------------
local handlers: { [string]: (Player, any) -> () } = {}

handlers.Create = function(player, payload)
	local isPrivate = type(payload) == "table" and payload.private == true
	local difficulty = if type(payload) == "table" and DifficultyConfig.isValid(payload.difficulty) then payload.difficulty else "Normal"
	local room, err = registry:create(player, player.DisplayName .. "'s Shift", isPrivate, difficulty)
	if not room then
		notify(player, err or "Could not create room", "danger")
	end
end

handlers.Join = function(player, payload)
	if type(payload) ~= "table" then
		return
	end
	local room = nil
	if Net.isString(payload.code, 8) then
		room = registry:findByCode(payload.code)
	elseif Net.isString(payload.roomId, 16) then
		room = registry:get(payload.roomId)
		if room and room.isPrivate then
			room = nil -- private rooms are joined by code only
		end
	end
	local ok, err = registry:join(player, room)
	if not ok then
		notify(player, err or "Could not join", "danger")
	elseif room then
		cancelCountdown(room)
		for _, member in room.members do
			if member ~= player then
				notify(member, player.DisplayName .. " joined the crew", "success")
			end
		end
	end
end

handlers.QuickPlay = function(player, _payload)
	local room, err = registry:quickPlay(player, nil)
	if not room then
		notify(player, err or "Quick play failed", "danger")
	end
end

-- vote for / against a shift condition (pre-shift screen)
handlers.Vote = function(player, payload)
	if type(payload) ~= "table" or not ShiftConditions.isVotable(payload.condition) then
		return
	end
	local room = registry:roomOf(player)
	if not room or room.status ~= "Open" then
		notify(player, "Conditions can't be changed now", "danger")
		return
	end
	votes[room.id] = votes[room.id] or {}
	local ballot = votes[room.id][player] or {}
	-- one ballot holds at most MaxVoted conditions
	if payload.on == true then
		local count = 0
		for _, on in ballot do
			if on then
				count += 1
			end
		end
		if count >= ShiftConditions.MaxVoted and not ballot[payload.condition] then
			notify(player, "You can vote for " .. ShiftConditions.MaxVoted .. " conditions at most", "info")
			return
		end
		ballot[payload.condition] = true
	else
		ballot[payload.condition] = nil
	end
	votes[room.id][player] = ballot
	cancelCountdown(room) -- the conditions changed: everyone sees it before starting
	broadcast()
end

handlers.Leave = function(player, _payload)
	local room = registry:roomOf(player)
	if room and votes[room.id] then
		votes[room.id][player] = nil
	end
	if room and room.status == "Launching" then
		return
	end
	local before = registry:roomOf(player)
	if before then
		countdownTokens[before.id] = (countdownTokens[before.id] or 0) + 1
	end
	Net.fireClient("Countdown", player, -1) -- the leaver's screen clears too
	local left, disbanded = registry:leave(player)
	if left and disbanded then
		votes[left.id] = nil
	end
	if left then
		local queueIndex = table.find(queue, left)
		if disbanded and queueIndex then
			table.remove(queue, queueIndex)
		end
		if not disbanded then
			cancelCountdown(left)
			for _, member in left.members do
				notify(member, player.DisplayName .. " left the crew", "info")
			end
		end
	end
end

handlers.Ready = function(player, payload)
	local ready = type(payload) == "table" and payload.ready == true
	local room = registry:roomOf(player)
	local ok, err = registry:setReady(player, ready)
	if not ok then
		notify(player, err or "Cannot change ready state", "danger")
	elseif room and not ready then
		cancelCountdown(room)
	end
end

handlers.Difficulty = function(player, payload)
	if type(payload) ~= "table" then
		return
	end
	local ok, err = registry:setDifficulty(player, payload.difficulty)
	if not ok then
		notify(player, err or "Cannot change difficulty", "danger")
	end
end

handlers.Mode = function(player, payload)
	if type(payload) ~= "table" then
		return
	end
	local ok, err = registry:setMode(player, payload.mode, function(m)
		return type(m) == "string" and GameConfig.Modes[m] ~= nil
	end)
	if not ok then
		notify(player, err or "Cannot change mode", "danger")
	end
end

handlers.Start = function(player, _payload)
	if S.Healthy == false then
		notify(player, "This server failed to set up the store. Please join another server.", "danger")
		return
	end
	local ok, err = registry:canStart(player, GameConfig.MinPlayersToStart)
	if not ok then
		notify(player, err or "Cannot start", "danger")
		return
	end
	local room0 = registry:roomOf(player)
	if room0 then
		for _, member in room0.members do
			if not S.DataManager:IsReady(member) then
				notify(player, member.DisplayName .. "'s profile is still loading. Try again in a moment.", "warning")
				return
			end
		end
	end
	local room = registry:roomOf(player)
	if room then
		startCountdown(room)
	end
end

handlers.Cancel = function(player, _payload)
	local room = registry:roomOf(player)
	if room and room.host == player and (room.status == "Countdown" or room.status == "Queued") then
		registry:setStatus(room, "Open")
		local index = table.find(queue, room)
		if index then
			table.remove(queue, index)
		end
		cancelCountdown(room)
	end
end

handlers.Refresh = function(player, _payload)
	Net.fireClient("LobbyUpdate", player, snapshotFor(player))
end

----------------------------------------------------------------------
-- leaderboard / boards in the lobby world
----------------------------------------------------------------------
local function row(parent: Instance, order: number, left: string, right: string, color: Color3?)
	local label = Instance.new("TextLabel")
	label.LayoutOrder = order
	label.Size = UDim2.new(1, 0, 0.085, 0)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.GothamMedium
	label.TextScaled = true
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.TextColor3 = color or Color3.fromRGB(225, 222, 218)
	label.Text = left .. (if right ~= "" then "   ·   " .. right else "")
	label.Parent = parent
end

local function refreshBoards()
	local lobby = S.LobbyLayout
	if not lobby then
		return
	end
	local list = lobby.leaderboard:FindFirstChild("List", true)
	if list then
		for _, child in list:GetChildren() do
			if child:IsA("TextLabel") then
				child:Destroy()
			end
		end
		local entries = S.DataManager:GetLeaderboard()
		if #entries == 0 then
			row(list, 1, "No shifts recorded yet.", "", Color3.fromRGB(150, 148, 145))
			row(list, 2, "Be the first to survive the night.", "", Color3.fromRGB(150, 148, 145))
		end
		for i, entry in entries do
			local dayText = if entry.day > #GameConfig.Days then "SURVIVED ALL " .. #GameConfig.Days .. " DAYS" else "reached day " .. entry.day
			row(list, i, string.format("%d. %s", entry.rank, entry.name), dayText .. " (" .. entry.difficulty .. ")", if i == 1 then Color3.fromRGB(230, 70, 60) else nil)
		end
	end
	local tips = lobby.statsBoard:FindFirstChild("List", true)
	if tips and #tips:GetChildren() <= 1 then
		local lines = {
			"IT HEARS EVERYTHING. STAY OUT OF ITS SIGHT.",
			"Hold CTRL/C to sneak. Shift = run (loud!).",
			"Watch your NOISE meter at all times.",
			"Your cart holds 5 products. Scan them at the checkout.",
			"Throw an item (G) to lure it away.",
			"Hide in lockers - but not when it is close.",
			"Glass and cans are loud. Carts squeak.",
			"List done? Everyone to the SAFE ZONE by the exit.",
		}
		for i, line in lines do
			row(tips, i, line, "")
		end
	end
end

function LobbyManager:Init(services)
	S = services
end

function LobbyManager:Start()
	-- reconnect offer: was this player in a shift that is still running?
	if teleportEnabled() then
		local function check(player: Player)
			local map = getRejoinMap()
			if not map then
				return
			end
			local ok, code = pcall(function()
				return map:GetAsync(tostring(player.UserId))
			end)
			if ok and type(code) == "string" and player.Parent then
				pendingRejoin[player] = code
				player:SetAttribute("RejoinAvailable", true)
				notify(player, "Your crew is still on shift - press REJOIN SHIFT to go back.", "info")
			end
		end
		Players.PlayerAdded:Connect(function(player)
			task.spawn(check, player)
		end)
		for _, player in Players:GetPlayers() do
			task.spawn(check, player)
		end
		Players.PlayerRemoving:Connect(function(player)
			pendingRejoin[player] = nil
		end)
		Net.on("Rejoin", function(player)
			local code = pendingRejoin[player]
			if not code then
				return
			end
			pendingRejoin[player] = nil
			player:SetAttribute("RejoinAvailable", nil)
			local options = Instance.new("TeleportOptions")
			options.ReservedServerAccessCode = code
			Net.fireClient("Transition", player, "CLOCKING IN", "Back to your crew...", 6)
			local ok, err = pcall(function()
				TeleportService:TeleportAsync(gamePlaceId(), { player }, options)
			end)
			if not ok then
				warn("[LobbyManager] rejoin teleport failed: " .. tostring(err))
				Net.fireClient("Transition", player, "", "", 0)
				notify(player, "That shift has already ended.", "info")
			end
			local map = getRejoinMap()
			if map then
				pcall(function()
					map:RemoveAsync(tostring(player.UserId))
				end)
			end
		end)
	end
	Net.on("Lobby", function(player, action, payload)
		if type(action) ~= "string" or not handlers[action] then
			return
		end
		if S.GameManager:IsInMatch(player) then
			return
		end
		handlers[action](player, payload)
		broadcast()
	end)
	Players.PlayerRemoving:Connect(function(player)
		lastNotice[player] = nil
		for _, roomVotes in votes do
			roomVotes[player] = nil
		end
		local room, disbanded = registry:leave(player)
		if room then
			if disbanded then
				local index = table.find(queue, room)
				if index then
					table.remove(queue, index)
				end
			else
				cancelCountdown(room)
			end
		end
		broadcast()
	end)
	Players.PlayerAdded:Connect(function()
		broadcast()
	end)
	-- shift terminal opens the matchmaking screen
	local terminal = S.LobbyLayout.terminal :: BasePart
	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = "Find a shift"
	prompt.ObjectText = "Shift terminal"
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = 10
	prompt.RequiresLineOfSight = false
	prompt.Style = Enum.ProximityPromptStyle.Custom
	prompt.Exclusivity = Enum.ProximityPromptExclusivity.OnePerButton
	prompt.Parent = terminal
	prompt.Triggered:Connect(function(player)
		Net.fireClient("MatchEvent", player, "OpenLobby", {})
		Net.fireClient("LobbyUpdate", player, snapshotFor(player))
	end)
	-- throttled broadcasting
	task.spawn(function()
		while true do
			task.wait(0.3)
			local ok, err = pcall(flush)
			if not ok then
				warn("[LobbyManager] flush failed: " .. tostring(err))
			end
		end
	end)
	task.spawn(function()
		while true do
			pcall(refreshBoards)
			task.wait(65)
		end
	end)
end

return LobbyManager
