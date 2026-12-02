--!strict
-- Hearing: pure math for the blind monster's sense of hearing.
-- Unit-tested in tests/Hearing.spec.luau
--
--   radius   = loudness * maxRadius * sensitivity * (occluded and occlusionMul or 1)
--   strength = loudness * (1 - (distance / radius)^2)      (0 outside the radius)
--
-- The quadratic falloff keeps sounds near the edge of the radius faint,
-- so a sneaking player a few studs inside the radius barely registers.

local Hearing = {}

export type Params = {
	maxRadius: number,
	sensitivity: number,
	occluded: boolean?,
	occlusionMultiplier: number?,
}

function Hearing.radius(loudness: number, params: Params): number
	local r = math.clamp(loudness, 0, 1) * params.maxRadius * params.sensitivity
	if params.occluded then
		r *= params.occlusionMultiplier or 0.6
	end
	return r
end

function Hearing.strength(loudness: number, distance: number, params: Params): number
	local r = Hearing.radius(loudness, params)
	if r <= 0 or distance >= r then
		return 0
	end
	local ratio = distance / r
	return math.clamp(loudness, 0, 1) * (1 - ratio * ratio)
end

-- Threat accumulation for one source (player). Returns new threat after decay+gain.
function Hearing.accumulate(previous: number, elapsed: number, decayPerSecond: number, gain: number): number
	return math.max(0, previous - decayPerSecond * elapsed) + gain
end

-- Sensitivity on a given day for a difficulty multiplier.
function Hearing.sensitivityFor(day: number, perDay: number, difficultyMultiplier: number): number
	return (1 + perDay * math.max(day - 1, 0)) * difficultyMultiplier
end

return Hearing
