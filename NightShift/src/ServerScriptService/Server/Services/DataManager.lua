--!strict
-- DataManager: persistent player profiles (stats, tokens, settings) and the
-- global "longest shift" leaderboard.
--
-- * UpdateAsync with retries + exponential backoff
-- * a profile that failed to load is never saved (protects real data)
-- * autosave loop + save on leave + BindToClose
-- * works in Studio without API access (falls back to session-only data)

local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local GameConfig = require(Shared.Config.GameConfig)
local DifficultyConfig = require(Shared.Config.DifficultyConfig)
local Net = require(Shared.Util.Net)
local SessionLock = require(Shared.Util.SessionLock)
local Signal = require(Shared.Util.Signal)
local ProfileSchema = require(script.Parent.ProfileSchema)
local ShopConfig = require(Shared.Config.ShopConfig)
local Economy = require(Shared.Util.Economy)

local DataManager = {}
local S: any

export type Settings = {
	musicVolume: number,
	sfxVolume: number,
	sensitivity: number,
	quality: string,
	cameraEffects: boolean,
	headBob: boolean,
	uiScale: number,
	showNoiseNumbers: boolean,
	fieldOfView: number,
	ambientVolume: number,
	monsterVolume: number,
	captions: boolean,
	productHighlights: boolean,
	jumpscares: boolean,
	language: string, -- "auto" | "en" | "ru"
	masterVolume: number,
	musicEnabled: boolean,
	effects: boolean, -- dust / steam / fog particles
	runMode: string, -- "hold" | "toggle"
	sneakMode: string, -- "hold" | "toggle"
	uiVolume: number, -- interface sounds (SoundGroup "UI")
	buttonOpacity: number, -- mobile on-screen buttons 0.3..1
	showBody: boolean, -- own arms / legs in first person
}

local DEFAULT_SETTINGS: Settings = {
	musicVolume = 0.7,
	sfxVolume = 0.85,
	sensitivity = 1,
	quality = "High",
	cameraEffects = true,
	headBob = true,
	uiScale = 1,
	showNoiseNumbers = true,
	fieldOfView = 75,
	ambientVolume = 0.8,
	monsterVolume = 1,
	captions = false,
	productHighlights = true,
	jumpscares = true,
	language = "auto",
	runMode = "hold",
	sneakMode = "toggle",
	masterVolume = 1,
	musicEnabled = true,
	effects = true,
	uiVolume = 0.8,
	buttonOpacity = 1,
	showBody = true,
}

local function defaultProfile()
	return {
		schema = ProfileSchema.Current,
		tokens = 0,
		totalTokens = 0,
		stats = {
			gamesPlayed = 0,
			wins = 0,
			bestDay = 0,
			bestScore = 0,
			daysSurvived = 0,
			productsCollected = 0,
			deaths = 0,
			livesLost = 0,
			fastestDay = 0, -- seconds, 0 = none
			powerRestored = 0,
			hides = 0,
			chipsEaten = 0,
			notesFound = 0,
			sideTasks = 0,
			conditionShifts = 0,
			noiseBombs = 0,
			signalsSent = 0,
		},
		shapliki = 0, -- shift currency (ItemService), separate from tokens
		totalShapliki = 0,
		items = {}, -- [itemId] = count (shift tools)
		rewardLog = {}, -- reward ids already paid (Economy.alreadyPaid)
		history = {}, -- last shifts: { t, mode, difficulty, result, day, shapliki, conditions }
		collections = {}, -- [entryId] = true (CollectionConfig)
		achievements = {}, -- [achievementId] = unix time completed (rewarded once)
		daily = {}, -- { day = "YYYYMMDD", progress = { [stat] = n }, claimed = { [taskId] = true } }
		settings = table.clone(DEFAULT_SETTINGS),
		notes = {}, -- [noteId] = true
		xp = 0,
		inventory = { beam_warm = true, badge_none = true }, -- [itemId] = true
		equipped = { Flashlight = "beam_warm", Badge = "badge_none" },
		redeemed = {}, -- [CODE] = os.time() when redeemed
		class = "Universal",
	}
end

