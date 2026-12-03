--!strict
-- MonsterConfig: tuning for "The Stocker", the blind creature of NIGHT SHIFT.

local MonsterConfig = {}

MonsterConfig.Name = "The Stocker"

MonsterConfig.States = {
	Idle = "IDLE",
	Patrol = "PATROL",
	Listening = "LISTENING",
	Investigate = "INVESTIGATE",
	Searching = "SEARCHING",
	Chase = "CHASE",
	Attack = "ATTACK",
	Return = "RETURN",
	Recover = "RECOVER",
	LosingTarget = "LOSING_TARGET",
	Suspicious = "SUSPICIOUS", -- heard something faint: turns, creeps a few steps, listens
	Grab = "GRAB", -- holds a victim it just killed (death cinematic)
}

-- WalkSpeed per state on day 1. perDay is added for every day after the first.
MonsterConfig.Speed = {
	IDLE = { base = 0, perDay = 0 },
	RECOVER = { base = 0, perDay = 0 },
	LOSING_TARGET = { base = 12, perDay = 0.6 },
	SUSPICIOUS = { base = 7, perDay = 0.3 },
	GRAB = { base = 0, perDay = 0 },
	PATROL = { base = 13.5, perDay = 0.5 }, -- faster than a walking player (12)
	LISTENING = { base = 0, perDay = 0 },
	INVESTIGATE = { base = 15, perDay = 0.8 },
	RUSH = { base = 18, perDay = 0.5 }, -- running to a very loud sound (INVESTIGATE at a sprint)
	SEARCHING = { base = 10, perDay = 0.5 },
	-- player with the cart: walk 11.4 / run 16.2 / sprint 20.9 / chips 25.5
	-- the chase sits between RUN and SPRINT: walking or jogging away fails,
	-- a sprint (limited by stamina) opens a gap - then hide or break the trail
	CHASE = { base = 18, perDay = 0.5 },
	ATTACK = { base = 4, perDay = 0 },
	RETURN = { base = 14, perDay = 0.5 },
}

-- Gait shared by the server (footstep sounds) and MonsterAnimator (legs):
-- the leg cycle advances `stride` radians per stud walked, one footfall every
-- pi / stride studs - so every step sound lands on a planted foot.
MonsterConfig.Gait = {
	walkStride = 0.55, -- ~5.7 studs between footfalls
	chaseStride = 0.42, -- ~7.5 studs: long, loping strides
	limp = 0.35, -- 0..1: the right leg drags (uneven, lurching rhythm)
}
function MonsterConfig.stepDistance(chasing: boolean): number
	return math.pi / (if chasing then MonsterConfig.Gait.chaseStride else MonsterConfig.Gait.walkStride)
end

MonsterConfig.Hearing = {
	MaxRadius = 175, -- radius in studs for a loudness=1 sound at sensitivity 1
	SensitivityPerDay = 0.11,
	OcclusionMultiplier = 0.62, -- radius multiplier when a wall/shelf blocks the sound
	MinStrength = 0.015, -- ignore sounds weaker than this
	ListeningBonus = 1.6, -- hearing multiplier while standing still listening
	SearchingBonus = 1.25,
	ChaseFocusBonus = 1.45, -- while chasing, target's sounds are heard better
	PowerOutageBonus = 1.2, -- legacy key: darkness now lives in MonsterConfig.Darkness (single source)
	-- its own movement masks what it hears: move while it moves, freeze while it is still
	SelfNoise = { SUSPICIOUS = 1.25, LOSING_TARGET = 1.2, IDLE = 1.3, LISTENING = 1.0, PATROL = 1.0, SEARCHING = 1.0, INVESTIGATE = 0.92, RETURN = 0.95, CHASE = 0.85, ATTACK = 0.6, RECOVER = 1.1 },
	SuspiciousHideStrength = 0.04, -- hearing someone enter a hiding spot this loud marks it
	SuspicionMemory = 75, -- seconds a hiding spot stays suspicious
}

-- Zone "heat": the creature remembers WHICH AREAS were noisy (decays over time)
MonsterConfig.Heat = {
	HalfLife = 90, -- seconds
	PatrolBias = 0.4, -- chance to patrol toward the hottest remembered zone
	MinHeat = 0.15,
}

