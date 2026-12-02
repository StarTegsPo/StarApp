--!strict
-- GameManager: owns the match lifecycle (one match per server; published
-- games give every crew its own reserved server, see LobbyManager).
--   StartMatch -> day 1..5 (RoundManager) -> results between days ->
--   Victory / Defeat screen -> rewards + DataStore -> back to the lobby
--   (single-place) or teleport back to the lobby place (multi-place).
-- Handles players leaving mid-match: the match continues while at least one
-- player is alive; it ends cleanly when everyone is gone.

local Players = game:GetService("Players")
local TeleportService = game:GetService("TeleportService")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local GameConfig = require(Shared.Config.GameConfig)
local DifficultyConfig = require(Shared.Config.DifficultyConfig)
local Net = require(Shared.Util.Net)
local Economy = require(Shared.Util.Economy)
local ShiftConditions = require(Shared.Config.ShiftConditions)
local MatchState = require(script.Parent.MatchState)

local GameManager = {}
local S: any

type Match = {
	id: number,
	players: { Player },
	difficulty: DifficultyConfig.Difficulty,
	startedAt: number,
	day: number,
	stats: { [Player]: { products: number, hits: number, accidents: number } },
	dayResults: { any },
	ending: boolean,
	tension: number,
	mode: string,
	key: string, -- unique id of this run (reward ids are built from it)
	conditions: { string },
	shapliki: { [string]: number }, -- earned this run per userId
	lastShapliki: { [string]: { total: number, lines: { any } } }, -- last shift's breakdown
}

local match: Match? = nil
local matchCounter = 0