-- Profile states:
--   Loading     data is being fetched: NO profile is exposed, nothing may change it
--   Ready       real data loaded, saved normally
--   SessionOnly no DataStore (Studio without API access): playable, never saved
--   Failed      loading failed: playable with a temporary profile, never saved
-- saveState (UI): "Saved" | "Saving" | "Unsaved" | "Error" | "Off"
-- saving: a write is in flight (saves of one profile never overlap)
-- released: the session lock was given up on leave - no write may follow
-- changeId: bumped by every markDirty; a save only clears `dirty` when no
--           change happened while it was writing
type Session = { profile: any, state: string, dirty: boolean, lastSave: number, failures: number, saveState: string, saving: boolean?, released: boolean?, changeId: number? }

DataManager.ProfileReady = Signal.new() -- (player, state) fired once the profile is usable
DataManager.StatChanged = Signal.new() -- (player, stat, newValue, delta) - achievements / daily tasks
local sessions: { [Player]: Session } = {}

local store: DataStore? = nil
local backupStore: DataStore? = nil -- periodic copies used to recover corrupted profiles
local leaderboardStore: OrderedDataStore? = nil
local storesAvailable = true
-- Rewards for players who left before a shift paid out (see GrantOffline /
-- claimPending below). Both are forward-declared HERE: Init() assigns the
-- store and Load() spawns claimPending, and both functions are defined above
-- the place where these used to be declared (a Luau scope bug: Init wrote a
-- global, GrantOffline read a nil local, Load spawned a nil function).
local pendingStore: DataStore? = nil
local claimPending: (Player) -> ()
local leaderboardCache: { any } = {}
local leaderboardFetchedAt = -math.huge

local function deepMerge(target: any, defaults: any): any
	for key, value in defaults do
		if type(value) == "table" then
			if type(target[key]) ~= "table" then
				target[key] = table.clone(value)
			else
				deepMerge(target[key], value)
			end
		elseif target[key] == nil or typeof(target[key]) ~= typeof(value) then
			target[key] = value
		end
	end
	return target
end

local function retry<T>(label: string, fn: () -> T): (boolean, T?)
	local delay = 1
	for attempt = 1, 4 do
		local ok, result = pcall(fn)
		if ok then
			return true, result
		end
		warn(string.format("[DataManager] %s failed (attempt %d): %s", label, attempt, tostring(result)))
		if attempt < 4 then
			task.wait(delay)
			delay *= 2
		end
	end
	return false, nil
end

local function key(player: Player): string
	return "player_" .. tostring(player.UserId)
end

function DataManager:Init(services)
	S = services
	local ok, err = pcall(function()
		store = DataStoreService:GetDataStore(GameConfig.DataStoreName)
		leaderboardStore = DataStoreService:GetOrderedDataStore(GameConfig.LeaderboardStoreName)
		backupStore = DataStoreService:GetDataStore(GameConfig.DataStoreName .. "_Backup")
		pendingStore = DataStoreService:GetDataStore(GameConfig.DataStoreName .. "_Pending")
	end)
	if not ok then
		storesAvailable = false
		warn("[DataManager] DataStores unavailable (enable Studio API access to test saving): " .. tostring(err))
	end
end

-- Session locking is a LEASE: the owning server refreshes it on every autosave
-- (GameConfig.AutosaveInterval < LOCK_LEASE). A lock is only ever taken over
-- once it is stale (its owner stopped refreshing = crashed). An active session
-- is NEVER force-stolen: the joining server waits, and if the previous server
-- is still holding the lease the player is asked to rejoin.
local LOCK_LEASE = 150 -- seconds a lock stays valid without refresh
local LOCK_WAIT = 45 -- how long a joining server waits for the previous one to release
local BACKUP_INTERVAL = 300 -- seconds between backup copies

local function jobId(): string
	return if game.JobId ~= "" then game.JobId else "studio"
end

local lastBackup: { [Player]: number } = {}

local function loadBackup(player: Player): any
	if not backupStore then
		return nil
	end
	local ok, data = retry("backup load " .. player.Name, function()
		return (backupStore :: DataStore):GetAsync(key(player))
	end)
	return if ok and type(data) == "table" then data else nil
end

