--!strict
-- AchievementService: achievements + daily tasks (definitions in
-- Shared/Config/AchievementConfig). Server-authoritative:
--   * progress comes only from DataManager stats changed by the server
--   * each achievement / daily task pays its reward exactly ONCE (stored in
--     the profile before the tokens are added, so a retry can't pay twice)
--   * daily progress resets at 00:00 UTC; everybody gets the same 3 tasks

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local AchievementConfig = require(Shared.Config.AchievementConfig)
local Net = require(Shared.Util.Net)

local AchievementService = {}
local S: any

local function dailyOf(profile: any): any
	local today = AchievementConfig.dayKey(os.time())
	if type(profile.daily) ~= "table" or profile.daily.day ~= today then
		profile.daily = { day = today, progress = {}, claimed = {} }
	end
	return profile.daily
end

-- (re)check one player; `stat`/`delta` = the change that triggered it
function AchievementService:Check(player: Player, stat: string?, delta: number?)
	local profile = S.DataManager:Get(player)
	if not profile then
		return
	end
	profile.achievements = profile.achievements or {}
	local paid = 0
	-- daily tasks
	local daily = dailyOf(profile)
	if stat and delta and delta > 0 then
		daily.progress[stat] = (daily.progress[stat] or 0) + delta
	end
	for _, task in AchievementConfig.tasksFor(daily.day) do
		if not daily.claimed[task.id] and (daily.progress[task.stat] or 0) >= task.goal then
			daily.claimed[task.id] = true -- mark first, then pay
			S.DataManager:AddTokens(player, task.reward)
			paid += task.reward
			Net.fireClient("Notify", player, string.format("DAILY TASK DONE: %s (+%d tokens)", task.name, task.reward), "success", 5)
		end
	end
	-- achievements
	for _, a in AchievementConfig.newlyCompleted(profile.stats, profile.achievements) do
		profile.achievements[a.id] = os.time()
		S.DataManager:AddTokens(player, a.reward)
		paid += a.reward
		Net.fireClient("Notify", player, string.format("ACHIEVEMENT: %s (+%d tokens)", a.name, a.reward), "success", 6)
	end
	if paid > 0 then
		print(string.format("[Achievements] %s earned %d tokens", player.Name, paid))
	end
	S.DataManager:MarkDirty(player)
	Net.fireClient("ProfileUpdate", player, S.DataManager:PublicProfile(player))
end

function AchievementService:Init(services)
	S = services
end

function AchievementService:Start()
	S.DataManager.StatChanged:Connect(function(player, stat, _value, delta)
		self:Check(player, stat, delta)
	end)
	S.DataManager.ProfileReady:Connect(function(player)
		task.defer(function()
			self:Check(player, nil, nil) -- stats earned before this system existed
		end)
	end)
end

return AchievementService
