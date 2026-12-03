--!strict
-- GameConfig: global tuning values for NIGHT SHIFT.
-- Everything gameplay-related that a designer may want to tweak lives here
-- (or in the sibling *Config modules), never hardcoded inside services.

local GameConfig = {}

GameConfig.Version = "9.0.0"
GameConfig.GameName = "NIGHT SHIFT"

----------------------------------------------------------------------
-- Places / matchmaking
----------------------------------------------------------------------
-- Multi-place mode: publish the same project to two places of one
-- experience, then fill in both IDs. The lobby place reserves a private
-- server of the game place for every room and teleports the members there.
-- Leave both at 0 (or run in Studio) to use single-place mode: the lobby
-- and the supermarket live in the same server and only one match runs at a time.
GameConfig.LobbyPlaceId = 0
GameConfig.GamePlaceId = 0
GameConfig.UseTeleport = true
-- With both ids at 0 a PUBLISHED game still runs one shift per crew: every room
-- is teleported into its own reserved server of THIS place, so crews never wait
-- for each other. Only in Studio (one local server) crews share the store:
-- a new crew drops into the running shift if there is room, otherwise queues.
GameConfig.ReserveSamePlace = true
GameConfig.AllowDropIn = true
-- reconnecting: a player who DISCONNECTED (not left) gets their place in the
-- running shift back (lives, stats, cart) if they return within this window
GameConfig.RejoinWindow = 120

GameConfig.MaxPlayersPerRoom = 6
GameConfig.MinPlayersToStart = 1
GameConfig.StartCountdown = 5 -- seconds of "Shift starts in..." countdown
GameConfig.RoomCodeLength = 4
GameConfig.WaitForTeleportedPlayers = 25 -- game place: how long to wait for room members

----------------------------------------------------------------------
-- Day progression
----------------------------------------------------------------------
-- quota: number of products the team has to load into carts
-- time: seconds before the night manager "frenzy" kicks in (monster becomes enraged)
-- brokenLights: fraction of store lights that are dead this day
-- events: how many random events may fire during the day
GameConfig.Days = {
	{ quota = 5, time = 540, brokenLights = 0.10, events = 1, closedPassages = 0 },
	{ quota = 8, time = 600, brokenLights = 0.18, events = 2, closedPassages = 0 },
	{ quota = 12, time = 660, brokenLights = 0.26, events = 3, closedPassages = 1 },
	{ quota = 16, time = 720, brokenLights = 0.34, events = 3, closedPassages = 2 },
	{ quota = 20, time = 780, brokenLights = 0.42, events = 4, closedPassages = 3 },
}

----------------------------------------------------------------------
-- Game modes
----------------------------------------------------------------------
-- Chapter1 is the main story mode: each shift is a sequence of phases
--   Preparation -> Shopping (lit, calm, no creature) -> Tension (cues) ->
--   Blackout / Hunt (the creature hunts by sound) -> Escape (team evacuation
--   at the entrance) -> Results.
-- The original 5-night mode is kept separately as "Endless".
-- (Quota values are the starting configuration; tune them against your
--  gameplay recordings of the reference.)
GameConfig.Modes = {
	Chapter1 = {
		id = "Chapter1",
		displayName = "CHAPTER 1 · THE NIGHT MARKET",
		description = "Three shifts. Shop while the lights are on. When they go out, it hunts.",
		phased = true,
		fixedQuota = true, -- 8 / 12 / 16 on every difficulty; difficulty changes the danger, not the list
		sealWarehouse = true, -- the big warehouse belongs to a later chapter
		randomOutages = false, -- the blackout is THE event of the shift
		days = {
			{ quota = 8, prep = 25, shopping = 150, tension = 45, time = 600, brokenLights = 0.08, events = 1, closedPassages = 0 },
			{ quota = 12, prep = 25, shopping = 170, tension = 50, time = 660, brokenLights = 0.15, events = 2, closedPassages = 1 },
			{ quota = 16, prep = 25, shopping = 190, tension = 55, time = 720, brokenLights = 0.22, events = 2, closedPassages = 2 },
		},
	},
	Endless = {
		id = "Endless",
		displayName = "ENDLESS NIGHT · 5 SHIFTS",
		description = "The original long mode: the creature is awake from the start.",
		phased = false,
		sealWarehouse = false,
		randomOutages = true,
		days = GameConfig.Days,
	},
}
GameConfig.ModeOrder = { "Chapter1", "Endless" }
GameConfig.DefaultMode = "Chapter1"
GameConfig.EvacuationSeconds = 5 -- everyone alive must stay in the exit zone this long
-- When the lights go out the crew gets a TASK: turn the power back on at the
-- main breaker (electrical room, staff wing). The creature keeps hunting.
-- Owner's decision (fix prompt for v9): the blackout is THE atmospheric event
-- of the shift, not a chore. false = the lights stay out until the shift ends
-- (emergency lighting after a few seconds); true = the old breaker task.
GameConfig.BlackoutIsTask = false
-- Optional side tasks (SideTaskService: inspect / repair / lost keys). They are
-- not part of the agreed core loop, so they are OFF. The service stays in the
-- project (saves / results read its counters), it just never spawns tasks.
GameConfig.SideTasksEnabled = false
GameConfig.PowerTaskReward = 25 -- Night Tokens for the one who throws the breaker
GameConfig.MonsterWholeShift = true -- the creature roams from the end of Preparation, not only after the blackout
GameConfig.HuntGraceSeconds = 6 -- blackout: seconds before the creature starts listening