function DataManager:Load(player: Player)
	local session: Session = { profile = nil, state = "Loading", dirty = false, lastSave = os.clock(), failures = 0, saveState = "Off" }
	sessions[player] = session
	player:SetAttribute("ProfileState", "Loading")
	if not storesAvailable or not store or player.UserId <= 0 then
		session.profile = defaultProfile()
		self:_finishLoad(player, session, "SessionOnly")
		return session.profile
	end
	local started = os.clock()
	local loadedData: any = nil
	local corrupted = false
	local status = "error"
	while player.Parent and os.clock() - started < LOCK_WAIT do
		local success = retry("load " .. player.Name, function()
			(store :: DataStore):UpdateAsync(key(player), function(old)
				if old ~= nil and type(old) ~= "table" then
					corrupted = true
					old = nil -- rebuilt below from the backup
				end
				local value, result = SessionLock.acquire(old, jobId(), os.time(), LOCK_LEASE)
				status = result
				if value then
					loadedData = value
				end
				return value
			end)
			return true
		end)
		if not success then
			status = "error"
			break
		end
		if status == "acquired" then
			break
		end
		task.wait(3) -- another server still holds a fresh lease (it is saving)
	end
	if not player.Parent then
		sessions[player] = nil
		return nil
	end
	if status == "acquired" then
		if corrupted then
			warn("[DataManager] profile of " .. player.Name .. " was corrupted; restoring from backup")
			local backup = loadBackup(player)
			if backup then
				loadedData = backup
				session.dirty = true
			end
		end
		local profile = if type(loadedData) == "table" then loadedData else defaultProfile()
		profile = ProfileSchema.migrate(profile)
		session.profile = deepMerge(profile, defaultProfile())
		session.profile._lock = nil
		lastBackup[player] = os.clock()
		self:_finishLoad(player, session, "Ready")
		task.spawn(claimPending, player)
	elseif status == "locked" then
		-- never steal an active session: ask the player to come back in a moment
		warn("[DataManager] " .. player.Name .. "'s data is still in use by another server")
		player:Kick("Your save is still being written by another server. Please rejoin in a minute.")
		sessions[player] = nil
		return nil
	else
		warn("[DataManager] could not load data for " .. player.Name .. "; progress will NOT be saved this session")
		session.profile = defaultProfile()
		self:_finishLoad(player, session, "Failed")
		Net.fireClient("Notify", player, "Your progress could not be loaded. It won't be saved this session.", "warning", 8)
	end
	return session.profile
end

function DataManager:_finishLoad(player: Player, session: Session, state: string)
	session.state = state
	session.saveState = if state == "Ready" then "Saved" else "Off"
	player:SetAttribute("ProfileState", state)
	player:SetAttribute("SaveState", session.saveState)
	DataManager.ProfileReady:Fire(player, state)
	Net.fireClient("ProfileUpdate", player, self:PublicProfile(player))
end

-- Yields until the profile left the Loading state (or timeout). Returns the state.
function DataManager:AwaitProfileReady(player: Player, timeout: number?): string
	local deadline = os.clock() + (timeout or 30)
	while player.Parent and os.clock() < deadline do
		local session = sessions[player]
		if session and session.state ~= "Loading" then
			return session.state
		end
		task.wait(0.1)
	end
	local session = sessions[player]
	return if session then session.state else "Missing"
end

function DataManager:GetState(player: Player): string
	local session = sessions[player]
	return if session then session.state else "Missing"
end

-- true when the profile is usable (Ready, SessionOnly or Failed)
function DataManager:IsReady(player: Player): boolean
	local state = self:GetState(player)
	return state == "Ready" or state == "SessionOnly" or state == "Failed"
end

-- true when changes are actually written to the DataStore
function DataManager:IsPersistent(player: Player): boolean
	return self:GetState(player) == "Ready"
end

local function setSaveState(player: Player, session: Session, value: string)
	session.saveState = value
	player:SetAttribute("SaveState", value)
end

