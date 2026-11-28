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
}

local DifficultyConfig = {}

DifficultyConfig.Order = { "Easy", "Normal", "Nightmare" }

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
	},
} :: { [string]: Difficulty }

function DifficultyConfig.get(id: string?): Difficulty
	return DifficultyConfig.Presets[id or "Normal"] or DifficultyConfig.Presets.Normal
end

function DifficultyConfig.isValid(id: any): boolean
	return type(id) == "string" and DifficultyConfig.Presets[id] ~= nil
end

return DifficultyConfig