function GameConfig.mode(id: string?): any
	return GameConfig.Modes[id or GameConfig.DefaultMode] or GameConfig.Modes[GameConfig.DefaultMode]
end

GameConfig.IntroSeconds = 6 -- title card before each day
GameConfig.ResultsSeconds = 12 -- results screen between days
GameConfig.EndingSeconds = 14 -- victory / defeat screen before returning to lobby
GameConfig.MonsterGraceSeconds = 12 -- monster ignores sounds at the start of a day
GameConfig.FrenzySpeedMultiplier = 1.15
GameConfig.FrenzyHearingMultiplier = 1.5

----------------------------------------------------------------------
-- Health
----------------------------------------------------------------------
GameConfig.StartingLives = 5
GameConfig.InvulnerableAfterHit = 5 -- seconds (covers the respawn at the entrance)
GameConfig.RespawnOnHit = true -- caught with lives left: back to the entrance, one life less
GameConfig.RespawnDelay = 1.6

----------------------------------------------------------------------
-- Products / carts
----------------------------------------------------------------------
GameConfig.CarryCapacity = 3 -- (legacy) items held without a cart when HandCarry is on
GameConfig.HandCarry = false -- no hand inventory: every product goes straight into your cart
GameConfig.PickupRange = 11
GameConfig.CartAutoLoadRange = 14 -- picked items go straight into a cart this close
GameConfig.CartLoadRange = 10
GameConfig.CartCapacity = 5 -- then roll it through the checkout by the exit
GameConfig.StarterCart = true -- every crew member starts the shift pushing a cart
GameConfig.ExtraProductRatio = 0 -- spare needed copies; 0 = exactly the list (8 products on day 1 = 8 outlined in the store)
GameConfig.DecoyProducts = 25 -- products that are NOT on the list (cannot be taken)
GameConfig.BatteriesPerDay = 5
GameConfig.ClockOutRange = 12
-- Decorative shelf stock (StockModels): 1 = real product widths (densest,
-- ~70-80k decor parts in the store). Raise to 1.3-1.6 if the store loads too
-- slowly on low-end devices: fewer, slightly wider items per facing.
GameConfig.ShelfStockScale = 1

----------------------------------------------------------------------
-- Movement (server-enforced WalkSpeeds)
----------------------------------------------------------------------
GameConfig.Movement = {
	Sneak = 7,
	Walk = 12,
	Run = 17,
	Sprint = 22,
	PushMultiplier = 0.95, -- the cart is always in your hands: it barely slows you down
	SprintAfter = 1.1, -- seconds of holding run before sprint kicks in
	StaminaMax = 100,
	SprintDrain = 16, -- per second
	RunDrain = 4,
	StaminaRegen = 11,
	ExhaustedThreshold = 20, -- must recover above this before running again
	JumpPower = 0, -- no jumping (owner decision): 0 also hides the mobile jump button
}

