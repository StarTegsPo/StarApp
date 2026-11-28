--!strict
-- RoundManager: runs ONE in-game day (a "shift").
--   Intro (title card, everyone placed at the entrance) ->
--   Day   (find products, load carts, survive) ->
--   ends when the team clocks out with the quota complete (success) or when
--   every player is dead (defeat). When the day timer runs out the monster
--   enters FRENZY (faster, better hearing) - the day continues.

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local GameConfig = require(Shared.Config.GameConfig)
local NoiseConfig = require(Shared.Config.NoiseConfig)
local Quota = require(Shared.Util.Quota)
local Net = require(Shared.Util.Net)
local AudioPlayer = require(Shared.Util.AudioPlayer)
local MatchState = require(script.Parent.MatchState)

local RoundManager = {}
local S: any

local clockPrompt: ProximityPrompt? = nil
local clockedOutBy: Player? = nil
local dayRunning = false

export type DayResult = {
	result: string, -- "Complete" | "Defeat" | "Abandoned"
	day: number,
	elapsed: number,
	quota: number,
	collected: number,
	livesLost: number,
	players: { any },
	frenzy: boolean,
}

function RoundManager:OnQuotaComplete()
	if not dayRunning then
		return
	end
	-- ESCAPE: the list is done, now get to the time clock. Final lighting,
	-- and the creature is restless until the crew clocks out.
	MatchState.set("Escape", true)
	S.EventManager:SetLightFlag("final", true)
	S.MonsterAI:SetModifier("restless", true)
	if clockPrompt then
		clockPrompt.Enabled = true
	end
	Net.fireClients("Notify", S.GameManager:GetMatchPlayers(), "QUOTA COMPLETE - clock out at the TIME CLOCK by the entrance!", "success", 6)
	S.EventManager:Broadcast("QuotaComplete", {})
end

