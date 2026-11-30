--!strict
-- Economy: how many SHAPLIKI a finished shift (day) pays. Pure: the server
-- (GameManager) calls it, tests check it. Shapliki are a separate currency
-- from tokens: tokens buy classes / cosmetics, shapliki buy shift tools.

local Economy = {}

Economy.Rules = {
	Completed = 30, -- the shift (day) was completed
	PerProduct = 2, -- products this player brought in
	SideTask = 15, -- each optional task the crew finished
	NoLivesLost = 10, -- the player lost no life this shift
	TeamAllAlive = 10, -- nobody of the crew ran out of lives
	Victory = 60, -- the whole run was won (last day)
	MaxPerShift = 400,
}

export type ShiftInput = {
	completed: boolean,
	products: number,
	sideTasks: number,
	livesLost: number,
	teamAllAlive: boolean,
	victory: boolean,
	conditionBonus: number, -- percent (ShiftConditions.rewardBonus)
	difficultyMultiplier: number, -- DifficultyConfig tokenMultiplier
}

-- returns total and the breakdown shown on the results screen
function Economy.shiftReward(input: ShiftInput): (number, { { any } })
	local R = Economy.Rules
	local lines: { { any } } = {}
	if not input.completed then
		return 0, lines
	end
	local base = 0
	local function add(label: string, amount: number)
		if amount > 0 then
			base += amount
			table.insert(lines, { label :: any, amount })
		end
	end
	add("Shift completed", R.Completed)
	add("Products", math.max(0, math.floor(input.products)) * R.PerProduct)
	add("Optional tasks", math.max(0, math.floor(input.sideTasks)) * R.SideTask)
	if input.livesLost <= 0 then
		add("No lives lost", R.NoLivesLost)
	end
	if input.teamAllAlive then
		add("Whole crew made it", R.TeamAllAlive)
	end
	if input.victory then
		add("Run won", R.Victory)
	end
	local multiplier = math.max(0, input.difficultyMultiplier) * (1 + math.max(0, input.conditionBonus) / 100)
	local total = math.clamp(math.floor(base * multiplier + 0.5), 0, R.MaxPerShift)
	if multiplier ~= 1 then
		table.insert(lines, { ("Difficulty & conditions x" .. string.format("%.2f", multiplier)) :: any, total - base })
	end
	return total, lines
end

-- a reward id is paid at most once per profile (rewardLog keeps the last N)
Economy.LogSize = 60
function Economy.alreadyPaid(log: { string }?, rewardId: string): boolean
	if type(log) ~= "table" then
		return false
	end
	return table.find(log, rewardId) ~= nil
end

function Economy.markPaid(log: { string }, rewardId: string)
	table.insert(log, rewardId)
	while #log > Economy.LogSize do
		table.remove(log, 1)
	end
end

return Economy