-- PERSONALITIES: one is picked per shift (RoundManager). Every value is a
-- multiplier on the base tuning (1 = unchanged). Controlled randomness: the
-- creature stays fair and readable, but no two shifts feel the same.
--   hearing      sensitivity          chaseThreshold  threat needed to hunt
--   listen       listening pauses     search          search duration
--   idle         chance to stop       tour            pull to unseen sectors
--   hideChecks   checks hiding spots  interestLoss    how fast threat fades
--   rush         loudness needed to RUN to a sound (higher = runs less)
--   wander       chance per patrol goal to pick a fully random point
MonsterConfig.Profiles = {
	-- neutral base tuning (before a shift picks a personality)
	Standard = { label = "standard", wander = 0 },
	Cautious = { label = "cautious", hearing = 1.0, chaseThreshold = 1.25, listen = 1.5, search = 1.2, idle = 1.6, tour = 0.9, hideChecks = 1.0, interestLoss = 1.2, rush = 1.25, wander = 0.05 },
	Attentive = { label = "attentive", hearing = 1.15, chaseThreshold = 1.0, listen = 1.2, search = 1.15, idle = 1.0, tour = 1.0, hideChecks = 1.4, interestLoss = 1.0, rush = 1.0, wander = 0.05 },
	Aggressive = { label = "aggressive", hearing = 1.0, chaseThreshold = 0.8, listen = 0.7, search = 1.3, idle = 0.6, tour = 1.0, hideChecks = 1.1, interestLoss = 0.7, rush = 0.85, wander = 0.05 },
	Explorer = { label = "explorer", hearing = 0.95, chaseThreshold = 1.05, listen = 0.9, search = 0.9, idle = 0.4, tour = 1.25, hideChecks = 0.9, interestLoss = 1.1, rush = 1.05, wander = 0.1 },
	Unpredictable = { label = "unpredictable", hearing = 1.05, chaseThreshold = 1.0, listen = 1.0, search = 1.0, idle = 1.2, tour = 0.75, hideChecks = 1.0, interestLoss = 1.0, rush = 1.0, wander = 0.35 },
}
MonsterConfig.ProfileOrder = { "Cautious", "Attentive", "Aggressive", "Explorer", "Unpredictable" }

-- Patrol "tour": the store is split into sectors; it always heads for a
-- sector it has not visited for a long time, so it covers the whole map
MonsterConfig.Patrol = {
	SectorSize = 130, -- studs
	OldestBias = 0.75, -- chance to pick the most neglected sector (else a random older one)
	MinDistance = 60,
}

-- Shift phases (RoundManager): while the store LIGHTS ARE ON (Shopping /
-- Tension) the creature roams and listens, but it is duller - only clearly
-- loud play (crashes, sprinting, drops) turns into a chase. After the
-- blackout (Hunt / Escape) it hunts at full strength.
MonsterConfig.Phase = {
	LitHearing = 0.75, -- hearing multiplier while the lights are on
	LitChaseThreshold = 1.3, -- threat needed to start a chase x this
	LitPatrolSpeed = 0.9, -- CALM PATROL: heavy, unhurried walk
	AggressivePatrolSpeed = 1.15, -- AGGRESSIVE PATROL (after the lights go): fast walk
}

-- V12 SECTORS: the store as a 25 x 25 stud grid (SectorGrid). Origin = the
-- outer walls (-500, -500), so cell borders line up with the building.
MonsterConfig.Sectors = {
	Size = 25,
	Origin = Vector2.new(-500, -500),
	Extent = Vector2.new(1000, 1000),
	StandHeight = 3, -- sample height above the floor
	BodyWidth = 4.2, -- the creature's body (walkability + connection checks)
	BodyHeight = 8,
	SampleOffsets = { Vector2.new(0, 0), Vector2.new(-0.3, -0.3), Vector2.new(0.3, -0.3), Vector2.new(-0.3, 0.3), Vector2.new(0.3, 0.3) },
	-- hearing (smooth, combined with the real distance in Hearing.strength):
	CloseBonus = 1.3, -- same sector / very close: up to x1.3, fading to x1 at CloseDistance
	CloseDistance = 40,
	WallStepFactor = 0.85, -- per sector of DETOUR (walking steps - straight steps): walls / shelves in between
	MinWallFactor = 0.45,
	MaxBfsSteps = 14, -- beyond this the real distance alone decides
}

-- V12 DETECTION: confirmed target -> ~0.7 s "it noticed you" beat before the
-- chase (head snaps, scream, it almost stops). Never damage in this window.
MonsterConfig.Detection = { Duration = 0.7, SpeedDuring = 2 }

