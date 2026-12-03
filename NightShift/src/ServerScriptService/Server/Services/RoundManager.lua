--!strict
-- RoundManager: runs ONE shift. Every phase is its own state, published as
-- MatchState.Stage so all systems / clients agree on where the shift is.
--
--   Chapter 1 (phased):
--     Preparation  crew at the entrance, list + class visible, no pickups yet
--     Shopping     store lit and calm, the creature is NOT in the store
--     Tension      cues: unstable lights, distant sounds, warnings
--     Hunt         blackout - emergency lights only, the creature hunts by sound
--     Escape       list scanned -> the whole surviving crew must gather in the
--                  exit zone at the entrance and stay there to end the shift
--   Endless (classic): Shopping with the creature awake from the start,
--     random events; Escape works the same (team evacuation).
--
-- A day ends with "Complete" (evacuated), "Defeat" (everyone dead) or
-- "Abandoned" (everyone left). When the day timer runs out the creature
-- enters FRENZY - the shift continues.

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local GameConfig = require(Shared.Config.GameConfig)
local MapLayout = require(Shared.Config.MapLayout)
local Quota = require(Shared.Util.Quota)
local Net = require(Shared.Util.Net)
local AudioPlayer = require(Shared.Util.AudioPlayer)
local MatchState = require(script.Parent.MatchState)

local RoundManager = {}
local S: any

local dayRunning = false
local stage = "None"
local evacuationProgress = 0

export type DayResult = {
	result: string, -- "Complete" | "Defeat" | "Abandoned"
	day: number,
	elapsed: number,
	quota: number,
	collected: number,
	livesLost: number,
	survivors: number,
	players: { any },
	frenzy: boolean,
	sideTasks: number?, -- optional tasks the crew finished today
	conditions: { string }?, -- conditions + incident active today
}

local function setStage(newStage: string)
	if stage == newStage then
		return
	end
	stage = newStage
	MatchState.set("Stage", newStage)
	S.EventManager:Broadcast("Stage", { stage = newStage })
end

function RoundManager:GetStage(): string
	return stage
end

-- pickups are allowed once shopping started (not during Preparation)
function RoundManager:CanShop(): boolean
	return dayRunning and stage ~= "Preparation"
end

function RoundManager:OnQuotaComplete()
	if not dayRunning or stage == "Escape" then
		return
	end
	-- ESCAPE: the list is done. Final lighting; the creature stays restless
	-- until the crew is out.
	setStage("Escape")
	MatchState.set("Escape", true)
	S.EventManager:SetLightFlag("final", true)
	S.MonsterAI:SetModifier("restless", true)
	S.MonsterAI:SetModifier("lit", false) -- the run for the exit is always dangerous
	Net.fireClients("Notify", S.GameManager:GetMatchPlayers(), "LIST COMPLETE - EVERYONE back to the EXIT by the entrance!", "success", 6)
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

-- Team evacuation: every living, connected crew member must stand in the exit
-- zone; then a short countdown runs. Leaving the zone resets it.
-- Returns (allInside, outsideCount).
function RoundManager:EvacuationStatus(): (boolean, number)
	local alive = S.GameManager:GetAlivePlayers()
	if #alive == 0 then
		return false, 0
	end
	local outside = 0
	for _, player in alive do
		local root = S.CharacterService:GetRoot(player)
		if not root or not MapLayout.inExit(root.Position) or player:GetAttribute("Hidden") then
			outside += 1
		end
	end
	return outside == 0, outside
end

-- The SAFE ZONE by the exit protects the crew for the whole active shift.
function RoundManager:IsInSafeZone(player: Player): boolean
	if not dayRunning then
		return false
	end
	local root = S.CharacterService:GetRoot(player)
	return root ~= nil and MapLayout.inExit(root.Position)
end

