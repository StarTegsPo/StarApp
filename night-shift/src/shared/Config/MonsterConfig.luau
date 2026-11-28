--!strict
-- MonsterConfig: tuning for "The Stocker", the blind creature of NIGHT SHIFT.

local MonsterConfig = {}

MonsterConfig.Name = "The Stocker"

MonsterConfig.States = {
	Patrol = "PATROL",
	Listening = "LISTENING",
	Investigate = "INVESTIGATE",
	Searching = "SEARCHING",
	Chase = "CHASE",
	Attack = "ATTACK",
	Return = "RETURN",
}

-- WalkSpeed per state on day 1. perDay is added for every day after the first.
MonsterConfig.Speed = {
	PATROL = { base = 8, perDay = 0.6 },
	LISTENING = { base = 0, perDay = 0 },
	INVESTIGATE = { base = 13, perDay = 0.9 },
	SEARCHING = { base = 7, perDay = 0.5 },
	CHASE = { base = 18.5, perDay = 1.1 }, -- day1 18.5 < player sprint 22 ; day5 22.9
	ATTACK = { base = 4, perDay = 0 },
	RETURN = { base = 10, perDay = 0.6 },
}

MonsterConfig.Hearing = {
	MaxRadius = 175, -- radius in studs for a loudness=1 sound at sensitivity 1
	SensitivityPerDay = 0.11,
	OcclusionMultiplier = 0.62, -- radius multiplier when a wall/shelf blocks the sound
	MinStrength = 0.015, -- ignore sounds weaker than this
	ListeningBonus = 1.6, -- hearing multiplier while standing still listening
	SearchingBonus = 1.25,
	ChaseFocusBonus = 1.45, -- while chasing, target's sounds are heard better
	PowerOutageBonus = 1.2,
}

MonsterConfig.Awareness = {
	InvestigateThreshold = 0.07, -- strength that makes it turn toward a sound
	ChaseThreshold = 0.95, -- accumulated threat from one player to start a chase
	ChaseThresholdPerDay = -0.07,
	InstantChaseStrength = 0.55, -- a single sound this strong starts a chase immediately
	ThreatDecay = 0.18, -- per second
	ThreatGain = 1.35,
}

MonsterConfig.Timing = {
	ListenDuration = { 1.0, 2.2 },
	IdleListenEvery = { 14, 28 }, -- random listening pauses during patrol
	IdleListenDuration = { 2.5, 4.5 },
	SearchDuration = { 11, 17 },
	SearchPointCount = { 3, 5 },
	SearchRadius = 26,
	ChaseLoseTargetAfter = 5.5, -- seconds without hearing the target
	AttackWindup = 0.5,
	AttackRecover = 1.1,
	RetreatAfterAttack = 4,
	PathRecomputeChase = 0.6,
	PathRecomputeDefault = 2.5,
	StuckTime = 1.8,
	MemoryDuration = 240,
	MemorySize = 8,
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
	AgentRadius = 2.2,
	AgentHeight = 9,
	AgentCanJump = false,
	WaypointSpacing = 5,
}

-- Optional custom animation IDs (Roblox animation assets you own).
-- When empty, the procedural client-side animator is used.
MonsterConfig.Animations = {
	Walk = "",
	Run = "",
	Attack = "",
	Listen = "",
}

function MonsterConfig.speedFor(state: string, day: number, multiplier: number): number
	local entry = MonsterConfig.Speed[state]
	if not entry then
		return 8
	end
	return (entry.base + entry.perDay * math.max(day - 1, 0)) * multiplier
end

return MonsterConfig