----------------------------------------------------------------------
-- Hiding (lockers / stalls / box forts)
----------------------------------------------------------------------
-- V12 decision: the special hiding-spot mechanic is REMOVED from the game.
-- false = no hide spots are built (box forts are not created, lockers and
-- toilet stalls stay as plain furniture), no "Hide" prompts, the creature
-- never checks lockers, hide upgrades / achievements are not offered.
-- Players escape by breaking the sound trail and using the store's layout.
-- (GameConfig.Hiding below is only read while HidingEnabled is true.)
GameConfig.HidingEnabled = false
GameConfig.Hiding = {
	MonsterNearRadius = 20, -- breathing matters when it is this close
	BreathMax = 100,
	HoldDrain = 17, -- % per second while holding your breath (~6 s)
	Regen = 14, -- % per second while breathing normally
	BreathNoise = 0.1, -- loudness of normal breathing when it is close
	GaspNoise = 0.38, -- running out of breath: a loud gasp
	StaleAfter = 55, -- after this long the air is stale: breathing gets audible anyway
	StaleNoise = 0.07,
	ReuseCooldown = 8, -- seconds before the same player can re-enter the same spot
}

----------------------------------------------------------------------
-- Flashlight
----------------------------------------------------------------------
-- Spicy chips: a rare snack on the shelves. Eating one = a burst of speed.
GameConfig.SpicyChips = {
	PerShift = 4,
	Duration = 20, -- seconds
	RunSpeedMultiplier = 1.22, -- run + sprint
	StaminaRegenMultiplier = 2.5,
	RefillStamina = true,
}

GameConfig.Flashlight = {
	DrainPerSecond = 0.85, -- % per second while on
	RechargePerSecond = 0.25, -- % per second while off
	BatteryPickupAmount = 55,
	ShelfBatteries = 10, -- extra batteries placed ON THE SHELVES each shift (x difficulty battery multiplier)
	Range = 55,
	Angle = 55,
	Brightness = 2.6,
}

----------------------------------------------------------------------
-- Rewards / progression (DataStore)
----------------------------------------------------------------------
GameConfig.Rewards = {
	PerProduct = 2,
	PerDay = 25,
	Victory = 150,
	NoDeathBonus = 40,
}

-- Titles unlocked by total tokens earned (shown in lobby)
GameConfig.Titles = {
	{ tokens = 0, title = "Trainee" },
	{ tokens = 150, title = "Stock Clerk" },
	{ tokens = 500, title = "Night Crew" },
	{ tokens = 1200, title = "Shift Lead" },
	{ tokens = 2500, title = "Night Manager" },
	{ tokens = 5000, title = "The One Who Stayed" },
}

GameConfig.DataStoreName = "NightShift_PlayerData_v1"
GameConfig.PromoStoreName = "NightShift_Promo_v1"
-- !! set to false before publishing: enables the TEST_* promo codes !!
GameConfig.EnableTestPromoCodes = false -- TEST_* codes also work automatically in Studio play-tests
-- UserIds allowed to use /promo admin commands (the place creator always is)
GameConfig.Admins = {} :: { number } -- admin UserIds (the safest way: ids never change)
-- admin panel by username: resolved to the UserId once when the server starts,
-- so somebody who later takes over a renamed username does NOT get access
GameConfig.AdminUsernames = { "Amir453567", "Lovely_CJGF" }
GameConfig.AdminMaxAmount = 1000000 -- largest single give / take
GameConfig.XP = { PerDay = 100, PerProduct = 5, Victory = 300 }
GameConfig.LeaderboardStoreName = "NightShift_BestDay_v1"
GameConfig.AutosaveInterval = 60 -- also refreshes the session lease (must be < 150 s)

----------------------------------------------------------------------
-- Remote rate limits (calls per second, burst)
----------------------------------------------------------------------
GameConfig.RateLimits = {
	Default = { rate = 8, burst = 12 },
	Lobby = { rate = 4, burst = 8 },
	SetMovement = { rate = 20, burst = 30 },
	HoldBreath = { rate = 10, burst = 20 },
	RedeemCode = { rate = 0.4, burst = 3 },
	ShopAction = { rate = 2, burst = 5 },
	AdminAction = { rate = 3, burst = 8 },
	Diagnostics = { rate = 1, burst = 3 },
	Rejoin = { rate = 0.2, burst = 2 },
	SelectClass = { rate = 1, burst = 4 },
	VoteUpgrade = { rate = 2, burst = 5 },
	SaveSettings = { rate = 0.5, burst = 3 },
	UseItem = { rate = 1, burst = 2 },
	TeamSignal = { rate = 0.5, burst = 2 },
	ItemShop = { rate = 2, burst = 4 },
}

return GameConfig
