--!strict
-- NoiseCombo (AI phase 1, option 2B): judges COMBINATIONS of a player's
-- actions in a short sliding window instead of single sounds. Running steps +
-- a rolling cart + a shelf crash within a few seconds read as much more
-- conspicuous than any one of them alone - but bounded, and a series never
-- becomes several separate "attack now" commands (the AI still makes ONE
-- decision per perceived sound; this only scales its strength).
--
-- Pure (no Instances). One small ring per source, pruned on every call.

local NoiseCombo = {}
NoiseCombo.__index = NoiseCombo

export type Config = {
	Window: number, -- seconds an action stays in the series
	PerExtraKind: number, -- bonus per DIFFERENT kind of action in the window
	PerRepeat: number, -- bonus per repeated action (diminishing via MaxRepeat)
	MaxRepeat: number,
	MaxFactor: number, -- hard cap of the multiplier
	MaxEntries: number,
}

export type Combo = typeof(setmetatable({} :: { cfg: Config, series: { [any]: { { t: number, kind: string } } } }, NoiseCombo))

function NoiseCombo.new(cfg: Config): Combo
	return setmetatable({ cfg = cfg, series = {} }, NoiseCombo)
end

-- add an action and return the multiplier for THIS sound (>= 1)
function NoiseCombo.push(self: Combo, source: any, kind: string, t: number): number
	if source == nil then
		return 1
	end
	local list = self.series[source]
	if not list then
		list = {}
		self.series[source] = list
	end
	-- drop what left the window
	local i = 1
	while i <= #list do
		if t - list[i].t > self.cfg.Window then
			table.remove(list, i)
		else
			i += 1
		end
	end
	table.insert(list, { t = t, kind = kind })
	while #list > self.cfg.MaxEntries do
		table.remove(list, 1)
	end
	local kinds: { [string]: boolean } = {}
	local distinct = 0
	for _, e in list do
		if not kinds[e.kind] then
			kinds[e.kind] = true
			distinct += 1
		end
	end
	local repeats = math.min(#list - 1, self.cfg.MaxRepeat)
	local factor = 1 + self.cfg.PerExtraKind * (distinct - 1) + self.cfg.PerRepeat * repeats
	return math.min(factor, self.cfg.MaxFactor)
end

function NoiseCombo.forget(self: Combo, source: any)
	self.series[source] = nil
end

function NoiseCombo.clear(self: Combo)
	self.series = {}
end

return NoiseCombo