local function placePlayers(players: { Player })
	local spawns = S.Layout.playerSpawns
	local i = 0
	for _, player in players do
		if player.Parent and player:GetAttribute("Alive") then
			i += 1
			local cf = spawns[((i - 1) % #spawns) + 1]
			task.spawn(function()
				S.CharacterService:Spawn(player, cf)
				player.CameraMode = Enum.CameraMode.LockFirstPerson
				S.FlashlightManager:Reset(player)
			end)
		else
			S.CharacterService:Despawn(player)
		end
		S.MovementManager:ResetStamina(player)
	end
	-- wait until characters exist (max 6s)
	local started = os.clock()
	while os.clock() - started < 6 do
		local ready = true
		for _, player in players do
			if player.Parent and player:GetAttribute("Alive") and not S.CharacterService:GetRoot(player) then
				ready = false
			end
		end
		if ready then
			break
		end
		task.wait(0.2)
	end
end

function RoundManager:RunDay(dayIndex: number, difficulty: any, tension: number?): DayResult
	tension = tension or 0
	local dayConfig = GameConfig.Days[dayIndex]
	local quota = Quota.scaled(dayConfig.quota, difficulty.quotaMultiplier)
	local dayLength = math.floor(dayConfig.time * difficulty.timeMultiplier)
	local players = S.GameManager:GetMatchPlayers()

	-- INTRO -------------------------------------------------------------
	MatchState.set("Phase", "Intro")
	MatchState.set("Day", dayIndex)
	MatchState.set("MaxDays", #GameConfig.Days)
	MatchState.set("Frenzy", false)
	MatchState.set("TimeLeft", dayLength)
	MatchState.set("DayTime", dayLength)
	clockedOutBy = nil
	if clockPrompt then
		clockPrompt.Enabled = false
	end
	S.HealthManager:ResetDayCounters()
	S.NoiseManager:ResetPeaks()
	S.HidingManager:ExitAll()
	S.HazardManager:ResetForDay()
	S.CartManager:SpawnForDay(#players)
	S.ProductManager:StartDay(quota)
	local spawnProblems = S.ProductManager:VerifySpawned()
	if #spawnProblems > 0 then
		warn("[RoundManager] product placement problems: " .. table.concat(spawnProblems, "; "))
	end
	S.FlashlightManager:SpawnBatteries(math.max(1, math.floor(GameConfig.BatteriesPerDay * (difficulty.batteryMultiplier or 1) + 0.5)))
	S.HidingManager:SetAvailableFraction(difficulty.hideSpotFraction or 1)
	S.NoteManager:SpawnForDay(players)
	S.EventManager:StartDay(dayIndex, dayConfig, dayLength, difficulty, tension)
	MatchState.set("Escape", false)
	MatchState.set("Tension", tension)

	local subtitle = string.format("Collect %d products · %s", quota, difficulty.displayName)
	Net.fireClients("Transition", players, "DAY " .. dayIndex, subtitle, GameConfig.IntroSeconds)
	task.wait(1.2) -- screen is black now
	placePlayers(players)
	task.wait(math.max(0, GameConfig.IntroSeconds - 1.2))

	-- DAY ---------------------------------------------------------------
	dayRunning = true
	MatchState.set("Phase", "Day")
	local avoid = {}
	for _, cf in S.Layout.playerSpawns do
		table.insert(avoid, cf.Position)
	end
	-- dynamic tension: a crew that breezes through the nights meets a sharper hunter
	local tuned = table.clone(difficulty)
	tuned.monsterSpeedMultiplier = difficulty.monsterSpeedMultiplier * (1 + tension * 0.25)
	tuned.hearingMultiplier = difficulty.hearingMultiplier * (1 + tension * 0.3)
	S.MonsterAI:Spawn(dayIndex, tuned, avoid)
	local pressured = false
	S.EventManager:Broadcast("DayStart", { day = dayIndex })

	local started = os.clock()
	local lastSecond = -1
	local frenzy = false
	local result = "Complete"
	while true do
		task.wait(0.25)
		local elapsed = os.clock() - started
		local second = math.floor(elapsed)
		if second ~= lastSecond then
			lastSecond = second
			local timeLeft = math.max(0, dayLength - second)
			MatchState.set("TimeLeft", timeLeft)
			if timeLeft == 0 and not frenzy then
				frenzy = true
				MatchState.set("Frenzy", true)
				S.MonsterAI:SetModifier("frenzy", true)
				S.EventManager:Broadcast("Frenzy", {})
				Net.fireClients("Notify", S.GameManager:GetMatchPlayers(), "YOU'RE OUT OF TIME. IT IS ENRAGED.", "danger", 5)
			end
			S.EventManager:Tick(elapsed)
			-- in-day tension: ahead of schedule -> it gets restless early (once)
			if not pressured and elapsed < dayLength * 0.35 and S.ProductManager:QuotaTotal() > 0 and S.ProductManager:CollectedTotal() + S.ProductManager:InCartTotal() >= S.ProductManager:QuotaTotal() * 0.6 then
				pressured = true
				S.EventManager:RunEvent("Restless", elapsed)
			end
		end
		local current = S.GameManager:GetMatchPlayers()
		if #current == 0 then
			result = "Abandoned"
			break
		end
		if #S.GameManager:GetAlivePlayers() == 0 then
			result = "Defeat"
			break
		end
		if clockedOutBy and S.ProductManager:IsQuotaComplete() then
			result = "Complete"
			break
		end
	end
	dayRunning = false
	local elapsed = os.clock() - started

	-- CLEANUP -----------------------------------------------------------
	MatchState.set("Phase", if result == "Complete" then "Results" else "Defeat")
	S.MonsterAI:Despawn()
	S.EventManager:StopDay()
	S.HidingManager:ExitAll()
	if clockPrompt then
		clockPrompt.Enabled = false
	end
	local playerStats = {}
	local totalLivesLost = 0
	for _, player in S.GameManager:GetMatchPlayers() do
		local lost = S.HealthManager:LivesLostToday(player)
		totalLivesLost += lost
		table.insert(playerStats, {
			name = player.DisplayName,
			userId = player.UserId,
			products = S.ProductManager:PickedBy(player),
			livesLost = lost,
			lives = player:GetAttribute("Lives") or 0,
			alive = player:GetAttribute("Alive") == true,
			noisePeak = math.floor(S.NoiseManager:GetPeak(player)),
			clockedOut = clockedOutBy == player,
		})
		S.FlashlightManager:ForceOff(player)
	end
	local collected = S.ProductManager:CollectedTotal()
	S.ProductManager:EndDay()
	S.CartManager:Clear()
	S.FlashlightManager:ClearBatteries()
	S.NoteManager:Clear()
	return {
		result = result,
		day = dayIndex,
		elapsed = elapsed,
		quota = quota,
		collected = collected,
		livesLost = totalLivesLost,
		players = playerStats,
		frenzy = frenzy,
	}
end

function RoundManager:Init(services)
	S = services
end

function RoundManager:Start()
	local clock = S.Layout.clockOut :: BasePart
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "ClockOutPrompt"
	prompt.ActionText = "Clock out"
	prompt.ObjectText = "Time clock"
	prompt.HoldDuration = 1.2
	prompt.MaxActivationDistance = GameConfig.ClockOutRange
	prompt.RequiresLineOfSight = false
	prompt.Style = Enum.ProximityPromptStyle.Custom
	prompt.Exclusivity = Enum.ProximityPromptExclusivity.OnePerButton
	prompt.Enabled = false
	prompt.Parent = clock
	clockPrompt = prompt
	prompt.Triggered:Connect(function(player)
		if not dayRunning or not S.GameManager:IsPlayerActive(player) or not S.ProductManager:IsQuotaComplete() then
			return
		end
		local root = S.CharacterService:GetRoot(player)
		if not root or (root.Position - clock.Position).Magnitude > GameConfig.ClockOutRange + 4 then
			return
		end
		clockedOutBy = player
		AudioPlayer.play("ClockOut", clock)
		S.NoiseManager:Emit(clock.Position, NoiseConfig.Impulses.ClockOut, player, "Interact")
	end)
end

return RoundManager