-- release = true when the player leaves (unlocks the profile for the next server)
function DataManager:Save(player: Player, force: boolean?, release: boolean?)
	local session = sessions[player]
	if not session or session.state ~= "Ready" or not store then
		return false -- never write a temporary / failed / loading profile over real data
	end
	if session.released then
		return false -- the lock was released on leave: a late autosave would re-lock it
	end
	if not session.dirty and not force and not release then
		return true
	end
	-- one write at a time: an autosave still in flight when the player leaves
	-- must finish BEFORE the releasing save, otherwise it could land after it
	-- and lock the profile again (the next server would then wait / kick)
	local waited = 0
	while session.saving and waited < 30 do
		waited += task.wait(0.1)
	end
	if session.released then
		return false
	end
	if session.saving then
		-- the previous write is STILL running after 30 s: never start a second
		-- one in parallel (it could land after it and overwrite newer data).
		-- Not saved now; the data stays dirty for the next attempt.
		warn("[DataManager] previous save of " .. player.Name .. " still running; this save is skipped")
		return false
	end
	session.saving = true
	local changeAt = session.changeId or 0
	setSaveState(player, session, "Saving")
	local snapshot = table.clone(session.profile)
	snapshot.stats = table.clone(session.profile.stats)
	snapshot.settings = table.clone(session.profile.settings)
	snapshot.notes = table.clone(session.profile.notes or {})
	snapshot.inventory = table.clone(session.profile.inventory or {})
	snapshot.equipped = table.clone(session.profile.equipped or {})
	snapshot.redeemed = table.clone(session.profile.redeemed or {})
	local status = "error"
	local ok = retry("save " .. player.Name, function()
		(store :: DataStore):UpdateAsync(key(player), function(old)
			local value, result = SessionLock.commit(old, snapshot, jobId(), os.time(), LOCK_LEASE, release == true)
			status = result
			return value
		end)
		return true
	end)
	session.saving = false
	if ok and status == "saved" then
		session.failures = 0
		if release then
			session.released = true
		end
		-- something changed while we were writing: keep it dirty for the next save
		session.dirty = (session.changeId or 0) ~= changeAt
		setSaveState(player, session, if session.dirty then "Unsaved" else "Saved")
		session.lastSave = os.clock()
		session.profile._version = (tonumber(session.profile._version) or 0) + 1
		-- periodic backup copy used to recover from corrupted data
		if backupStore and (release or os.clock() - (lastBackup[player] or 0) > BACKUP_INTERVAL) then
			lastBackup[player] = os.clock()
			local backup = table.clone(snapshot)
			backup._lock = nil
			pcall(function()
				(backupStore :: DataStore):SetAsync(key(player), backup)
			end)
		end
	elseif status == "stolen" then
		-- another server owns this profile now: never overwrite its newer data
		warn("[DataManager] session for " .. player.Name .. " was taken by another server; not saving")
		session.state = "Failed"
		player:SetAttribute("ProfileState", "Failed")
		setSaveState(player, session, "Off")
	else
		-- DataStore outage: keep the data dirty, retry on the next autosave
		session.failures += 1
		session.dirty = true
		setSaveState(player, session, "Error")
		if session.failures == 1 then
			Net.fireClient("Notify", player, "Saving failed - retrying automatically. Your progress is kept.", "warning", 5)
		end
	end
	return status == "saved"
end

-- nil while Loading: callers must treat "no profile" as "not allowed yet"
function DataManager:Get(player: Player): any
	local session = sessions[player]
	if not session or session.state == "Loading" then
		return nil
	end
	return session.profile
end

local function markDirty(player: Player)
	local session = sessions[player]
	if session and session.state ~= "Loading" then
		session.dirty = true
		session.changeId = (session.changeId or 0) + 1
		if session.state == "Ready" and session.saveState == "Saved" then
			setSaveState(player, session, "Unsaved")
		end
	end
end

function DataManager:MarkDirty(player: Player)
	markDirty(player)
end

function DataManager:AddStat(player: Player, stat: string, delta: number)
	local profile = self:Get(player)
	if profile and type(profile.stats[stat]) == "number" then
		profile.stats[stat] += delta
		markDirty(player)
		DataManager.StatChanged:Fire(player, stat, profile.stats[stat], delta)
	end
end

function DataManager:SetStatMax(player: Player, stat: string, value: number)
	local profile = self:Get(player)
	if profile and type(profile.stats[stat]) == "number" and value > profile.stats[stat] then
		profile.stats[stat] = value
		markDirty(player)
	end
end

function DataManager:RecordFastestDay(player: Player, seconds: number)
	local profile = self:Get(player)
	if profile and (profile.stats.fastestDay == 0 or seconds < profile.stats.fastestDay) then
		profile.stats.fastestDay = math.floor(seconds)
		markDirty(player)
	end
end