-- V12 FAR / NEAR knowledge: when it is far from every player it may drift
-- toward the inhabited part of the store (never exact, never teleporting);
-- close to players this is OFF and only real sounds count.
MonsterConfig.Senses = {
	FarModeStart = 140, -- studs to the nearest player: below this = near mode (no hints)
	FarModeFull = 280, -- at this distance the drift chance is at its maximum
	FarModeMaxChance = 0.75, -- chance per patrol goal to head toward the players' area
	FarModeOffsetSectors = { 1, 3 }, -- aim 1-3 sectors AWAY from the player's sector
	FarModeHysteresis = 35, -- far mode turns ON beyond Start + this, OFF below Start (no flicker at the border)
}

-- V12 DARKNESS: real blackout (EventManager power off). Applied ONCE, here.
MonsterConfig.Darkness = {
	RunSpeed = 1.3, -- running states (chase, rush to a loud sound) +30%
	Hearing = 1.2, -- final sensitivity +20%
}

-- V12 SEARCH / LOST TARGET
MonsterConfig.Search = {
	PerPoint = 1.2, -- seconds of search per place to check (clamped to Timing.SearchDuration)
	MinPoints = 3,
	MaxPoints = 6,
	NeighborSteps = 2, -- check aisle exits up to this many sectors away
}
MonsterConfig.LostTarget = {
	PlayerSpeed = 15, -- studs/s a fleeing player can cover (sector reach estimate)
	MaxSteps = 4,
	Candidates = 4, -- likely next sectors to check
}

-- V12 NAVIGATION: straight run when a body-sized volume fits, else pathfinding
MonsterConfig.Navigation = {
	DirectMaxDistance = 70,
	DirectCheckInterval = 0.35,
	BodyHalfSize = Vector3.new(2.1, 3.5, 2.1), -- Blockcast box (half extents) at chest height
}

-- minimum seconds between two plays of the same creature sound (state
-- changes can come quickly - a scream must not stack on itself)
MonsterConfig.SoundCooldown = { MonsterScreech = 6, MonsterGrowl = 3, MonsterClick = 0.7, MonsterSniff = 2, MonsterAttack = 1 }

----------------------------------------------------------------------
-- AI PHASE 1 (options 1B-6B): memory, combinations, prediction, character,
-- ambiguous sounds, losing a player. One AI (MonsterAI) - these are its knobs.
----------------------------------------------------------------------
MonsterConfig.Debug = false -- true: state changes / decisions are printed to Output ([MonsterAI] ...)

-- 1B sector memory (Shared/Util/SectorMemory): bounded, fading activity per sector
MonsterConfig.Memory = {
	HalfLife = 55, -- seconds for a sector's activity to halve (exponential, frame-rate independent)
	MergeWindow = 2.5, -- seconds: repeats of one kind in one sector = one episode
	MaxSectors = 160, -- memory size (weakest entries are dropped)
	CheckPenalty = 0.6, -- interest removed after a fruitless search of the sector...
	PenaltyHalfLife = 45, -- ...fading again over time (a NEW sound cancels it at once)
	VisualWeight = 1.2, -- a confirmed sighting counts this much activity
	KindWeights = { Movement = 0.55, Body = 0.8, Cart = 1.0, Interact = 0.7, Door = 0.7, Hazard = 0.8, Event = 0.4, Drop = 0.8 },
	Fresh = 8, -- evidence age bands (seconds): fresh / recent / stale / expired
	Recent = 30,
	Stale = 90,
	PatrolSearchSteps = 12, -- memory-driven patrol only picks sectors this close by walking
	RevisitAfter = 20, -- seconds before a just-visited sector may be chosen again by memory
}

-- 2B combinations (Shared/Util/NoiseCombo): one player's actions in a short
-- window strengthen each other - bounded, never several separate decisions
MonsterConfig.Combo = {
	Window = 4, -- seconds
	PerExtraKind = 0.15, -- +15% per different kind of action (steps + cart + crash...)
	PerRepeat = 0.03, -- +3% per repeat (continuous steps repeat every ~0.35 s)
	MaxRepeat = 10,
	MaxFactor = 1.6,
	MaxEntries = 24,
}

-- VISION (perception): legal sightings only - distance, field of view, and a
-- clear line from its chest (shelves and walls block it; it does not look
-- over the gondolas from its head). Sound remains its main sense.
MonsterConfig.Vision = {
	Range = 55, -- studs, store lit
	DarkRange = 22, -- studs in a blackout...
	FlashlightRange = 70, -- ...unless the player's flashlight is on
	FieldOfView = 130, -- degrees (whole cone)
	CheckInterval = 0.2, -- seconds between vision passes
	ConfirmTime = 0.25, -- must stay visible this long to count (no one-frame glimpses)
	EyeHeight = 3, -- above the root: chest sensors
	SightingMemory = 2.0, -- seconds of sightings used to estimate direction / speed
}

