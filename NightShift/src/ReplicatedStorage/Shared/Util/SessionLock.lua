--!strict
-- SessionLock: pure transform functions used inside DataStore UpdateAsync
-- callbacks to prevent two servers from writing the same profile.
-- (Classic problem: lobby -> game teleport. The game server could load the
-- profile before the lobby finished saving, then overwrite the newer data.)
--
--   acquire(old, jobId, now, timeout) -> (newValue | nil, status)
--        status: "acquired" | "locked" (another live server holds it)
--   commit(old, profile, jobId, now, release) -> (newValue | nil, status)
--        status: "saved" | "stolen" (someone else locked it: don't overwrite)
-- Unit-tested in tests/run.luau.

local SessionLock = {}

export type Lock = { job: string, time: number }

function SessionLock.isLockedByOther(old: any, jobId: string, now: number, timeout: number): boolean
	if type(old) ~= "table" or type(old._lock) ~= "table" then
		return false
	end
	local lock = old._lock :: Lock
	return lock.job ~= jobId and (now - (tonumber(lock.time) or 0)) < timeout
end

function SessionLock.acquire(old: any, jobId: string, now: number, timeout: number): (any, string)
	if SessionLock.isLockedByOther(old, jobId, now, timeout) then
		return nil, "locked"
	end
	local value = if type(old) == "table" then old else {}
	value._lock = { job = jobId, time = now }
	value._version = (tonumber(value._version) or 0)
	return value, "acquired"
end

function SessionLock.commit(old: any, profile: any, jobId: string, now: number, timeout: number, release: boolean): (any, string)
	if SessionLock.isLockedByOther(old, jobId, now, timeout) then
		return nil, "stolen"
	end
	local value = table.clone(profile)
	value._version = math.max(tonumber(type(old) == "table" and old._version) or 0, tonumber(profile._version) or 0) + 1
	value._lock = if release then nil else { job = jobId, time = now }
	return value, "saved"
end

return SessionLock