function DataManager:AddTokens(player: Player, amount: number)
	local profile = self:Get(player)
	if profile and amount > 0 then
		profile.tokens += amount
		profile.totalTokens += amount
		markDirty(player)
		Net.fireClient("ProfileUpdate", player, self:PublicProfile(player))
	end
end

----------------------------------------------------------------------
-- shapliki (shift currency) + shift tools + history + collections
----------------------------------------------------------------------
-- Pays a reward ONCE per reward id (a shift that ends twice, a rejoin, a
-- retried request never pays again). Returns true when it was paid now.
function DataManager:AddShapliki(player: Player, amount: number, rewardId: string?): boolean
	local profile = self:Get(player)
	if not profile or amount ~= amount or amount <= 0 then
		return false
	end
	profile.rewardLog = profile.rewardLog or {}
	if rewardId then
		if Economy.alreadyPaid(profile.rewardLog, rewardId) then
			return false
		end
		Economy.markPaid(profile.rewardLog, rewardId)
	end
	amount = math.floor(amount)
	profile.shapliki = (profile.shapliki or 0) + amount
	profile.totalShapliki = (profile.totalShapliki or 0) + amount
	markDirty(player)
	Net.fireClient("ProfileUpdate", player, self:PublicProfile(player))
	return true
end

function DataManager:SpendShapliki(player: Player, amount: number): boolean
	local profile = self:Get(player)
	if not profile or amount ~= amount or amount < 0 or (profile.shapliki or 0) < amount then
		return false
	end
	profile.shapliki -= math.floor(amount)
	markDirty(player)
	return true
end

function DataManager:ItemCount(player: Player, itemId: string): number
	local profile = self:Get(player)
	return if profile and profile.items then (profile.items[itemId] or 0) else 0
end

function DataManager:ChangeItem(player: Player, itemId: string, delta: number): number
	local profile = self:Get(player)
	if not profile then
		return 0
	end
	profile.items = profile.items or {}
	profile.items[itemId] = math.max(0, (profile.items[itemId] or 0) + delta)
	markDirty(player)
	Net.fireClient("ProfileUpdate", player, self:PublicProfile(player))
	return profile.items[itemId]
end

function DataManager:RecordShift(player: Player, entry: any)
	local profile = self:Get(player)
	if not profile then
		return
	end
	profile.history = profile.history or {}
	table.insert(profile.history, 1, entry)
	while #profile.history > 10 do
		table.remove(profile.history)
	end
	markDirty(player)
end

-- returns true when the entry was newly unlocked
function DataManager:Unlock(player: Player, entryId: string): boolean
	local profile = self:Get(player)
	if not profile then
		return false
	end
	profile.collections = profile.collections or {}
	if profile.collections[entryId] then
		return false
	end
	profile.collections[entryId] = true
	markDirty(player)
	return true
end

-- A reward for a player who already LEFT (disconnected while the shift ended):
-- stored in a separate DataStore and paid on their next load, still once per
-- reward id (their profile is locked by another server meanwhile, so it is
-- never written directly).
function DataManager:GrantOffline(userId: number, rewardId: string, amount: number)
	if not pendingStore or userId <= 0 or amount <= 0 then
		return
	end
	task.spawn(function()
		retry("pending reward " .. userId, function()
			(pendingStore :: DataStore):UpdateAsync("pending_" .. userId, function(old)
				local list = if type(old) == "table" then old else {}
				for _, e in list do
					if e.id == rewardId then
						return list
					end
				end
				table.insert(list, { id = rewardId, shapliki = math.floor(amount) })
				while #list > 20 do
					table.remove(list, 1)
				end
				return list
			end)
			return true
		end)
	end)
end

