--!strict
-- PromoLogic: pure validation for promo codes (unit-tested in tests/run.luau).

local PromoLogic = {}

PromoLogic.MaxLength = 24

-- Uppercase, keep only A-Z 0-9 and _ ; nil when the input is unusable.
function PromoLogic.normalize(input: any): string?
	if type(input) ~= "string" or #input > 64 then
		return nil
	end
	local clean = string.upper((string.gsub(input, "[^%w_]", "")))
	if #clean < 3 or #clean > PromoLogic.MaxLength then
		return nil
	end
	return clean
end

-- record: { enabled, expires?, test?, maxUses?, reward }, redeemed: set of codes
-- returns (ok, reason)
function PromoLogic.check(record: any, code: string, now: number, redeemed: { [string]: any }?, testCodesEnabled: boolean, uses: number?): (boolean, string?)
	if type(record) ~= "table" then
		return false, "Unknown code"
	end
	if record.enabled ~= true then
		return false, "This code has been disabled"
	end
	if record.test and not testCodesEnabled then
		return false, "Unknown code"
	end
	if record.expires and now > record.expires then
		return false, "This code has expired"
	end
	if redeemed and redeemed[code] then
		return false, "You already used this code"
	end
	if record.maxUses and (uses or 0) >= record.maxUses then
		return false, "This code has reached its limit"
	end
	if type(record.reward) ~= "table" then
		return false, "Code has no reward"
	end
	return true, nil
end

-- "/promo create CODE tokens=100 xp=50 item=beam_red days=7 uses=500"
function PromoLogic.parseCreate(args: { string }, now: number): (any?, string?)
	local code = PromoLogic.normalize(args[1])
	if not code then
		return nil, "invalid code"
	end
	local record = { code = code, reward = {}, enabled = true }
	for i = 2, #args do
		local k, v = string.match(args[i], "^(%w+)=([%w_]+)$")
		if k == "tokens" or k == "xp" then
			local n = tonumber(v)
			if not n or n <= 0 or n > 100000 then
				return nil, "bad " .. k
			end
			record.reward[k] = math.floor(n)
		elseif k == "item" then
			record.reward.item = v
		elseif k == "days" then
			local n = tonumber(v)
			if not n or n <= 0 then
				return nil, "bad days"
			end
			record.expires = now + math.floor(n * 86400)
		elseif k == "uses" then
			local n = tonumber(v)
			if not n or n <= 0 then
				return nil, "bad uses"
			end
			record.maxUses = math.floor(n)
		else
			return nil, "unknown option " .. tostring(args[i])
		end
	end
	if next(record.reward) == nil then
		return nil, "a code needs a reward"
	end
	return record, nil
end

return PromoLogic