local function spawnHunter(dayIndex: number, difficulty: any, tension: number, players: { Player })
	-- the creature appears as far as possible from where the crew currently is
	local avoid = {}
	for _, player in players do
		local root = S.CharacterService:GetRoot(player)
		if root then
			table.insert(avoid, root.Position)
		end
	end
	if #avoid == 0 then
		for _, cf in S.Layout.playerSpawns do
			table.insert(avoid, cf.Position)
		end
	end
	-- dynamic tension: a crew that breezes through the nights meets a sharper hunter
	local tuned = table.clone(difficulty)
	tuned.monsterSpeedMultiplier = difficulty.monsterSpeedMultiplier * (1 + tension * 0.25)
	tuned.hearingMultiplier = difficulty.hearingMultiplier * (1 + tension * 0.3)
	-- a different personality each shift (controlled randomness, logged)
	local MonsterConfig = require(Shared.Config.MonsterConfig)
	local order = MonsterConfig.ProfileOrder
	local profileName = order[Random.new():NextInteger(1, #order)]
	S.MonsterAI:SetProfile(profileName)
	print("[RoundManager] creature personality this shift: " .. profileName)
	S.MonsterAI:Spawn(dayIndex, tuned, avoid)
end

function RoundManager:RunDay(dayIndex: number, difficulty: any, tension: number?, modeId: string?): DayResult
	local t0 = tension or 0
	local mode = GameConfig.mode(modeId)
	local dayConfig = mode.days[dayIndex]
	local players = S.GameManager:GetMatchPlayers()
	-- shift conditions + today's incident (ShiftDirector) come first: quota,
	-- time, lights and batteries below read their effects
	S.ShiftDirector:BeginDay(dayIndex, difficulty)
	local dayLength = math.floor(dayConfig.time * difficulty.timeMultiplier * S.ShiftDirector:Value("timeMultiplier", 1))
	local extraQuota = math.max(0, math.floor(S.ShiftDirector:Value("extraQuota", 0)))

	-- INTRO -------------------------------------------------------------
	MatchState.set("Phase", "Intro")
	MatchState.set("Mode", mode.id)
	MatchState.set("Day", dayIndex)
	MatchState.set("MaxDays", #mode.days)
	MatchState.set("Frenzy", false)
	MatchState.set("TimeLeft", dayLength)
	MatchState.set("DayTime", dayLength)
	MatchState.set("Escape", false)
	MatchState.set("Tension", t0)
	MatchState.set("EvacProgress", 0)
	MatchState.set("EvacOutside", 0)
	evacuationProgress = 0
	S.HealthManager:ResetDayCounters()
	S.DiagnosticsService:ResetShift()
	S.NoiseManager:ResetPeaks()
	S.HidingManager:ExitAll()
	S.HazardManager:ResetForDay()
	S.HazardManager:SetWarehouseSealed(mode.sealWarehouse == true)
	S.CartManager:SpawnForDay(#players)
	S.ProductManager:StartDay((if mode.fixedQuota then dayConfig.quota else Quota.scaled(dayConfig.quota, difficulty.quotaMultiplier)) + extraQuota, mode.sealWarehouse == true)
	-- the shown quota is ALWAYS the real requirement (ProductManager may swap
	-- product types to guarantee placement, never lower the count silently)
	local quota = S.ProductManager:QuotaTotal()
	local spawnProblems = S.ProductManager:VerifySpawned()
	if #spawnProblems > 0 then
		warn("[RoundManager] product placement problems: " .. table.concat(spawnProblems, "; "))
	end
	local batteries = GameConfig.BatteriesPerDay * (difficulty.batteryMultiplier or 1) * S.ShiftDirector:Value("batteries", 1) + S.UpgradeService:Mod("extraBatteries", 0)
	S.FlashlightManager:SpawnBatteries(math.max(1, math.floor(batteries + 0.5)))
	S.PickupService:SpawnForDay(difficulty.batteryMultiplier or 1)
	S.HidingManager:SetAvailableFraction(math.min(1, (difficulty.hideSpotFraction or 1) + S.UpgradeService:Mod("hideSpots", 0)))
	S.NoteManager:SpawnForDay(players)
	S.EventManager:StartDay(dayIndex, dayConfig, dayLength, difficulty, t0, mode)
	S.ShiftDirector:ApplyWorld(dayIndex) -- validated layout variation / incident props
	S.ItemService:ResetShift()

	local subtitle = string.format("Collect %d products · %s", quota, difficulty.displayName)
	Net.fireClients("Transition", players, string.format("SHIFT %d / %d", dayIndex, #mode.days), subtitle, GameConfig.IntroSeconds)
	task.wait(1.2) -- screen is black now
	placePlayers(players)
	if GameConfig.StarterCart then
		for _, player in players do
			if player.Parent and player:GetAttribute("Alive") then
				S.CartManager:GiveStarterCart(player)
			end
		end
	end
	task.wait(math.max(0, GameConfig.IntroSeconds - 1.2))

	-- ACTIVE SHIFT ------------------------------------------------------
	dayRunning = true
	MatchState.set("Phase", "Day")
	-- make sure every crew member HOLDS their cart now that the shift is live
	if GameConfig.StarterCart then
		for _, player in players do
			if player.Parent and player:GetAttribute("Alive") then
				S.CartManager:GiveStarterCart(player)
			end
		end
	end
	S.EventManager:Broadcast("DayStart", { day = dayIndex })
	S.ShiftDirector:StartDay(players)
	S.SideTaskService:StartDay(dayIndex)
	local started = os.clock()
	local stageStarted = started
	if mode.phased then
		setStage("Preparation")
		Net.fireClients("Notify", players, "Read the list. Your cart holds 5 products - scan them at the checkout by the exit.", "info", 6)
	else
		setStage("Shopping")
		spawnHunter(dayIndex, difficulty, t0, players)
	end

	local lastSecond = -1
	local frenzy = false
	local pressured = false
	local result = "Complete"
	local lastTick = os.clock()
	while true do
		task.wait(0.25)
		local now = os.clock()
		local dt = now - lastTick
		lastTick = now
		local elapsed = now - started
		local inStage = now - stageStarted
		local second = math.floor(elapsed)
		local progress = if quota > 0 then (S.ProductManager:CollectedTotal() + S.ProductManager:InCartTotal()) / quota else 0

		-- phase transitions (Chapter 1)
		if mode.phased then
			if stage == "Preparation" and inStage >= dayConfig.prep * (difficulty.calmMultiplier or 1) then
				setStage("Shopping")
				stageStarted = now
				-- the creature is in the store for the whole shift: it roams and
				-- follows every sound; the blackout later only makes it worse
				if GameConfig.MonsterWholeShift and not S.MonsterAI:IsActive() then
					spawnHunter(dayIndex, difficulty, t0, S.GameManager:GetAlivePlayers())
					S.MonsterAI:SetGrace(4)
				end
				-- lights on: it roams and listens, but is duller (MonsterConfig.Phase)
				S.MonsterAI:SetModifier("lit", true)
				Net.fireClients("Notify", S.GameManager:GetMatchPlayers(), "Something is walking the aisles. It hunts by SOUND - and sees what is right in front of it.", "warning", 6)
			elseif stage == "Shopping" and (inStage >= dayConfig.shopping * (difficulty.calmMultiplier or 1) or progress >= 0.5) then
				setStage("Tension")
				stageStarted = now
				S.EventManager:SetLightFlag("tension", true)
				S.EventManager:StartTensionCues()
				Net.fireClients("Notify", S.GameManager:GetMatchPlayers(), "The lights are failing. It is getting restless...", "warning", 5)
			elseif stage == "Tension" and (inStage >= dayConfig.tension * (difficulty.calmMultiplier or 1) or progress >= 0.75) then
				setStage("Hunt")
				stageStarted = now
				S.EventManager:StopTensionCues()
				S.EventManager:SetLightFlag("tension", false)
				S.MonsterAI:SetModifier("lit", false) -- the dark belongs to it: full hearing
				S.EventManager:Blackout()
				task.delay((difficulty.huntGraceSeconds or GameConfig.HuntGraceSeconds) * 0.5, function()
					if dayRunning and (stage == "Hunt" or stage == "Escape") then
						if not S.MonsterAI:IsActive() then
							spawnHunter(dayIndex, difficulty, t0, S.GameManager:GetAlivePlayers())
							S.MonsterAI:SetGrace((difficulty.huntGraceSeconds or GameConfig.HuntGraceSeconds) * 0.5)
						end
						S.MonsterAI:SetModifier("restless", true)
					end
				end)
			end
		end

		if second ~= lastSecond then
			lastSecond = second
			local timeLeft = math.max(0, dayLength - second)
			MatchState.set("TimeLeft", timeLeft)
			if timeLeft == 0 and not frenzy then
				frenzy = true
				MatchState.set("Frenzy", true)
				-- out of time: the hunt starts now if it hasn't yet
				S.MonsterAI:SetModifier("lit", false)
				if not S.MonsterAI:IsActive() then
					S.EventManager:Blackout()
					spawnHunter(dayIndex, difficulty, t0, S.GameManager:GetAlivePlayers())
					if stage ~= "Escape" then
						setStage("Hunt")
					end
				end
				S.MonsterAI:SetModifier("frenzy", true)
				S.EventManager:Broadcast("Frenzy", {})
				Net.fireClients("Notify", S.GameManager:GetMatchPlayers(), "YOU'RE OUT OF TIME. IT IS ENRAGED.", "danger", 5)
			end
			S.EventManager:Tick(elapsed)
			-- Endless mode only: ahead of schedule -> it gets restless early (once)
			if not mode.phased and not pressured and elapsed < dayLength * 0.35 and progress >= 0.6 then
				pressured = true
				S.EventManager:RunEvent("Restless", elapsed)
			end
		end

		-- team evacuation
		if stage == "Escape" then
			local allInside, outside = self:EvacuationStatus()
			if allInside then
				evacuationProgress += dt
			elseif evacuationProgress > 0 then
				evacuationProgress = 0 -- someone left (or is still out there): restart
			end
			MatchState.set("EvacProgress", math.clamp(evacuationProgress / GameConfig.EvacuationSeconds, 0, 1))
			MatchState.set("EvacOutside", outside)
			if evacuationProgress >= GameConfig.EvacuationSeconds then
				result = "Complete"
				break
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
	end
	dayRunning = false
	local elapsed = os.clock() - started

	-- CLEANUP -----------------------------------------------------------
	if result == "Complete" then
		for _, player in S.GameManager:GetMatchPlayers() do
			local root = S.CharacterService:GetRoot(player)
			if root then
				AudioPlayer.play("ClockOut", root)
			end
		end
	end
	setStage("None")
	MatchState.set("Phase", if result == "Complete" then "Results" else "Defeat")
	S.MonsterAI:Despawn()
	S.EventManager:StopDay()
	S.HidingManager:ExitAll()
	local sideTasks = S.SideTaskService:CompletedCount()
	local conditionsToday = S.ShiftDirector:GetToday()
	S.SideTaskService:EndDay()
	S.ShiftDirector:EndDay()
	S.ItemService:ResetShift()
	local playerStats = {}
	local totalLivesLost = 0
	local survivors = 0
	for _, player in S.GameManager:GetMatchPlayers() do
		local lost = S.HealthManager:LivesLostToday(player)
		totalLivesLost += lost
		local alive = player:GetAttribute("Alive") == true
		if alive then
			survivors += 1
		end
		table.insert(playerStats, {
			name = player.DisplayName,
			userId = player.UserId,
			products = S.ProductManager:PickedBy(player),
			livesLost = lost,
			lives = player:GetAttribute("Lives") or 0,
			alive = alive,
			noisePeak = math.floor(S.NoiseManager:GetPeak(player)),
			class = player:GetAttribute("Class") or "Universal",
		})
		S.FlashlightManager:ForceOff(player)
	end
	local collected = S.ProductManager:CollectedTotal()
	S.ProductManager:EndDay()
	S.CartManager:Clear()
	S.FlashlightManager:ClearBatteries()
	S.PickupService:Clear()
	S.NoteManager:Clear()
	return {
		result = result,
		day = dayIndex,
		elapsed = elapsed,
		quota = quota,
		collected = collected,
		livesLost = totalLivesLost,
		survivors = survivors,
		players = playerStats,
		frenzy = frenzy,
		sideTasks = sideTasks,
		conditions = conditionsToday,
	}
end

function RoundManager:Init(services)
	S = services
end

function RoundManager:Start()
	-- the time clock is now decoration + a landmark for the exit zone; the shift
	-- ends by TEAM evacuation (see EvacuationStatus), never by one player
	local clock = S.Layout.clockOut
	if clock then
		clock:SetAttribute("ExitMarker", true)
	end
end

return RoundManager