-- 4B one AI, dynamic character: PRESSURE 0..1 from the real shift progress
-- (MatchState TimeLeft / DayTime), the lights (blackout) and recent events.
-- Calm < CalmBelow < alert < AggressiveAbove < aggressive. Every pair below is
-- { at pressure 0, at pressure 1 }, blended smoothly.
MonsterConfig.Pressure = {
	Base = 0.1,
	ProgressWeight = 0.5,
	DarkBonus = 0.25, -- after the blackout
	EventHalfLife = 60, -- recent sightings / chases / very loud sounds raise it, fading
	SightingBoost = 0.25,
	LoudSoundBoost = 0.08,
	Smoothing = 0.15, -- per second toward the target (no jumps)
	CalmBelow = 0.35,
	AggressiveAbove = 0.6,
	Hearing = { 0.8, 1.1 },
	ChaseThreshold = { 1.3, 0.9 },
	PatrolSpeed = { 0.9, 1.15 },
	ListenPause = { 1.2, 0.7 },
	MemoryPatrolBias = { 0.3, 0.6 }, -- chance a patrol goal comes from sector memory
}

-- 6B losing a player: how far the search reaches (grows with time since seen)
MonsterConfig.Lost = {
	MaxSpeedEstimate = 22, -- studs/s cap for a speed estimated from sightings
	MinSteps = 1,
	MaxSteps = 4,
}

MonsterConfig.Behaviour = {
	IdleChance = 0.08, -- chance to stop at a patrol point (it keeps moving)
	IdleDuration = { 1.5, 3 },
	RecoverDuration = 1.3, -- after an attack (shakes its head, catches its breath)
	AmbushChance = 0.35, -- after losing a chase: stay still and listen instead of wandering
	AmbushDuration = { 6, 9 },
	TrailLead = 22, -- how far it guesses ahead along the last heard direction
	LosingDuration = { 1.6, 2.6 }, -- slows down, sweeps the head, walks to its guess
	-- watchdog: a state lasting longer than this is a bug / dead end -> RETURN
	MaxStateTime = { SUSPICIOUS = 10, LISTENING = 16, INVESTIGATE = 30, SEARCHING = 32, CHASE = 45, ATTACK = 4, RECOVER = 4, RETURN = 40, LOSING_TARGET = 6, IDLE = 12, GRAB = 5 },
}

MonsterConfig.Awareness = {
	InvestigateThreshold = 0.07, -- strength that makes it turn toward a sound
	SuspiciousMax = 0.11, -- weaker than this (but heard): SUSPICIOUS instead of a full investigation
	LocalizationError = 0.12, -- it guesses WHERE a sound came from: error = distance x this (x1.6 through walls)
	ChaseLocalizationError = 0.05,
	RoomTransfer = 0.72, -- a sound from another room / area reaches it weaker
	ChaseThreshold = 0.95, -- accumulated threat from one player to start a chase
	ChaseThresholdPerDay = -0.07,
	InstantChaseStrength = 0.55, -- a single sound this strong starts a chase immediately
	RushStrength = 0.22, -- a sound at least this strong: no listening pause, it RUNS there
	ThreatDecay = 0.18, -- per second
	ThreatGain = 1.35,
}

-- How the creature classifies what it hears (SoundMemory). likelihood =
-- how likely a PERSON made it (person-like sounds keep its full interest);
-- habituate = repetitive / mechanical noises it gets used to when they repeat
-- in the same area (a noise bomb thrown twice in a row works much less).
MonsterConfig.SoundKinds = {
	Movement = { class = "player", likelihood = 1, habituate = false }, -- steps
	Body = { class = "player", likelihood = 1, habituate = false }, -- jump, land, scream
	Interact = { class = "player", likelihood = 0.9, habituate = false }, -- breaker, repair
	Hide = { class = "quiet", likelihood = 0.9, habituate = false }, -- locker door
	Cart = { class = "mechanical", likelihood = 0.95, habituate = false }, -- crash: someone is pushing it
	Drop = { class = "sharp", likelihood = 0.8, habituate = false },
	Door = { class = "sharp", likelihood = 0.7, habituate = true },
	Hazard = { class = "sharp", likelihood = 0.6, habituate = true }, -- glass, cans
	Event = { class = "loud", likelihood = 0.35, habituate = true }, -- alarm, storage bangs
	Mechanical = { class = "repetitive", likelihood = 0.25, habituate = true }, -- broken freezer
	Decoy = { class = "repetitive", likelihood = 0.55, habituate = true }, -- noise bomb
}

