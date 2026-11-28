--!nocheck
-- Tiny test harness for running pure modules with the standalone `luau` CLI.
-- Provides a deterministic Random shim (the Roblox Random class is not
-- available outside Roblox).

local TestKit = {}

local RandomShim = {}
RandomShim.__index = RandomShim
function RandomShim.new(seed)
	return setmetatable({ state = (seed or 12345) % 2147483647 }, RandomShim)
end
function RandomShim:_next()
	self.state = (self.state * 48271) % 2147483647
	return self.state / 2147483647
end
function RandomShim:NextNumber(a, b)
	a = a or 0
	b = b or 1
	return a + (b - a) * self:_next()
end
function RandomShim:NextInteger(a, b)
	return a + math.floor(self:_next() * (b - a + 1))
end
TestKit.Random = RandomShim

local passed, failed = 0, 0
function TestKit.test(name, fn)
	local ok, err = pcall(fn)
	if ok then
		passed += 1
		print("  PASS " .. name)
	else
		failed += 1
		print("  FAIL " .. name .. " -> " .. tostring(err))
	end
end
function TestKit.eq(a, b, msg)
	if a ~= b then
		error((msg or "values differ") .. ": expected " .. tostring(b) .. ", got " .. tostring(a), 2)
	end
end
function TestKit.ok(v, msg)
	if not v then
		error(msg or "expected truthy", 2)
	end
end
function TestKit.summary()
	print(string.format("\n%d passed, %d failed", passed, failed))
	return failed
end
return TestKit