claimPending = function(player: Player)
	if not pendingStore then
		return
	end
	-- 1) read (do NOT clear yet): if this server dies before the profile is
	--    saved, the rewards are still waiting in the pending store
	local okRead, data = retry("read pending " .. player.Name, function()
		return (pendingStore :: DataStore):GetAsync("pending_" .. player.UserId)
	end)
	if not okRead or type(data) ~= "table" or #data == 0 then
		return
	end
	-- 2) credit; each reward id is paid at most once (profile.rewardLog), so a
	--    second claim after a crash or a parallel server can't pay twice
	local handled: { [string]: boolean } = {}
	for _, e in data do
		if type(e) == "table" and type(e.id) == "string" and type(e.shapliki) == "number" then
			handled[e.id] = true
			if DataManager:AddShapliki(player, e.shapliki, e.id) then
				Net.fireClient("Notify", player, "Reward from your last shift: +" .. e.shapliki .. " shapliki", "reward", 6)
			end
		end
	end
	if next(handled) == nil or not player.Parent then
		return
	end
	-- 3) persist the profile first, 4) then remove exactly the entries paid
	--    (entries granted meanwhile by another server stay for the next join)
	if not DataManager:Save(player, true) then
		return
	end
	retry("clear pending " .. player.Name, function()
		(pendingStore :: DataStore):UpdateAsync("pending_" .. player.UserId, function(old)
			if type(old) ~= "table" then
				return nil
			end
			local keep = {}
			for _, e in old do
				if not (type(e) == "table" and handled[e.id]) then
					table.insert(keep, e)
				end
			end
			return keep
		end)
		return true
	end)
end

-- admin panel: take tokens away (never below 0). Returns the amount taken.
function DataManager:RemoveTokens(player: Player, amount: number): number
	local profile = self:Get(player)
	if not profile or amount <= 0 then
		return 0
	end
	local taken = math.min(profile.tokens, math.floor(amount))
	profile.tokens -= taken
	markDirty(player)
	Net.fireClient("ProfileUpdate", player, self:PublicProfile(player))
	return taken
end

function DataManager:TitleFor(totalTokens: number): string
	local title = GameConfig.Titles[1].title
	for _, entry in GameConfig.Titles do
		if totalTokens >= entry.tokens then
			title = entry.title
		end
	end
	return title
end

-- score encodes the reached day and the difficulty: day * 10 + difficultyRank
function DataManager:SubmitScore(player: Player, dayReached: number, difficulty: string)
	local rank = table.find(DifficultyConfig.Order, difficulty) or 2
	local score = dayReached * 10 + rank
	local profile = self:Get(player)
	if not profile then
		return
	end
	self:SetStatMax(player, "bestDay", dayReached)
	if score > profile.stats.bestScore then
		profile.stats.bestScore = score
		markDirty(player)
		if leaderboardStore and player.UserId > 0 then
			task.spawn(function()
				retry("leaderboard", function()
					(leaderboardStore :: OrderedDataStore):UpdateAsync(tostring(player.UserId), function(old)
						return math.max(tonumber(old) or 0, score)
					end)
					return true
				end)
			end)
		end
	end
end

function DataManager:GetLeaderboard(): { any }
	if os.clock() - leaderboardFetchedAt < 60 or not leaderboardStore then
		return leaderboardCache
	end
	leaderboardFetchedAt = os.clock()
	local ok, pages = pcall(function()
		return (leaderboardStore :: OrderedDataStore):GetSortedAsync(false, 10)
	end)
	if not ok or not pages then
		return leaderboardCache
	end
	local entries = {}
	for rank, item in (pages :: DataStorePages):GetCurrentPage() do
		local userId = tonumber(item.key) or 0
		local nameOk, name = pcall(function()
			return Players:GetNameFromUserIdAsync(userId)
		end)
		local score = tonumber(item.value) or 0
		local day = score // 10
		local diff = DifficultyConfig.Order[score % 10] or "Normal"
		table.insert(entries, { rank = rank, name = if nameOk then name else ("#" .. userId), day = day, difficulty = diff })
	end
	leaderboardCache = entries
	return entries
end

local function clamp(value: any, min: number, max: number, default: number): number
	if type(value) ~= "number" or value ~= value then
		return default
	end
	return math.clamp(value, min, max)
end