MonsterConfig.Timing = {
	ListenDuration = { 0.6, 1.4 },
	IdleListenEvery = { 25, 45 }, -- random listening pauses during patrol
	IdleListenDuration = { 1.5, 3 },
	SearchDuration = { 5, 9 }, -- V12: short, focused sector checks (scaled by the number of places to check)
	SearchPointCount = { 3, 5 },
	SearchRadius = 26,
	ChaseLoseTargetAfter = 5.5, -- seconds without hearing the target
	AttackWindup = 0.6, -- a last chance to dodge
	AttackRecover = 1.1,
	RetreatAfterAttack = 4,
	PathRecomputeChase = 0.6,
	PathRecomputeDefault = 2.5,
	StuckTime = 1.8,
	MemoryDuration = 240,
	MemorySize = 10,
	ThinkRate = 0.1,
}

MonsterConfig.Attack = {
	Range = 5,
	PatrolBumpRange = 3.6,
	HitRange = 7.5,
	Knockback = 45,
}

MonsterConfig.HideSpotCheckChance = 0.35 -- per hide spot near a search center
MonsterConfig.HideSpotCheckChancePerDay = 0.08
MonsterConfig.HideSpotCheckRadius = 20

MonsterConfig.Path = {
	AgentRadius = 2.5, -- AI phase 1: the body + folded wings are ~5 studs wide (not just the root part)
	AgentHeight = 9,
	AgentCanJump = false,
	WaypointSpacing = 5,
}

-- Readable warning signals: every state has ONE consistent cue so players can
-- learn the creature. threat: 0 calm .. 3 lethal (replicated as the "Threat"
-- attribute); sound: played once on entering the state (nil = none);
-- glow: brightness + colour of the mouth light, blended on the client.
MonsterConfig.Signals = {
	IDLE = { threat = 0, glow = 0.35, color = Color3.fromRGB(200, 60, 50) },
	PATROL = { threat = 0, glow = 0.5, color = Color3.fromRGB(220, 60, 50) },
	RETURN = { threat = 0, glow = 0.45, color = Color3.fromRGB(210, 60, 50) },
	LISTENING = { threat = 1, sound = "MonsterClick", glow = 0.9, color = Color3.fromRGB(255, 150, 70) },
	INVESTIGATE = { threat = 2, sound = "MonsterGrowl", glow = 1.1, color = Color3.fromRGB(255, 110, 50) },
	SEARCHING = { threat = 2, sound = "MonsterSniff", glow = 1, color = Color3.fromRGB(255, 120, 60) },
	LOSING_TARGET = { threat = 2, sound = "MonsterClick", glow = 1, color = Color3.fromRGB(255, 120, 60) },
	SUSPICIOUS = { threat = 1, sound = "MonsterSniff", glow = 0.8, color = Color3.fromRGB(255, 160, 80) },
	CHASE = { threat = 3, sound = "MonsterScreech", glow = 1.8, color = Color3.fromRGB(255, 40, 35) },
	ATTACK = { threat = 3, glow = 2.2, color = Color3.fromRGB(255, 30, 30) }, -- attack sound plays at windup start
	GRAB = { threat = 3, glow = 2.2, color = Color3.fromRGB(255, 30, 30) },
	RECOVER = { threat = 1, glow = 0.6, color = Color3.fromRGB(220, 70, 50) },
}

-- Optional custom animation IDs (Roblox animation assets you own).
-- When empty, the procedural client-side animator is used.
MonsterConfig.Animations = {
	-- one slot per behaviour; fill with "rbxassetid://<id>" of animations you
	-- OWN (R15-like rig of The Stocker). Empty = the procedural animator.
	Walk = "", -- calm patrol
	FastWalk = "", -- investigate / return
	Run = "", -- chase / rush
	Turn = "",
	Stop = "",
	Listen = "",
	Search = "",
	Suspicious = "",
	Detect = "", -- the moment it locks onto a target (scream)
	Attack = "",
	Recover = "",
}
-- which slot each AI state plays
MonsterConfig.AnimationForState = {
	IDLE = "Stop", PATROL = "Walk", RETURN = "FastWalk", LISTENING = "Listen", SUSPICIOUS = "Suspicious",
	INVESTIGATE = "FastWalk", SEARCHING = "Search", LOSING_TARGET = "Search", CHASE = "Run",
	ATTACK = "Attack", GRAB = "Attack", RECOVER = "Recover",
}

function MonsterConfig.speedFor(state: string, day: number, multiplier: number): number
	local entry = MonsterConfig.Speed[state]
	if not entry then
		return 8
	end
	return (entry.base + entry.perDay * math.max(day - 1, 0)) * multiplier
end

return MonsterConfig