-- reconnect support: state of players who dropped out of the running shift.
-- Only in memory of THIS server (a crashed server can't be restored).
type Departed = { matchId: number, lives: number, maxLives: number, alive: boolean, stats: any, time: number }
local departed: { [number]: Departed } = {}

----------------------------------------------------------------------
-- queries
----------------------------------------------------------------------
function GameManager:IsMatchActive(): boolean
	return match ~= nil
end

function GameManager:IsInMatch(player: Player): boolean
	return match ~= nil and table.find(match.players, player) ~= nil
end

function GameManager:GetMatchPlayers(): { Player }
	if not match then
		return {}
	end
	local list = {}
	for _, player in match.players do
		if player.Parent then
			table.insert(list, player)
		end
	end
	return list
end

function GameManager:GetAlivePlayers(): { Player }
	local list = {}
	for _, player in self:GetMatchPlayers() do
		if player:GetAttribute("Alive") then
			table.insert(list, player)
		end
	end
	return list
end

-- Active = can interact with the world right now.
function GameManager:IsPlayerActive(player: Player): boolean
	return match ~= nil
		and MatchState.get("Phase") == "Day"
		and table.find(match.players, player) ~= nil
		and player:GetAttribute("Alive") == true
		and S.CharacterService:GetRoot(player) ~= nil
end

function GameManager:RecordStat(player: Player, key: string, delta: number)
	if not match then
		return
	end
	local stats = match.stats[player]
	if stats and (stats :: any)[key] ~= nil then
		(stats :: any)[key] += delta
	end
end

local function updateCounts()
	MatchState.set("PlayersAlive", #GameManager:GetAlivePlayers())
	MatchState.set("PlayersTotal", #GameManager:GetMatchPlayers())
end

----------------------------------------------------------------------
-- player placement
----------------------------------------------------------------------
-- the place the crew goes back to: a separate lobby place, or the public
-- servers of this same place (when this server was reserved for one crew)
local function lobbyPlaceId(): number
	if GameConfig.LobbyPlaceId ~= 0 then
		return GameConfig.LobbyPlaceId
	end
	return if GameConfig.ReserveSamePlace then game.PlaceId else 0
end

function GameManager:SendToLobby(player: Player)
	if not player.Parent then
		return
	end
	player.CameraMode = Enum.CameraMode.Classic
	if S.Mode == "GamePlace" then
		-- no lobby in the game place: teleport home
		if lobbyPlaceId() ~= 0 then
			pcall(function()
				TeleportService:TeleportAsync(lobbyPlaceId(), { player })
			end)
		end
		return
	end
	local spawns = S.LobbyLayout.spawns
	S.CharacterService:Spawn(player, spawns[math.random(1, #spawns)])
end

GameManager.LobbyPlaceId = lobbyPlaceId

-- single-server drop-in: a crew can join a running shift instead of waiting
function GameManager:CanDropIn(count: number): boolean
	return match ~= nil and not match.ending and #self:GetMatchPlayers() + count <= GameConfig.MaxPlayersPerRoom
end

function GameManager:AddDropIn(player: Player): boolean
	local current = match
	if not current or current.ending or not player.Parent or table.find(current.players, player) then
		return false
	end
	if not S.DataManager:IsReady(player) or #self:GetMatchPlayers() >= GameConfig.MaxPlayersPerRoom then
		return false
	end
	table.insert(current.players, player)
	current.stats[player] = { products = 0, hits = 0, accidents = 0 }
	S.HealthManager:Setup(player, current.difficulty.lives)
	player:SetAttribute("InMatch", true)
	S.DataManager:AddStat(player, "gamesPlayed", 1)
	S.MovementManager:ResetStamina(player)
	if MatchState.get("Phase") == "Day" then
		self:RespawnInStore(player)
		S.FlashlightManager:Reset(player)
		if S.CartManager.GiveStarterCart then
			S.CartManager:GiveStarterCart(player)
		end
	end
	updateCounts()
	Net.fireClients("Notify", self:GetMatchPlayers(), player.DisplayName .. " joined the shift", "info", 3)
	return true
end

function GameManager:CanRejoin(player: Player): boolean
	local entry = departed[player.UserId]
	return entry ~= nil and match ~= nil and not match.ending and entry.matchId == match.id and os.clock() - entry.time <= GameConfig.RejoinWindow
end

-- Restores a reconnecting player ONCE: same lives, same stats (rewards are
-- paid from them at the end, so nothing is paid twice), same cart.
function GameManager:Rejoin(player: Player): boolean
	if not self:CanRejoin(player) then
		departed[player.UserId] = nil
		return false
	end
	local entry = departed[player.UserId] :: Departed
	departed[player.UserId] = nil
	local current = match :: Match
	if table.find(current.players, player) then
		return false
	end
	table.insert(current.players, player)
	current.stats[player] = entry.stats or { products = 0, hits = 0, accidents = 0 }
	S.HealthManager:Setup(player, entry.maxLives)
	player:SetAttribute("Lives", entry.lives)
	if not entry.alive or entry.lives <= 0 then
		player:SetAttribute("Lives", 0)
		player:SetAttribute("Alive", false)
		player:SetAttribute("Spectating", true)
	end
	player:SetAttribute("InMatch", true)
	S.MovementManager:ResetStamina(player)
	if entry.alive and MatchState.get("Phase") == "Day" then
		self:RespawnInStore(player)
		S.FlashlightManager:Reset(player)
		task.delay(0.4, function()
			S.CartManager:ReturnOwnedCart(player) -- the cart they left, with its products
		end)
	end
	updateCounts()
	Net.fireClients("Notify", self:GetMatchPlayers(), player.DisplayName .. " reconnected to the shift", "info", 3)
	return true
end

function GameManager:RespawnInStore(player: Player)
	local spawns = S.Layout.playerSpawns
	S.CharacterService:Spawn(player, spawns[math.random(1, #spawns)])
	player.CameraMode = Enum.CameraMode.LockFirstPerson
end

----------------------------------------------------------------------
-- player state
----------------------------------------------------------------------
function GameManager:OnPlayerDied(_player: Player)
	updateCounts()
end

-- Removes a player from the current match (left the game or chose to leave).
function GameManager:RemovePlayer(player: Player, sendToLobby: boolean)
	if not match then
		return
	end
	local index = table.find(match.players, player)
	if not index then
		return
	end
	if not sendToLobby and not match.ending then
		-- a disconnect (not a deliberate leave): keep the seat for a while
		departed[player.UserId] = {
			matchId = match.id,
			lives = player:GetAttribute("Lives") or 0,
			maxLives = player:GetAttribute("MaxLives") or match.difficulty.lives,
			alive = player:GetAttribute("Alive") == true,
			stats = match.stats[player],
			time = os.clock(),
		}
	else
		departed[player.UserId] = nil
	end
	S.CartManager:ReleaseByPlayer(player)
	S.HidingManager:ForceExit(player, "reset")
	S.ProductManager:RemovePlayer(player)
	S.FlashlightManager:ForceOff(player)
	S.MonsterAI:ForgetPlayer(player)
	table.remove(match.players, index)
	match.stats[player] = nil
	player:SetAttribute("InMatch", false)
	S.HealthManager:Clear(player)
	updateCounts()
	if player.Parent then
		Net.fireClients("Notify", self:GetMatchPlayers(), player.DisplayName .. " left the shift", "info", 3)
		if sendToLobby then
			Net.fireClient("Transition", player, "CLOCKED OUT", "Returning to the parking lot...", 3)
			task.delay(1.2, function()
				self:SendToLobby(player)
			end)
		end
	end
end

----------------------------------------------------------------------
-- rewards
----------------------------------------------------------------------
-- SHAPLIKI for one completed shift (day). Paid once per (run, day, player):
-- the reward id makes a second payment impossible (rejoin, retries). A crew
-- member who disconnected right as the shift ended gets it on next join.
local function shiftShapliki(current: Match, dayResult: any, entry: any, victory: boolean): (number, { any })
	local teamAllAlive = true
	for _, e in dayResult.players do
		if not e.alive then
			teamAllAlive = false
		end
	end
	return Economy.shiftReward({
		completed = dayResult.result == "Complete",
		products = entry.products or 0,
		sideTasks = dayResult.sideTasks or 0,
		livesLost = entry.livesLost or 0,
		teamAllAlive = teamAllAlive,
		victory = victory,
		conditionBonus = ShiftConditions.rewardBonus(dayResult.conditions or {}),
		difficultyMultiplier = current.difficulty.tokenMultiplier,
	})
end

local function payShift(current: Match, dayResult: any, victory: boolean)
	for _, entry in dayResult.players do
		local total, lines = shiftShapliki(current, dayResult, entry, victory)
		local rewardId = current.key .. ":d" .. tostring(dayResult.day)
		local key = tostring(entry.userId)
		current.lastShapliki[key] = { total = total, lines = lines }
		if total > 0 then
			local player = Players:GetPlayerByUserId(entry.userId)
			if player and S.DataManager:Get(player) then
				if S.DataManager:AddShapliki(player, total, rewardId) then
					current.shapliki[key] = (current.shapliki[key] or 0) + total
				end
				if #(dayResult.conditions or {}) > 0 then
					S.DataManager:AddStat(player, "conditionShifts", 1)
				end
				for _, id in dayResult.conditions or {} do
					S.DataManager:Unlock(player, "cond_" .. id)
				end
			else
				S.DataManager:GrantOffline(entry.userId, rewardId, total)
				current.shapliki[key] = (current.shapliki[key] or 0) + total
			end
		end
	end
end

local function awardDay(player: Player, dayResult: any, difficulty: DifficultyConfig.Difficulty)
	local stats = nil
	for _, entry in dayResult.players do
		if entry.userId == player.UserId then
			stats = entry
		end
	end
	local tokens = GameConfig.Rewards.PerDay + (if stats then stats.products * GameConfig.Rewards.PerProduct else 0)
	if stats and stats.livesLost == 0 and stats.alive then
		tokens += GameConfig.Rewards.NoDeathBonus
	end
	tokens = math.floor(tokens * difficulty.tokenMultiplier)
	S.DataManager:AddTokens(player, tokens)
	S.DataManager:AddStat(player, "daysSurvived", 1)
	S.DataManager:AddXP(player, GameConfig.XP.PerDay + (if stats then stats.products * GameConfig.XP.PerProduct else 0))
	S.DataManager:RecordFastestDay(player, dayResult.elapsed)
	return tokens
end

----------------------------------------------------------------------
-- match flow
----------------------------------------------------------------------
local function runMatch(current: Match)
	local mode = GameConfig.mode(current.mode)
	local days = mode.days
	S.UpgradeService:Reset()
	local difficulty = current.difficulty
	local finalResult = "Defeat"
	local reachedDay = 0
	for dayIndex = 1, #days do
		if match ~= current then
			return
		end
		current.day = dayIndex
		if dayIndex > 1 then
			for _, player in GameManager:GetMatchPlayers() do
				S.HealthManager:ApplyDayRecovery(player, difficulty)
			end
			updateCounts()
		end
		local ok, dayResult = pcall(function()
			return S.RoundManager:RunDay(dayIndex, difficulty, current.tension, mode.id)
		end)
		if not ok then
			warn("[GameManager] day crashed: " .. tostring(dayResult))
			dayResult = { result = "Abandoned", day = dayIndex, elapsed = 0, quota = 0, collected = 0, livesLost = 0, players = {}, frenzy = false }
		end
		table.insert(current.dayResults, dayResult)
		if dayResult.result == "Abandoned" then
			finalResult = "Abandoned"
			break
		end
		if dayResult.result == "Defeat" then
			finalResult = "Defeat"
			reachedDay = dayIndex
			break
		end
		-- day complete
		reachedDay = dayIndex + 1
		-- dynamic difficulty: fast flawless days raise the tension, rough days ease it a bit
		local dayLength = days[dayIndex].time * difficulty.timeMultiplier
		if dayResult.elapsed < dayLength * 0.55 and dayResult.livesLost == 0 then
			current.tension = math.min(0.3, current.tension + 0.1)
		elseif dayResult.livesLost >= math.max(2, #GameManager:GetMatchPlayers() * 2) then
			current.tension = math.max(0, current.tension - 0.05)
		end
		local tokensByPlayer = {}
		for _, player in GameManager:GetMatchPlayers() do
			tokensByPlayer[tostring(player.UserId)] = awardDay(player, dayResult, difficulty)
		end
		payShift(current, dayResult, dayIndex == #days)
		local balances = {}
		for _, player in GameManager:GetMatchPlayers() do
			local profile = S.DataManager:Get(player)
			balances[tostring(player.UserId)] = if profile then profile.shapliki or 0 else 0
		end
		if dayIndex == #days then
			finalResult = "Victory"
			break
		end
		MatchState.set("Phase", "Results")
		local upgradeOffer = S.UpgradeService:Offer(3)
		Net.fireClients("Results", GameManager:GetMatchPlayers(), {
			kind = "Day",
			day = dayIndex,
			maxDays = #days,
			survivors = dayResult.survivors,
			crew = #GameManager:GetMatchPlayers(),
			upgrades = upgradeOffer,
			quota = dayResult.quota,
			collected = dayResult.collected,
			livesLost = dayResult.livesLost,
			time = dayResult.elapsed,
			frenzy = dayResult.frenzy,
			players = dayResult.players,
			tokens = tokensByPlayer,
			shapliki = current.lastShapliki,
			balances = balances,
			sideTasks = dayResult.sideTasks or 0,
			conditions = dayResult.conditions or {},
			nextDay = dayIndex + 1,
			nextQuota = if mode.fixedQuota then days[dayIndex + 1].quota else math.max(1, math.floor(days[dayIndex + 1].quota * difficulty.quotaMultiplier + 0.5)),
			duration = GameConfig.ResultsSeconds,
		})
		task.wait(GameConfig.ResultsSeconds)
		local picked = S.UpgradeService:Resolve()
		if picked then
			Net.fireClients("Notify", GameManager:GetMatchPlayers(), "Crew upgrade: " .. picked.name .. " - " .. picked.description, "success", 6)
		end
	end

	if match ~= current then
		return
	end
	-- ENDING --------------------------------------------------------------
	current.ending = true
	local players = GameManager:GetMatchPlayers()
	MatchState.set("Phase", if finalResult == "Victory" then "Victory" else "Defeat")
	local totalProducts, totalLivesLost, totalTime = 0, 0, 0
	for _, r in current.dayResults do
		totalProducts += r.collected or 0
		totalLivesLost += r.livesLost or 0
		totalTime += r.elapsed or 0
	end
	local tokens = {}
	for _, player in players do
		local reward = 0
		if finalResult == "Victory" then
			reward = math.floor(GameConfig.Rewards.Victory * difficulty.tokenMultiplier)
			S.DataManager:AddTokens(player, reward)
			S.DataManager:AddStat(player, "wins", 1)
			S.DataManager:AddXP(player, GameConfig.XP.Victory)
		end
		tokens[tostring(player.UserId)] = reward
		if finalResult ~= "Abandoned" then
			S.DataManager:SubmitScore(player, math.max(1, reachedDay), difficulty.id)
			-- shift history (last 10 runs)
			S.DataManager:RecordShift(player, {
				t = os.time(),
				mode = current.mode,
				difficulty = difficulty.id,
				result = finalResult,
				day = if finalResult == "Victory" then #days else current.day,
				shapliki = current.shapliki[tostring(player.UserId)] or 0,
				conditions = current.conditions,
			})
		end
		task.spawn(function()
			S.DataManager:Save(player)
		end)
	end
	if finalResult ~= "Abandoned" and #players > 0 then
		local lastDay = current.dayResults[#current.dayResults]
		Net.fireClients("Results", players, {
			kind = finalResult,
			day = current.day,
			maxDays = #days,
			daysCleared = if finalResult == "Victory" then #days else current.day - 1,
			totalProducts = totalProducts,
			livesLost = totalLivesLost,
			time = totalTime,
			players = if lastDay then lastDay.players else {},
			tokens = tokens,
			shapliki = current.lastShapliki,
			runShapliki = current.shapliki,
			balances = (function()
				local b = {}
				for _, player in players do
					local profile = S.DataManager:Get(player)
					b[tostring(player.UserId)] = if profile then profile.shapliki or 0 else 0
				end
				return b
			end)(),
			conditions = current.conditions,
			difficulty = difficulty.displayName,
			duration = GameConfig.EndingSeconds,
		})
		task.wait(GameConfig.EndingSeconds)
	end
	GameManager:EndMatch()
end

function GameManager:StartMatch(players: { Player }, difficultyId: string, modeId: string?, conditions: { string }?): boolean
	if match then
		return false -- one match per server: prevents duplicated matches
	end
	if S.Healthy == false then
		warn("[GameManager] refusing to start a match: server is not healthy")
		return false
	end
	-- central safety check: never start a shift in a broken state
	local check = S.DiagnosticsService:PreMatch(modeId)
	if not check.ok then
		for _, player in players do
			if player.Parent then
				Net.fireClient("Notify", player, "The store failed its safety check - the shift was not started. (" .. tostring(check.critical[1]) .. ")", "danger", 8)
			end
		end
		return false
	end
	departed = {}
	local valid = {}
	for _, player in players do
		if player.Parent and not table.find(valid, player) then
			-- never start someone whose profile is still loading (rewards / class
			-- would be applied to a temporary profile)
			if S.DataManager:IsReady(player) then
				table.insert(valid, player)
			else
				Net.fireClient("Notify", player, "Your profile is still loading - you'll join the next shift.", "warning", 5)
				task.defer(function()
					self:SendToLobby(player)
				end)
			end
		end
	end
	if #valid == 0 then
		return false
	end
	matchCounter += 1
	local difficulty = DifficultyConfig.get(difficultyId)
	local current: Match = {
		id = matchCounter,
		players = valid,
		difficulty = difficulty,
		mode = GameConfig.mode(modeId).id,
		startedAt = os.clock(),
		day = 0,
		stats = {},
		dayResults = {},
		ending = false,
		tension = 0,
		key = string.format("%s-%d-%d", if game.JobId ~= "" then game.JobId else "studio", os.time(), matchCounter),
		conditions = ShiftConditions.sanitize(conditions or {}),
		shapliki = {},
		lastShapliki = {},
	}
	match = current
	-- the run's seed: shift incidents, layout variation and optional tasks
	-- are reproducible from it (printed for bug reports)
	local seed = (os.time() * 7 + matchCounter * 131) % 2147483
	MatchState.reset()
	S.ShiftDirector:SetConditions(current.conditions, seed)
	MatchState.set("MatchActive", true)
	MatchState.set("Difficulty", difficulty.id)
	for _, player in valid do
		current.stats[player] = { products = 0, hits = 0, accidents = 0 }
		S.HealthManager:Setup(player, difficulty.lives) -- Alive BEFORE InMatch: clients never see "in match + dead"
		player:SetAttribute("InMatch", true)
		S.DataManager:AddStat(player, "gamesPlayed", 1)
	end
	updateCounts()
	task.spawn(function()
		local ok, err = pcall(runMatch, current)
		if not ok then
			warn("[GameManager] match crashed: " .. tostring(err))
			if match == current then
				GameManager:EndMatch()
			end
		end
	end)
	return true
end

function GameManager:EndMatch()
	local current = match
	if not current then
		return
	end
	match = nil
	S.MonsterAI:Despawn()
	S.EventManager:StopDay()
	S.SideTaskService:EndDay()
	S.ItemService:ResetShift()
	S.ShiftDirector:Reset()
	S.HidingManager:ExitAll()
	S.ProductManager:EndDay()
	S.CartManager:Clear()
	S.FlashlightManager:ClearBatteries()
	S.PickupService:Clear()
	MatchState.reset()
	local players = {}
	for _, player in current.players do
		if player.Parent then
			table.insert(players, player)
			player:SetAttribute("InMatch", false)
			S.HealthManager:Clear(player)
		end
	end
	if S.Mode == "GamePlace" and lobbyPlaceId() ~= 0 and #players > 0 then
		local ok, err = pcall(function()
			TeleportService:TeleportAsync(lobbyPlaceId(), players)
		end)
		if not ok then
			warn("[GameManager] teleport back failed: " .. tostring(err))
		end
		return
	end
	for _, player in players do
		task.spawn(function()
			self:SendToLobby(player)
		end)
	end
	S.LobbyManager:OnMatchEnded()
end

----------------------------------------------------------------------
-- multi-place: the game place waits for the teleported crew
----------------------------------------------------------------------
local function runGamePlace()
	local expected: { number } = {}
	local difficultyId = "Normal"
	local modeId = GameConfig.DefaultMode
	local conditions: { string } = {}
	local deadline = os.clock() + GameConfig.WaitForTeleportedPlayers
	local arrived: { Player } = {}
	local function onJoin(player: Player)
		local data = player:GetJoinData()
		local teleportData = data and data.TeleportData
		if type(teleportData) == "table" then
			if type(teleportData.expected) == "table" and #expected == 0 then
				for _, id in teleportData.expected do
					if type(id) == "number" then
						table.insert(expected, id)
					end
				end
			end
			if DifficultyConfig.isValid(teleportData.difficulty) then
				difficultyId = teleportData.difficulty
			end
			if type(teleportData.mode) == "string" and GameConfig.Modes[teleportData.mode] then
				modeId = teleportData.mode
			end
			if #conditions == 0 then
				conditions = ShiftConditions.sanitize(teleportData.conditions) -- never trusted as-is
			end
		end
		if match and departed[player.UserId] then
			return -- reconnecting crew member: handled by the PlayerAdded rejoin
		end
		if match then
			-- latecomer: this crew is already on shift
			Net.fireClient("Notify", player, "This shift already started. Sending you back...", "info", 4)
			task.delay(3, function()
				GameManager:SendToLobby(player)
			end)
			return
		end
		table.insert(arrived, player)
		S.CharacterService:Spawn(player, S.Layout.playerSpawns[1])
	end
	Players.PlayerAdded:Connect(onJoin)
	for _, player in Players:GetPlayers() do
		onJoin(player)
	end
	while os.clock() < deadline do
		if #expected > 0 and #arrived >= #expected then
			break
		end
		task.wait(0.5)
	end
	-- give the last joiner a moment to load
	task.wait(2)
	GameManager:StartMatch(arrived, difficultyId, modeId, conditions)
end

function GameManager:Init(services)
	S = services
end

function GameManager:Start()
	Net.on("LeaveMatch", function(player)
		if self:IsInMatch(player) then
			self:RemovePlayer(player, true)
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		if self:IsInMatch(player) then
			self:RemovePlayer(player, false)
		end
	end)
	-- reconnect: back into the running shift once the profile is loaded
	Players.PlayerAdded:Connect(function(player)
		if departed[player.UserId] then
			task.spawn(function()
				S.DataManager:AwaitProfileReady(player, 30)
				if player.Parent and self:CanRejoin(player) then
					self:Rejoin(player)
				end
			end)
		end
	end)
	if S.Mode == "GamePlace" then
		task.spawn(runGamePlace)
	end
end

return GameManager
