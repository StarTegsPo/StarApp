--!strict
-- Format helpers shared by server and client.

local Format = {}

function Format.time(seconds: number): string
	seconds = math.max(0, math.floor(seconds))
	return string.format("%02d:%02d", seconds // 60, seconds % 60)
end

function Format.percent(value: number): string
	return string.format("%d%%", math.floor(value + 0.5))
end

function Format.plural(count: number, word: string): string
	return string.format("%d %s%s", count, word, if count == 1 then "" else "s")
end

return Format
