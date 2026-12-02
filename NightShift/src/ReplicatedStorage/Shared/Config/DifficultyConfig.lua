--!strict
-- Difficulty presets selectable by the room host.

export type Difficulty = {
	id: string,
	displayName: string,
	description: string,
	quotaMultiplier: number,
	monsterSpeedMultiplier: number,
	hearingMultiplier: number,
	lives: number,
	livesRestoredPerDay: number,
	reviveLives: number, -- lives a dead player comes back with on the next day (0 = no revive)
	timeMultiplier: number,
	tokenMultiplier: number,
	eventGapMultiplier: number, -- < 1 = events more often
	batteryMultiplier: number, -- batteries placed per day
	hideSpotFraction: number, -- share of hiding spots that are usable ("safe zones")
	aggression: number, -- chase threshold / search persistence / hide checks
	extraBrokenLights: number, -- added to each day's broken light fraction
	calmMultiplier: number, -- Chapter 1: length of Preparation / Shopping / Tension
	huntGraceSeconds: number, -- Chapter 1: seconds between the blackout and the creature hunting
	-- NIGHTMARE ONLY: the advanced director. Smarter, never unfair: it still
	-- only knows what it heard (no wall-hacks, no teleports).
	advanced: {
		searchDuration: number, -- longer searches
		searchRadius: number, -- wider search rings
		memoryDuration: number, -- remembers longer
		wander: number, -- added chance of an unpredictable patrol route
		habituation: number, -- learns decoys faster (lower = faster)
		incidentEveryDay: boolean, -- a shift incident every day
	}?,
}

local DifficultyConfig = {}

DifficultyConfig.Order = { "Easy", "Normal", "Hard", "Nightmare" }

DifficultyConfig.Presets = {
	Easy = {
		id = "Easy",
		displayName = "EASY",
		description = "Fewer products, a slower monster that is hard of hearing.",
		quotaMultiplier = 0.8,
		monsterSpeedMultiplier = 0.85,
		hearingMultiplier = 0.8,
		lives = 5,
		livesRestoredPerDay = 2,
		reviveLives = 3,
		timeMultiplier = 1.25,
		tokenMultiplier = 0.75,
		eventGapMultiplier = 1.3,
		batteryMultiplier = 1.4,
		hideSpotFraction = 1,
		aggression = 0.85,
		extraBrokenLights = -0.05,
		calmMultiplier = 1.25,
		huntGraceSeconds = 9,
	},
	Normal = {
		id = "Normal",
		displayName = "NORMAL",
		description = "The intended NIGHT SHIFT experience.",
		quotaMultiplier = 1,
		monsterSpeedMultiplier = 1,
		hearingMultiplier = 1,
		lives = 5,
		livesRestoredPerDay = 1,
		reviveLives = 2,
		timeMultiplier = 1,
		tokenMultiplier = 1,
		eventGapMultiplier = 1,
		batteryMultiplier = 1,
		hideSpotFraction = 0.9,
		aggression = 1,
		extraBrokenLights = 0,
		calmMultiplier = 1,
		huntGraceSeconds = 6,
	},
	Hard = {
		id = "Hard",
		displayName = "HARD",
		description = "Tighter time, fewer batteries and hiding spots, a more persistent hunter.",
		quotaMultiplier = 1.15,
		monsterSpeedMultiplier = 1.07,
		hearingMultiplier = 1.15,
		lives = 5,
		livesRestoredPerDay = 1,
		reviveLives = 1,
		timeMultiplier = 0.92,
		tokenMultiplier = 1.35,
		eventGapMultiplier = 0.85,
		batteryMultiplier = 0.8,
		hideSpotFraction = 0.75,
		aggression = 1.15,
		extraBrokenLights = 0.06,
		calmMultiplier = 0.85,
		huntGraceSeconds = 4,
	},
	Nightmare = {
		id = "Nightmare",
		displayName = "NIGHTMARE",
		description = "More products, a faster monster with razor-sharp hearing. No healing.",
		quotaMultiplier = 1.25,
		monsterSpeedMultiplier = 1.15,
		hearingMultiplier = 1.35,
		lives = 5,
		livesRestoredPerDay = 0,
		reviveLives = 1,
		timeMultiplier = 0.85,
		tokenMultiplier = 1.75,
		eventGapMultiplier = 0.7,
		batteryMultiplier = 0.6,
		hideSpotFraction = 0.55,
		aggression = 1.3,
		extraBrokenLights = 0.12,
		calmMultiplier = 0.7,
		huntGraceSeconds = 2,
		advanced = {
			searchDuration = 1.35,
			searchRadius = 1.25,
			memoryDuration = 1.5,
			wander = 0.12,
			habituation = 0.55,
			incidentEveryDay = true,
		},
	},
} :: { [string]: Difficulty }

function DifficultyConfig.get(id: string?): Difficulty
	return DifficultyConfig.Presets[id or "Normal"] or DifficultyConfig.Presets.Normal
end

function DifficultyConfig.isValid(id: any): boolean
	return type(id) == "string" and DifficultyConfig.Presets[id] ~= nil
end

return DifficultyConfig
