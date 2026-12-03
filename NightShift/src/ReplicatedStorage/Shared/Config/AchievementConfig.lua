--!strict
-- AchievementConfig: long-term goals. Pure data + pure checks (unit-tested);
-- the server (AchievementService) owns progress and pays rewards ONCE.
--   achievements  permanent, based on lifetime stats
--   daily tasks   3 per UTC day, the same for everybody (seeded by the date),
--                 progress counted from stat increases made that day

local AchievementConfig = {}

export type Achievement = { id: string, name: string, description: string, stat: string, goal: number, reward: number, secret: boolean? }
export type Task = { id: string, name: string, stat: string, goal: number, reward: number }

AchievementConfig.Achievements = {
	{ id = "FirstShift", name = "CLOCKED IN", description = "Play your first shift.", stat = "gamesPlayed", goal = 1, reward = 50 },
	{ id = "Regular", name = "REGULAR", description = "Play 25 shifts.", stat = "gamesPlayed", goal = 25, reward = 250 },
	{ id = "Survivor", name = "SURVIVOR", description = "Survive 10 shifts.", stat = "daysSurvived", goal = 10, reward = 200 },
	{ id = "Veteran", name = "NIGHT VETERAN", description = "Survive 50 shifts.", stat = "daysSurvived", goal = 50, reward = 600 },
	{ id = "Stocker", name = "STOCK BOY", description = "Collect 100 products.", stat = "productsCollected", goal = 100, reward = 200 },
	{ id = "Hoarder", name = "INVENTORY MANAGER", description = "Collect 500 products.", stat = "productsCollected", goal = 500, reward = 700 },
	{ id = "Champion", name = "THE NIGHT IS OVER", description = "Win a whole chapter.", stat = "wins", goal = 1, reward = 400 },
	{ id = "Electrician", name = "LIGHTS ON", description = "Restore the power 5 times.", stat = "powerRestored", goal = 5, reward = 150 },
	{ id = "Ghost", name = "GHOST", description = "Hide 25 times.", stat = "hides", goal = 25, reward = 150 },
	{ id = "SpicyLover", name = "TOO HOT", description = "Eat 10 bags of spicy chips.", stat = "chipsEaten", goal = 10, reward = 120 },
	{ id = "Archivist", name = "ARCHIVIST", description = "Find all 12 notes.", stat = "notesFound", goal = 12, reward = 500 },
	{ id = "Unlucky", name = "IT'S NOT PERSONAL", description = "Get caught 20 times.", stat = "livesLost", goal = 20, reward = 100, secret = true },
	{ id = "HelpingHand", name = "ABOVE AND BEYOND", description = "Finish 10 optional tasks.", stat = "sideTasks", goal = 10, reward = 200 },
	{ id = "HardConditions", name = "OVERTIME", description = "Survive 5 shifts with conditions.", stat = "conditionShifts", goal = 5, reward = 250 },
	{ id = "Distraction", name = "LOOK OVER THERE", description = "Use 5 noise bombs.", stat = "noiseBombs", goal = 5, reward = 120 },
} :: { Achievement }

AchievementConfig.TaskPool = {
	{ id = "Scan10", name = "Collect 10 products", stat = "productsCollected", goal = 10, reward = 60 },
	{ id = "Scan25", name = "Collect 25 products", stat = "productsCollected", goal = 25, reward = 120 },
	{ id = "Survive1", name = "Survive a shift", stat = "daysSurvived", goal = 1, reward = 60 },
	{ id = "Survive3", name = "Survive 3 shifts", stat = "daysSurvived", goal = 3, reward = 150 },
	{ id = "Power1", name = "Turn the power back on", stat = "powerRestored", goal = 1, reward = 70 },
	{ id = "Hide3", name = "Hide from it 3 times", stat = "hides", goal = 3, reward = 50 },
	{ id = "Chips1", name = "Eat spicy chips", stat = "chipsEaten", goal = 1, reward = 40 },
	{ id = "Play2", name = "Play 2 shifts", stat = "gamesPlayed", goal = 2, reward = 50 },
	{ id = "Side1", name = "Finish an optional task", stat = "sideTasks", goal = 1, reward = 60 },
} :: { Task }

-- Goals for mechanics that are switched off in this build would be
-- impossible: hiding spots (GameConfig.HidingEnabled) and optional side tasks
-- (GameConfig.SideTasksEnabled). They are not offered while those are off;
-- already-earned achievements stay in profiles untouched.
do
	local GameConfig = require(script.Parent.GameConfig)
	local disabledStats: { [string]: boolean } = {}
	if not GameConfig.HidingEnabled then
		disabledStats.hides = true
	end
	if GameConfig.SideTasksEnabled ~= true then
		disabledStats.sideTasks = true
	end
	for _, list in { AchievementConfig.Achievements, AchievementConfig.TaskPool } do
		for i = #list, 1, -1 do
			if disabledStats[(list[i] :: any).stat] then
				table.remove(list, i)
			end
		end
	end
end

AchievementConfig.DailyCount = 3

-- "20261130" for a unix time (UTC)
function AchievementConfig.dayKey(unixTime: number): string
	return os.date("!%Y%m%d", unixTime) :: string
end

-- the same 3 tasks for everybody on a day, all with different stats
function AchievementConfig.tasksFor(dayKey: string): { Task }
	local seed = tonumber(dayKey) or 0
	local rng = Random.new(seed)
	local pool = table.clone(AchievementConfig.TaskPool)
	local picked: { Task } = {}
	local usedStats: { [string]: boolean } = {}
	while #picked < AchievementConfig.DailyCount and #pool > 0 do
		local task = table.remove(pool, rng:NextInteger(1, #pool)) :: Task
		if not usedStats[task.stat] then
			usedStats[task.stat] = true
			table.insert(picked, task)
		end
	end
	return picked
end

-- newly completed achievement ids for the given stats (not yet in `done`)
function AchievementConfig.newlyCompleted(stats: { [string]: number }, done: { [string]: boolean }): { Achievement }
	local out = {}
	for _, a in AchievementConfig.Achievements do
		if not done[a.id] and (stats[a.stat] or 0) >= a.goal then
			table.insert(out, a)
		end
	end
	return out
end

return AchievementConfig