function DataManager:SetSettings(player: Player, incoming: any)
	if type(incoming) ~= "table" then
		return
	end
	local profile = self:Get(player)
	if not profile then
		return
	end
	local current = profile.settings
	local nextSettings: Settings = {
		musicVolume = clamp(incoming.musicVolume, 0, 1, current.musicVolume),
		sfxVolume = clamp(incoming.sfxVolume, 0, 1, current.sfxVolume),
		sensitivity = clamp(incoming.sensitivity, 0.1, 3, current.sensitivity),
		quality = if incoming.quality == "Low" or incoming.quality == "Medium" or incoming.quality == "High" or incoming.quality == "Ultra" then incoming.quality else current.quality,
		cameraEffects = if type(incoming.cameraEffects) == "boolean" then incoming.cameraEffects else current.cameraEffects,
		headBob = if type(incoming.headBob) == "boolean" then incoming.headBob else current.headBob,
		uiScale = clamp(incoming.uiScale, 0.7, 1.3, current.uiScale),
		showNoiseNumbers = if type(incoming.showNoiseNumbers) == "boolean" then incoming.showNoiseNumbers else current.showNoiseNumbers,
		fieldOfView = clamp(incoming.fieldOfView, 60, 95, current.fieldOfView),
		ambientVolume = clamp(incoming.ambientVolume, 0, 1, current.ambientVolume or 0.8),
		monsterVolume = clamp(incoming.monsterVolume, 0.3, 1, current.monsterVolume or 1),
		captions = if type(incoming.captions) == "boolean" then incoming.captions else (current.captions == true),
		productHighlights = if type(incoming.productHighlights) == "boolean" then incoming.productHighlights else (current.productHighlights ~= false),
		jumpscares = if type(incoming.jumpscares) == "boolean" then incoming.jumpscares else (current.jumpscares ~= false),
		language = if incoming.language == "auto" or incoming.language == "en" or incoming.language == "ru" then incoming.language else (current.language or "auto"),
		masterVolume = clamp(incoming.masterVolume, 0, 1, current.masterVolume or 1),
		musicEnabled = if type(incoming.musicEnabled) == "boolean" then incoming.musicEnabled else (current.musicEnabled ~= false),
		effects = if type(incoming.effects) == "boolean" then incoming.effects else (current.effects ~= false),
		runMode = if incoming.runMode == "hold" or incoming.runMode == "toggle" then incoming.runMode else (current.runMode or "hold"),
		sneakMode = if incoming.sneakMode == "hold" or incoming.sneakMode == "toggle" then incoming.sneakMode else (current.sneakMode or "toggle"),
		uiVolume = clamp(incoming.uiVolume, 0, 1, current.uiVolume or 0.8),
		buttonOpacity = clamp(incoming.buttonOpacity, 0.3, 1, current.buttonOpacity or 1),
		showBody = if type(incoming.showBody) == "boolean" then incoming.showBody else (current.showBody ~= false),
	}
	profile.settings = nextSettings
	markDirty(player)
end

-- returns true when the note is new for this player
function DataManager:AddNote(player: Player, noteId: string): boolean
	local profile = self:Get(player)
	if not profile or type(noteId) ~= "string" then
		return false
	end
	profile.notes = profile.notes or {}
	if profile.notes[noteId] then
		return false
	end
	profile.notes[noteId] = true
	profile.collections = profile.collections or {}
	profile.collections["note_" .. noteId] = true
	markDirty(player)
	self:AddStat(player, "notesFound", 1)
	Net.fireClient("ProfileUpdate", player, self:PublicProfile(player))
	return true
end

function DataManager:AddXP(player: Player, amount: number)
	local profile = self:Get(player)
	if profile and amount > 0 then
		profile.xp = (profile.xp or 0) + math.floor(amount)
		markDirty(player)
		Net.fireClient("ProfileUpdate", player, self:PublicProfile(player))
	end
end

function DataManager:SpendTokens(player: Player, amount: number): boolean
	local profile = self:Get(player)
	if not profile or amount < 0 or (profile.tokens or 0) < amount then
		return false
	end
	profile.tokens -= amount
	markDirty(player)
	return true
end

-- give tokens BACK (crate duplicate): not earned, so lifetime totalTokens
-- (titles / leaderboard) is not increased
function DataManager:RefundTokens(player: Player, amount: number)
	local profile = self:Get(player)
	if profile and amount > 0 then
		profile.tokens += math.floor(amount)
		markDirty(player)
	end
end

function DataManager:GrantItem(player: Player, itemId: string): boolean
	local profile = self:Get(player)
	if not profile or not ShopConfig.ById[itemId] then
		return false
	end
	profile.inventory = profile.inventory or {}
	if profile.inventory[itemId] then
		return false
	end
	profile.inventory[itemId] = true
	markDirty(player)
	return true
end

function DataManager:Owns(player: Player, itemId: string): boolean
	local profile = self:Get(player)
	if profile ~= nil and ShopConfig.Free[itemId] then
		return true -- starter items everybody owns
	end
	return profile ~= nil and profile.inventory ~= nil and profile.inventory[itemId] == true
