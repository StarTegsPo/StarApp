--!strict
-- WorldValidator: checks the generated store BEFORE any round may start.
-- A broken world (missing spawn points, no checkout, no clock...) would
-- otherwise produce unwinnable rounds. Returns (ok, problems).

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local ProductConfig = require(Shared.Config.ProductConfig)
local GameConfig = require(Shared.Config.GameConfig)

local WorldValidator = {}

function WorldValidator.validate(layout: any): (boolean, { string })
	local problems = {}
	local function need(condition: boolean, message: string)
		if not condition then
			table.insert(problems, message)
		end
	end
	need(layout ~= nil, "layout missing")
	if not layout then
		return false, problems
	end
	need(#layout.waypoints >= 60, "too few monster waypoints: " .. #layout.waypoints)
	need(#layout.playerSpawns >= GameConfig.MaxPlayersPerRoom, "not enough player spawns")
	need(#layout.cartSpawns >= GameConfig.MaxPlayersPerRoom + 1, "not enough cart spawns")
	need(#layout.monsterSpawns >= 1, "no monster spawn")
	need(#(layout.registers or {}) >= 1, "no checkout registers")
	need(layout.clockOut ~= nil and layout.clockOut.Parent ~= nil, "time clock missing")
	need(layout.breaker ~= nil and layout.breaker.Parent ~= nil, "breaker missing")
	need(#layout.hideSpots >= 5, "too few hiding spots")
	-- every department that can be on a list must have enough spawn points
	local spawnRoot = workspace:FindFirstChild("ProductSpawns")
	need(spawnRoot ~= nil, "ProductSpawns folder missing")
	if spawnRoot then
		for _, dept in ProductConfig.Departments do
			local anchor = spawnRoot:FindFirstChild(dept)
			local count = if anchor then #anchor:GetChildren() else 0
			need(count >= 12, string.format("department %s has only %d spawn points", dept, count))
		end
	end
	return #problems == 0, problems
end

return WorldValidator
