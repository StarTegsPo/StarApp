--!strict
-- Token bucket rate limiter, keyed by any value (usually a Player).
-- Pure Luau: unit-tested in tests/RateLimiter.spec.luau

local RateLimiter = {}
RateLimiter.__index = RateLimiter

export type Bucket = { tokens: number, last: number }

-- rate: tokens regenerated per second, burst: bucket size
function RateLimiter.new(rate: number, burst: number, clock: (() -> number)?)
	local self = setmetatable({}, RateLimiter)
	self.rate = rate
	self.burst = burst
	self.clock = clock or os.clock
	self.buckets = {} :: { [any]: Bucket }
	return self
end

function RateLimiter:check(key: any): boolean
	local now = self.clock()
	local bucket = self.buckets[key]
	if not bucket then
		bucket = { tokens = self.burst, last = now }
		self.buckets[key] = bucket
	end
	bucket.tokens = math.min(self.burst, bucket.tokens + (now - bucket.last) * self.rate)
	bucket.last = now
	if bucket.tokens >= 1 then
		bucket.tokens -= 1
		return true
	end
	return false
end

function RateLimiter:reset(key: any)
	self.buckets[key] = nil
end

return RateLimiter
