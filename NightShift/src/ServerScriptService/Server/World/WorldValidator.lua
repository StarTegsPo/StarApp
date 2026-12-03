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
	if GameConfig.HidingEnabled then
		need(#layout.hideSpots >= 5, "too few hiding spots")
	end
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
	-- every game mode must fit its BIGGEST quota (hardest difficulty) in the
	-- areas it actually uses (Chapter 1 seals the warehouse)
	if spawnRoot then
		local MapLayout = require(Shared.Config.MapLayout)
		local DifficultyConfig = require(Shared.Config.DifficultyConfig)
		local maxMultiplier = 1
		for _, preset in DifficultyConfig.Presets do
			maxMultiplier = math.max(maxMultiplier, preset.quotaMultiplier)
		end
		for _, mode in GameConfig.Modes do
			local total = 0
			for _, anchor in spawnRoot:GetChildren() do
				for _, attachment in anchor:GetChildren() do
					if attachment:IsA("Attachment") then
						local zone = MapLayout.zoneAt(attachment.WorldPosition)
						if not (mode.sealWarehouse and zone and zone.id == "Warehouse") then
							total += 1
						end
					end
				end
			end
			for dayIndex, day in mode.days do
				local quota = math.floor(day.quota * maxMultiplier + 0.5)
				local needed = math.ceil(quota * (1 + GameConfig.ExtraProductRatio)) + GameConfig.DecoyProducts
				need(total >= needed * 1.5, string.format("mode %s day %d: %d usable spawn points for %d products", mode.id, dayIndex, total, needed))
			end
		end
	end
	return #problems == 0, problems
end

return WorldValidator