end

function DataManager:Equip(player: Player, itemId: string): boolean
	local item = ShopConfig.ById[itemId]
	local profile = self:Get(player)
	if not item or not profile or not self:Owns(player, itemId) then
		return false
	end
	profile.equipped = profile.equipped or {}
	profile.equipped[item.kind] = itemId
	if item.kind == "Class" and item.classId then
		profile.class = item.classId
	end
	markDirty(player)
	return true
end

function DataManager:Equipped(player: Player, kind: string): string
	local profile = self:Get(player)
	local id = profile and profile.equipped and profile.equipped[kind]
	return if id and ShopConfig.ById[id] then id else ShopConfig.Defaults[kind]
end

function DataManager:HasRedeemed(player: Player, code: string): boolean
	local profile = self:Get(player)
	return profile ~= nil and profile.redeemed ~= nil and profile.redeemed[code] ~= nil
end

function DataManager:MarkRedeemed(player: Player, code: string)
	local profile = self:Get(player)
	if profile then
		profile.redeemed = profile.redeemed or {}
		profile.redeemed[code] = os.time()
		markDirty(player)
	end
end

function DataManager:SetClass(player: Player, classId: string)
	local profile = self:Get(player)
	if profile then
		profile.class = classId
		markDirty(player)
	end
end

function DataManager:HasNote(player: Player, noteId: string): boolean
	local profile = self:Get(player)
	return profile ~= nil and profile.notes ~= nil and profile.notes[noteId] == true
end

function DataManager:PublicProfile(player: Player): any
	local profile = self:Get(player)
	if not profile then
		return nil
	end
	return {
		tokens = profile.tokens,
		totalTokens = profile.totalTokens,
		title = (function()
			local badge = ShopConfig.ById[self:Equipped(player, "Badge")]
			return if badge and badge.id ~= "badge_none" then badge.name else self:TitleFor(profile.totalTokens)
		end)(),
		stats = table.clone(profile.stats),
		settings = table.clone(profile.settings),
		notes = table.clone(profile.notes or {}),
		xp = profile.xp or 0,
		level = ShopConfig.levelFor(profile.xp or 0),
		inventory = table.clone(profile.inventory or {}),
		equipped = table.clone(profile.equipped or {}),
		class = profile.class or "Universal",
		shapliki = profile.shapliki or 0,
		totalShapliki = profile.totalShapliki or 0,
		items = table.clone(profile.items or {}),
		history = table.clone(profile.history or {}),
		collections = table.clone(profile.collections or {}),
		achievements = table.clone(profile.achievements or {}),
		daily = if profile.daily then { day = profile.daily.day, progress = table.clone(profile.daily.progress or {}), claimed = table.clone(profile.daily.claimed or {}) } else nil,
		saving = self:IsPersistent(player),
		state = self:GetState(player),
		saveState = if sessions[player] then sessions[player].saveState else "Off",
	}
end

function DataManager:Start()
	Net.handle("GetProfile", function(player)
		-- wait briefly for the profile to load
		local waited = 0
		while not self:Get(player) and waited < 10 do
			waited += task.wait(0.25)
		end
		return self:PublicProfile(player)
	end)
	Net.handle("GetLeaderboard", function(_player)
		return self:GetLeaderboard()
	end)
	Net.on("SaveSettings", function(player, settings)
		self:SetSettings(player, settings)
	end)

	Players.PlayerRemoving:Connect(function(player)
		self:Save(player, true, true) -- save + release the session lock
		sessions[player] = nil
	end)

	task.spawn(function()
		while true do
			task.wait(GameConfig.AutosaveInterval)
			for player in sessions do
				task.spawn(function()
					self:Save(player, true) -- forced: also refreshes the session lock
				end)
			end
		end
	end)

	game:BindToClose(function()
		if RunService:IsStudio() and not storesAvailable then
			return
		end
		local pending = 0
		for player in sessions do
			pending += 1
			task.spawn(function()
				self:Save(player, true, true)
				pending -= 1
			end)
		end
		local started = os.clock()
		while pending > 0 and os.clock() - started < 25 do
			task.wait(0.2)
		end
	end)
end

return DataManager
