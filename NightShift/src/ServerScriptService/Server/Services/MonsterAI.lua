--!strict
-- MonsterAI: "The Stocker" - a blind hunter driven purely by sound.
--
-- It NEVER reads player positions to find them. The only inputs are:
--   * NoiseManager.Heard events (position + loudness + optional source)
--   * physical contact (a player within arm's reach - it can feel you)
--   * hiding spots it decides to search near a remembered sound
--
-- State machine:
--   PATROL -> LISTENING -> INVESTIGATE -> SEARCHING -> RETURN -> PATROL
--                    \-> CHASE (strong / repeated sounds from one player) -> ATTACK
--
-- Hearing model (see Shared/Util/Hearing):
--   radius = loudness * MaxRadius * sensitivity (* occlusion if a wall is in between)
--   strength = loudness * (1 - (d/r)^2)

local PathfindingService = game:GetService("PathfindingService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local MonsterConfig = require(Shared.Config.MonsterConfig)
local GameConfig = require(Shared.Config.GameConfig)
local Hearing = require(Shared.Util.Hearing)
local AudioPlayer = require(Shared.Util.AudioPlayer)
local MatchState = require(script.Parent.MatchState)
local MonsterBuilder = require(script.Parent.Parent.World.MonsterBuilder)
local MapLayout = require(Shared.Config.MapLayout)
local SoundMemory = require(Shared.Util.SoundMemory)
local SectorGrid = require(script.Parent.Parent.World.SectorGrid)
local SectorMemory = require(Shared.Util.SectorMemory)
local NoiseCombo = require(Shared.Util.NoiseCombo)
local B = MonsterConfig.Behaviour

local MonsterAI = {}
local S: any

local ST = MonsterConfig.States
local T = MonsterConfig.Timing
local A = MonsterConfig.Awareness

type Target = { position: Vector3, strength: number, time: number, source: Player?, rush: boolean? }
type Memory = { position: Vector3, time: number, strength: number }

local rng = Random.new()

-- runtime
local folder: Folder? = nil
local monster: Model? = nil
local humanoid: Humanoid? = nil
local root: BasePart? = nil
local head: BasePart? = nil
local active = false
local thinkConnection: RBXScriptConnection? = nil
local lifeToken = 0 -- ends the per-spawn background loops
local progressPos = Vector3.zero -- diagnostics: real progress over the map
local progressTime = 0
local MOVING_STATES = { PATROL = true, INVESTIGATE = true, SEARCHING = true, CHASE = true, RETURN = true, LOSING_TARGET = true }

local state = ST.Patrol
local day = 1
local difficulty: any = nil
local modifiers = { frenzy = false, powerOut = false, restless = false, lit = false }
local graceUntil = 0

local memory: { Memory } = {}
local threat: { [Player]: { value: number, time: number } } = {}
local target: Target? = nil
local pendingInvestigate: Target? = nil
local chase: { player: Player, lastHeard: Vector3, lastHeardTime: number }? = nil
local search: { center: Vector3, points: { Vector3 }, index: number, endsAt: number }? = nil
local detectUntil = 0 -- V12: the ~0.7 s detection beat at the start of a chase
local lostHeading: Vector3? = nil -- direction of the sound trail when the target was lost
-- AI phase 1 state
local sectorMemory = SectorMemory.new(MonsterConfig.Memory) -- 1B shared memory of the store
local combo = NoiseCombo.new(MonsterConfig.Combo) -- 2B per-player action series
local pressure = 0 -- 4B smoothed character value 0..1
local eventPressure, eventPressureAt = 0, 0
local farMode = false -- far / near awareness (with hysteresis)
-- VISION: per player, kept separate from sound knowledge
type Sighting = { position: Vector3, time: number }
local sightings: { [Player]: { Sighting } } = {} -- recent CONFIRMED sightings (legal, line of sight)
local visibleFor: { [Player]: number } = {} -- seconds continuously in view (confirmation)
local lastVisionAt = 0
local lostSteps: number? = nil -- how far the lost-player search reaches
local attack: { player: Player, hitAt: number, recoverAt: number, done: boolean }? = nil
local listen: { untilTime: number, idle: boolean, resume: string }? = nil
local patrolGoal: Vector3? = nil
local returnGoal: Vector3? = nil
local nextIdleListen = 0
local heat: { [string]: { value: number, time: number, position: Vector3 } } = {} -- zone memory
local trail: { Vector3 } = {} -- last positions heard from the chased player
local idleUntil = 0
local stateSince = 0
local grabUntil = 0
local losing: { guess: Vector3, untilTime: number }? = nil
local recoverUntil = 0
local profileName = "Standard"
local profile: { [string]: any } = MonsterConfig.Profiles.Standard
local function pm(key: string): number
	return profile[key] or 1
end
-- Nightmare's advanced director (DifficultyConfig.advanced): only set on the
-- hardest mode, so every other mode is unaffected
local function adv(key: string, default: number): number
	local a = difficulty and difficulty.advanced
	if a and type(a[key]) == "number" then
		return a[key]
	end
	return default
end
-- classified, aging memory of everything it heard (Shared/Util/SoundMemory)
local soundMemory = SoundMemory.new(MonsterConfig.SoundKinds, { size = T.MemorySize, duration = T.MemoryDuration })
local suspect: { position: Vector3, untilTime: number, stepsUntil: number }? = nil
local sectorVisited: { [string]: number } = {} -- patrol tour: last time it was in each sector
local lastKnown: { [Player]: { position: Vector3, time: number } } = {} -- last HEARD position per player
local fallbackUsed = false
local lastAttackPosition: Vector3? = nil
local attackCooldownUntil = 0

-- pathing
local path: Path? = nil
local waypoints: { PathWaypoint } = {}
local waypointIndex = 1
local pathGoal: Vector3? = nil
local pathToken = 0
local lastPathCompute = -math.huge
local computing = false
local pathFailed = false
local lastProgressPos = Vector3.zero
local lastProgressTime = 0
local stuckCount = 0

-- sounds
local distanceSinceStep = 0
local lastPosition = Vector3.zero
local nextClick = 0
local nextGrowl = 0
local breathSound: Sound? = nil

local raycastParams = RaycastParams.new()
raycastParams.FilterType = Enum.RaycastFilterType.Exclude
raycastParams.IgnoreWater = true

----------------------------------------------------------------------
-- helpers
----------------------------------------------------------------------
-- waypoints / spawns usable today (the sealed warehouse is excluded)
local activeWaypointList: { any } = {}
local function inSealedArea(position: Vector3): boolean
	if not S.HazardManager:IsWarehouseSealed() then
		return false
	end
	local zone = MapLayout.zoneAt(position)
	return zone ~= nil and zone.id == "Warehouse"
end
-- the SAFE ZONE by the exit (plus a margin) is never part of its rounds
local function nearSafeZone(position: Vector3, margin: number?): boolean
	local z = MapLayout.ExitZone
	local m = margin or 0
	return position.X >= z.min.X - m and position.X <= z.max.X + m and position.Z >= z.min.Y - m and position.Z <= z.max.Y + m
end
local function refreshActiveWaypoints()
	activeWaypointList = {}
	for _, wp in S.Layout.waypoints do
		if not inSealedArea(wp.position) and not nearSafeZone(wp.position, 25) then
			table.insert(activeWaypointList, wp)
		end
	end
	if #activeWaypointList == 0 then
		activeWaypointList = S.Layout.waypoints
	end
end
local function activeWaypoints(): { any }
	return activeWaypointList
end

local P = MonsterConfig.Patrol
local function sectorOf(position: Vector3): string
	return string.format("%d:%d", math.floor(position.X / P.SectorSize), math.floor(position.Z / P.SectorSize))
end

local function dbg(...: any)
	if MonsterConfig.Debug then
		print("[MonsterAI]", ...)
	end
end

local function lerp(pair: { number }, t: number): number
	return pair[1] + (pair[2] - pair[1]) * math.clamp(t, 0, 1)
end

local function flat(v: Vector3): Vector3
	return Vector3.new(v.X, 0, v.Z)
end

local function horizontalDistance(a: Vector3, b: Vector3): number
	return (flat(a) - flat(b)).Magnitude
end

local function now(): number
	return os.clock()
end

local function speedMultiplier(): number
	local m = (difficulty and difficulty.monsterSpeedMultiplier or 1)
	if modifiers.frenzy then
		m *= GameConfig.FrenzySpeedMultiplier
	end
	if modifiers.restless and (state == ST.Patrol or state == ST.Return) then
		m *= 1.25
	end
	if state == ST.Patrol or state == ST.Return then
		-- calm patrol while the lights are on, aggressive patrol after
		m *= lerp(MonsterConfig.Pressure.PatrolSpeed, pressure) -- 4B: calm -> aggressive pace
	end
	-- darkness: +30% for RUNNING states only (applied once, from config)
	if modifiers.powerOut and (state == ST.Chase or (state == ST.Investigate and target ~= nil and target.rush == true)) then
		m *= MonsterConfig.Darkness.RunSpeed
	end
	return m
end

local function sensitivity(): number
	local s = Hearing.sensitivityFor(day, MonsterConfig.Hearing.SensitivityPerDay, difficulty and difficulty.hearingMultiplier or 1)
	if state == ST.Listening then
		s *= MonsterConfig.Hearing.ListeningBonus
	elseif state == ST.Searching then
		s *= MonsterConfig.Hearing.SearchingBonus
	end
	if modifiers.frenzy then
		s *= GameConfig.FrenzyHearingMultiplier
	end
	if modifiers.powerOut then
		s *= MonsterConfig.Darkness.Hearing -- +20% in the dark (once)
	end
	s *= lerp(MonsterConfig.Pressure.Hearing, pressure) -- 4B: duller when calm, sharper when aggressive
	s *= MonsterConfig.Hearing.SelfNoise[state] or 1
	s *= pm("hearing")
	if S and S.ShiftDirector then
		s *= S.ShiftDirector:Value("monsterHearing", 1) -- SILENT NIGHT / STEAM LEAK
	end
	return s
end

local function aggression(): number
	return if difficulty and difficulty.aggression then difficulty.aggression else 1
end

local function chaseThresholdBase(): number
	return math.max(0.4, (A.ChaseThreshold + A.ChaseThresholdPerDay * (day - 1)) / aggression())
end

local function chaseThreshold(): number
	return chaseThresholdBase() * pm("chaseThreshold") * lerp(MonsterConfig.Pressure.ChaseThreshold, pressure)
end

local lastSoundAt: { [string]: number } = {}
-- voice sounds come from the head; footsteps from the body (the head is
-- ~17 studs up); rare sounds have a cooldown (MonsterConfig.SoundCooldown)
local function playSound(key: string, volume: number?)
	local cooldown = MonsterConfig.SoundCooldown[key]
	if cooldown and os.clock() - (lastSoundAt[key] or -math.huge) < cooldown then
		return
	end
	lastSoundAt[key] = os.clock()
	local at = if key == "MonsterStep" then root else head
	if at then
		AudioPlayer.play(key, at, volume)
	end
end

local function heatOf(zoneId: string): number
	local entry = heat[zoneId]
	if not entry then
		return 0
	end
	return entry.value * 0.5 ^ ((now() - entry.time) / MonsterConfig.Heat.HalfLife)
end

local function remember(position: Vector3, strength: number)
	local zone = MapLayout.zoneAt(position)
	if zone then
		heat[zone.id] = { value = heatOf(zone.id) + strength, time = now(), position = position }
	end
	table.insert(memory, 1, { position = position, time = now(), strength = strength })
	while #memory > T.MemorySize do
		table.remove(memory)
	end
end

local function refreshIgnoreList()
	local ignore: { Instance } = {}
	if monster then
		table.insert(ignore, monster)
	end
	for _, player in Players:GetPlayers() do
		if player.Character then
			table.insert(ignore, player.Character)
		end
	end
	local products = workspace:FindFirstChild("ActiveProducts")
	if products then
		table.insert(ignore, products)
	end
	local carts = workspace:FindFirstChild("Carts")
	if carts then
		table.insert(ignore, carts)
	end
	raycastParams.FilterDescendantsInstances = ignore
end

local function setFocus(position: Vector3?)
	if monster then
		monster:SetAttribute("FocusPoint", position)
	end
end

local function setState(newState: string)
	if state == newState then
		return
	end
	dbg("state", state, "->", newState, string.format("(pressure %.2f)", pressure))
	state = newState
	stateSince = now()
	if monster then
		-- clients time state-bound animations (attack swing, grab) from the
		-- SERVER clock, so every client shows the same moment
		monster:SetAttribute("StateStarted", workspace:GetServerTimeNow())
	end
	if monster then
		monster:SetAttribute("State", newState)
	end
	MatchState.set("MonsterState", newState)
	if humanoid then
		humanoid.WalkSpeed = MonsterConfig.speedFor(if newState == ST.Investigate and target and target.rush then "RUSH" else newState, day, speedMultiplier())
		-- the AI turns the body itself while standing still (listening / attacking)
		humanoid.AutoRotate = not (newState == ST.Suspicious or newState == ST.Listening or newState == ST.Attack or newState == ST.Idle or newState == ST.Recover or newState == ST.Grab)
		if newState ~= ST.LosingTarget then
			losing = nil
		end
	end
	-- the store's lighting reacts to what the creature is doing
	S.EventManager:SetLightFlag("hunt", newState == ST.Chase or newState == ST.Attack)
	S.EventManager:SetLightFlag("alert", newState == ST.Investigate or newState == ST.Searching or newState == ST.LosingTarget)
	-- one consistent warning cue per state (MonsterConfig.Signals)
	local signal = MonsterConfig.Signals[newState]
	local threat = if signal then signal.threat else 0
	if monster then
		monster:SetAttribute("Threat", threat)
	end
	MatchState.set("MonsterThreat", threat)
	if signal and signal.sound then
		playSound(signal.sound)
	end
	if newState == ST.Chase then
		S.EventManager:Broadcast("MonsterChase", {})
	end
end

----------------------------------------------------------------------
-- pathfinding
----------------------------------------------------------------------
local function stopMoving()
	if humanoid and root then
		humanoid:MoveTo(root.Position)
	end
	waypoints = {}
	pathGoal = nil
end

local function computePath(goal: Vector3)
	if computing or not root or not path then
		return
	end
	computing = true
	pathToken += 1
	local token = pathToken
	local start = root.Position
	lastPathCompute = now()
	task.spawn(function()
		local ok = pcall(function()
			(path :: Path):ComputeAsync(start, goal)
		end)
		computing = false
		if token ~= pathToken or not active then
			return
		end
		if ok and (path :: Path).Status == Enum.PathStatus.Success then
			waypoints = (path :: Path):GetWaypoints()
			waypointIndex = math.min(2, #waypoints)
			pathFailed = false
		else
			waypoints = {}
			pathFailed = true
		end
	end)
end

-- Is the straight line to `goal` free for the WHOLE body (shoulders, chest,
-- head height), not just a thin centre ray? Cached briefly per goal.
local directCache: { goal: Vector3, at: number, clear: boolean }? = nil
local trackProgress: (goal: Vector3) -> string
local function directClear(goal: Vector3): boolean
	if not root then
		return false
	end
	local NV = MonsterConfig.Navigation
	local distance = horizontalDistance(root.Position, goal)
	if distance > NV.DirectMaxDistance or math.abs(goal.Y - root.Position.Y) > 6 then
		return false
	end
	local cache = directCache
	if cache and (cache.goal - goal).Magnitude < 2 and now() - cache.at < NV.DirectCheckInterval then
		return cache.clear
	end
	local from = Vector3.new(root.Position.X, root.Position.Y - 0.5, root.Position.Z)
	local to = Vector3.new(goal.X, from.Y, goal.Z)
	local direction = to - from
	local clear = true
	if direction.Magnitude > 1 then
		local ok, hit = pcall(function()
			return workspace:Blockcast(CFrame.lookAt(from, to), NV.BodyHalfSize * 2, direction, raycastParams)
		end)
		clear = ok and hit == nil
		if clear then
			-- and the floor must continue (no driving off a ledge / into a hole)
			local down = workspace:Raycast(to + Vector3.new(0, 1, 0), Vector3.new(0, -12, 0), raycastParams)
			clear = down ~= nil
		end
	end
	directCache = { goal = goal, at = now(), clear = clear }
	return clear
end

-- Moves toward goal. Returns "moving" | "arrived" | "failed"
local function moveTo(goal: Vector3, recompute: number, arriveDistance: number?, goalShift: number?): string
	if not root or not humanoid then
		return "failed"
	end
	local reach = arriveDistance or 4.5
	if horizontalDistance(root.Position, goal) <= reach and math.abs(root.Position.Y - goal.Y) < 10 then
		return "arrived"
	end
	-- V12: straight run when the whole body fits (Blockcast); else pathfinding
	if directClear(goal) then
		pathGoal = goal
		pathFailed = false
		fallbackUsed = false
		waypoints = {}
		humanoid:MoveTo(goal)
		return trackProgress(goal)
	end
	-- a new path only when the goal really moved: no zig-zag on every footstep
	local goalChanged = pathGoal == nil or (pathGoal :: Vector3 - goal).Magnitude > (goalShift or 5)
	if goalChanged then
		pathGoal = goal
		pathFailed = false
		fallbackUsed = false
		waypoints = {}
		computePath(goal)
	elseif now() - lastPathCompute > recompute and not computing then
		computePath(goal)
	end
	if pathFailed then
		-- direct approach when close
		if horizontalDistance(root.Position, goal) < 30 then
			humanoid:MoveTo(goal)
			return "moving"
		end
		-- otherwise try once to reach the closest patrol waypoint to that goal
		if not fallbackUsed then
			fallbackUsed = true
			local alternative = nil
			local best = math.huge
			for _, wp in activeWaypoints() do
				local d = (wp.position - goal).Magnitude
				if d < best and d > 3 then
					best, alternative = d, wp.position
				end
			end
			if alternative and best < 60 then
				pathFailed = false
				waypoints = {}
				computePath(alternative)
				return "moving"
			end
		end
		return "failed"
	end
	if #waypoints > 0 then
		local wp = waypoints[waypointIndex]
		if wp then
			if horizontalDistance(root.Position, wp.Position) < 3.2 then
				waypointIndex += 1
				wp = waypoints[waypointIndex]
			end
		end
		if wp then
			humanoid:MoveTo(wp.Position)
		else
			humanoid:MoveTo(goal)
		end
	end
	return trackProgress(goal)
end

-- stuck detection (shared by direct and path movement): no teleporting, ever
trackProgress = function(goal: Vector3): string
	if not root or not humanoid then
		return "failed"
	end
	if (root.Position - lastProgressPos).Magnitude > 1.5 then
		lastProgressPos = root.Position
		lastProgressTime = now()
		stuckCount = 0
	elseif now() - lastProgressTime > T.StuckTime and not computing then
		stuckCount += 1
		lastProgressTime = now()
		if stuckCount >= 3 then
			stuckCount = 0
			return "failed"
		end
		-- small sidestep then recompute
		-- step aside to a REAL free spot nearby (sector grid), then re-plan
		local here = SectorGrid.nearestWalkable(root.Position)
		local aside: Vector3? = nil
		if here then
			local best = math.huge
			for _, s in here.spots do
				local d = (s - root.Position).Magnitude
				if d > 3 and d < best then
					best, aside = d, s
				end
			end
		end
		humanoid:MoveTo(aside or root.Position)
		dbg("stuck, stepping aside and re-planning", stuckCount)
		computePath(goal)
	end
	return "moving"
end

----------------------------------------------------------------------
-- target selection
----------------------------------------------------------------------
local function nearestWaypoint(position: Vector3, avoid: Vector3?, minDistanceFromAvoid: number?): Vector3?
	local best, bestDistance = nil, math.huge
	for _, wp in activeWaypoints() do
		local d = (wp.position - position).Magnitude
		if avoid and (wp.position - avoid).Magnitude < (minDistanceFromAvoid or 0) then
			continue
		end
		if d < bestDistance then
			best, bestDistance = wp.position, d
		end
	end
	return best
end

-- FAR MODE: far from every player it may drift toward the inhabited part of
-- the store - aiming 1-3 sectors AWAY from a player, never at them, and only
-- through reachable sectors. Near players this returns nil (real sounds only).
local function farModeGoal(position: Vector3): Vector3?
	if not SectorGrid.isBuilt() then
		return nil
	end
	local SN = MonsterConfig.Senses
	local nearest, nearestDistance = nil, math.huge
	for _, player in S.GameManager:GetAlivePlayers() do
		local proot = S.CharacterService:GetRoot(player)
		if proot and not S.RoundManager:IsInSafeZone(player) then
			local d = horizontalDistance(proot.Position, position)
			if d < nearestDistance then
				nearest, nearestDistance = proot.Position, d
			end
		end
	end
	if not nearest then
		return nil
	end
	-- hysteresis: switch ON beyond Start + Hysteresis, OFF below Start
	if farMode and nearestDistance < SN.FarModeStart then
		farMode = false
		dbg("awareness: NEAR")
	elseif not farMode and nearestDistance > SN.FarModeStart + SN.FarModeHysteresis then
		farMode = true
		dbg("awareness: FAR")
	end
	if monster then
		monster:SetAttribute("Awareness", if farMode then "Far" else "Near")
	end
	if not farMode then
		return nil -- near: only real sounds and sightings
	end
	local chance = SN.FarModeMaxChance * math.clamp((nearestDistance - SN.FarModeStart) / (SN.FarModeFull - SN.FarModeStart), 0, 1)
	if chance <= 0 or rng:NextNumber() >= chance then
		return nil
	end
	local cell = SectorGrid.nearestWalkable(nearest)
	if not cell then
		return nil
	end
	local options = SectorGrid.reachable(cell.id, SN.FarModeOffsetSectors[1], SN.FarModeOffsetSectors[2])
	for _ = 1, 6 do
		if #options == 0 then
			break
		end
		local pick = options[rng:NextInteger(1, #options)].cell
		local spot = pick.spots[rng:NextInteger(1, #pick.spots)]
		if not inSealedArea(spot) and not nearSafeZone(spot, 10) then
			return spot
		end
	end
	return nil
end

local function memoryPatrolGoal(position: Vector3): Vector3?
	if not SectorGrid.isBuilt() or rng:NextNumber() >= lerp(MonsterConfig.Pressure.MemoryPatrolBias, pressure) then
		return nil
	end
	local here = SectorGrid.idAt(position)
	if not here then
		return nil
	end
	local t = now()
	local M = MonsterConfig.Memory
	local options, total = {}, 0
	for _, entry in sectorMemory:top(t, 8) do
		local e = sectorMemory.cells[entry.id]
		if entry.id ~= here and e and t - e.lastVisited > M.RevisitAfter then
			local steps = SectorGrid.walkSteps(here, entry.id, M.PatrolSearchSteps)
			local cell = SectorGrid.get(entry.id)
			if steps and cell and cell.walkable then
				local weight = entry.interest / (1 + steps * 0.15)
				total += weight
				table.insert(options, { cell = cell, weight = weight })
			end
		end
	end
	if total <= 0 then
		return nil
	end
	local roll = rng:NextNumber() * total
	for _, o in options do
		roll -= o.weight
		if roll <= 0 then
			local spot = SectorGrid.spotNear(o.cell, o.cell.center)
			if not inSealedArea(spot) and not nearSafeZone(spot, 10) then
				dbg("patrol: memory sector", o.cell.id)
				return spot
			end
			return nil
		end
	end
	return nil
end

local function pickPatrolGoal(): Vector3
	local position = if root then root.Position else Vector3.zero
	local far = farModeGoal(position)
	if far then
		return far
	end
	-- 1B: walk through the areas that have been busy lately (weighted by
	-- interest and real walking distance; just-visited sectors are skipped)
	local memoryGoal = memoryPatrolGoal(position)
	if memoryGoal then
		return memoryGoal
	end
	-- zone heat: drift toward the area that was noisiest recently
	if rng:NextNumber() < (if modifiers.restless then 0.85 else MonsterConfig.Heat.PatrolBias) then
		local hottest, hottestValue = nil, MonsterConfig.Heat.MinHeat
		for zoneId, entry in heat do
			local value = heatOf(zoneId)
			if value > hottestValue then
				hottest, hottestValue = entry, value
			end
		end
		if hottest then
			local candidates = {}
			for _, wp in activeWaypoints() do
				if (wp.position - hottest.position).Magnitude < 90 and (wp.position - position).Magnitude > 25 then
					table.insert(candidates, wp.position)
				end
			end
			if #candidates > 0 then
				return candidates[rng:NextInteger(1, #candidates)]
			end
		end
	end
	-- 35%: revisit the most promising remembered sound (confidence fades
	-- with age; corners it already searched in vain are skipped)
	soundMemory:decay(now())
	if rng:NextNumber() < 0.35 then
		local m = soundMemory:best(now())
		if m then
			local wp = nearestWaypoint(m.position)
			if wp then
				return wp
			end
		end
	end
	-- otherwise the TOUR: head for the sector of the store it has not seen for
	-- the longest time (every department, the back rooms, the cold wing...)
	local list = activeWaypoints()
	local bySector: { [string]: { Vector3 } } = {}
	local sectors = {}
	for _, wp in list do
		local key = sectorOf(wp.position)
		if not bySector[key] then
			bySector[key] = {}
			table.insert(sectors, key)
		end
		table.insert(bySector[key], wp.position)
	end
	local here = sectorOf(position)
	table.sort(sectors, function(a, b)
		return (sectorVisited[a] or -math.huge) < (sectorVisited[b] or -math.huge)
	end)
	-- personality: some wander anywhere now and then (controlled randomness)
	if rng:NextNumber() < (profile.wander or 0) + adv("wander", 0) then
		for _ = 1, 10 do
			local wp = list[rng:NextInteger(1, #list)].position
			if (wp - position).Magnitude >= P.MinDistance then
				return wp
			end
		end
	end
	local pickIndex = if rng:NextNumber() < math.clamp(P.OldestBias * pm("tour"), 0, 1) then 1 else rng:NextInteger(1, math.max(1, math.floor(#sectors / 3)))
	for offset = 0, #sectors - 1 do
		local key = sectors[((pickIndex - 1 + offset) % #sectors) + 1]
		if key ~= here then
			local options = bySector[key]
			for _ = 1, 6 do
				local wp = options[rng:NextInteger(1, #options)]
				if (wp - position).Magnitude >= P.MinDistance and not soundMemory:recentlyFailed(wp, now()) then
					return wp
				end
			end
		end
	end
	return list[rng:NextInteger(1, #list)].position
end

-- Places worth checking around a guess, from the SECTOR GRID: walkable spots
-- of the guessed sector (aisle middles) and of the sectors around it (aisle
-- ends, cross aisles, doorways) - optionally favouring the direction the
-- source was heading. Falls back to rings around the guess without a grid.
local function sectorSearchPoints(center: Vector3, direction: Vector3?, maxSteps: number, count: number): { Vector3 }
	local cell = SectorGrid.nearestWalkable(center)
	if not cell then
		return {}
	end
	local scored = {}
	for _, entry in SectorGrid.reachable(cell.id, 0, maxSteps) do
		local spot = SectorGrid.spotNear(entry.cell, center)
		local offset = flat(spot - center)
		local score = 1 / (1 + entry.steps * 0.6) + rng:NextNumber(0, 0.25) -- near first, a little variety
		if direction and direction.Magnitude > 0.1 and offset.Magnitude > 1 then
			score += math.max(0, offset.Unit:Dot(direction.Unit)) * 0.9 -- where it was heading
		end
		if soundMemory:recentlyFailed(spot, now()) then
			score *= 0.35 -- already searched in vain
		end
		table.insert(scored, { spot = spot, score = score })
	end
	table.sort(scored, function(x, y)
		return x.score > y.score
	end)
	local points = {}
	for _, e in scored do
		local tooClose = false
		for _, p in points do
			if (p - e.spot).Magnitude < 9 then
				tooClose = true
				break
			end
		end
		if not tooClose then
			table.insert(points, e.spot)
			if #points >= count then
				break
			end
		end
	end
	return points
end

-- SOUND CHECK / AGGRESSIVE SEARCH: short, focused check of the likely places
-- (5-9 s, longer when there is more to check), then it moves on.
local function beginSearch(center: Vector3, heading: Vector3?, steps: number?)
	local SC = MonsterConfig.Search
	local direction: Vector3? = heading
	if not direction then
		for _, e in soundMemory.entries do
			if e.direction and (e.position - center).Magnitude < 30 and now() - e.time < 12 then
				direction = e.direction
				break
			end
		end
	end
	local count = rng:NextInteger(SC.MinPoints, SC.MaxPoints)
	local points = if SectorGrid.isBuilt() then sectorSearchPoints(center, direction, steps or SC.NeighborSteps, count) else {}
	if #points == 0 then
		points = SoundMemory.searchPoints(center, count, T.SearchRadius * adv("searchRadius", 1), direction, rng)
	end
	local duration = math.clamp(#points * SC.PerPoint + rng:NextNumber(0, 1.5), T.SearchDuration[1], T.SearchDuration[2])
	setFocus(center)
	dbg(string.format("search %d places around (%.0f, %.0f), %d sectors deep", #points, center.X, center.Z, steps or SC.NeighborSteps))
	search = {
		center = center,
		points = points,
		index = 1,
		endsAt = now() + duration * aggression() * pm("search") * adv("searchDuration", 1),
	}
	setState(ST.Searching)
end

-- nothing found: keep hunting through the next logical area (a neighbouring
-- aisle / department 2-4 sectors on), not back to some fixed point
local continueHunt: (from: Vector3) -> ()

local function startChase(player: Player, position: Vector3)
	-- DETECTION: only when the hunt BEGINS (not when switching to a louder victim)
	if state ~= ST.Chase then
		detectUntil = now() + MonsterConfig.Detection.Duration
		setFocus(position)
		eventPressure = math.min(1, eventPressure * 2 ^ (-(now() - eventPressureAt) / MonsterConfig.Pressure.EventHalfLife) + MonsterConfig.Pressure.SightingBoost)
		eventPressureAt = now()
		dbg("detected", player.Name)
	end
	local foundSector = SectorGrid.idAt(position)
	if foundSector then
		sectorMemory:markChecked(foundSector, now(), true)
	end
	chase = { player = player, lastHeard = position, lastHeardTime = now() }
	trail = { position }
	target = nil
	pendingInvestigate = nil
	search = nil
	setState(ST.Chase)
end

local function startInvestigate(t: Target)
	target = t
	pendingInvestigate = nil
	search = nil
	setState(ST.Investigate)
end

local function startListening(duration: number, idle: boolean, resume: string)
	listen = { untilTime = now() + duration, idle = idle, resume = resume }
	stopMoving()
	setState(ST.Listening)
end

local function startReturn(avoid: Vector3?)
	chase = nil
	search = nil
	target = nil
	returnGoal = if root then nearestWaypoint(root.Position, avoid, if avoid then 60 else 0) else nil
	setState(ST.Return)
end

local function startAttack(player: Player)
	attack = { player = player, hitAt = now() + T.AttackWindup, recoverAt = now() + T.AttackWindup + T.AttackRecover, done = false }
	stopMoving()
	if root then
		local proot = S.CharacterService:GetRoot(player)
		if proot then
			root.CFrame = CFrame.lookAt(root.Position, Vector3.new(proot.Position.X, root.Position.Y, proot.Position.Z))
		end
	end
	playSound("MonsterAttack")
	setState(ST.Attack)
end

----------------------------------------------------------------------
-- hearing
----------------------------------------------------------------------
local function isOccluded(from: Vector3, to: Vector3): boolean
	local direction = to - from
	if direction.Magnitude < 1 then
		return false
	end
	local result = workspace:Raycast(from, direction, raycastParams)
	return result ~= nil and (result.Position - to).Magnitude > 2.5
end

-- V12 sector hearing (smooth): closer = clearer, and every sector of DETOUR
-- a sound has to travel around shelves / walls makes it weaker. Multiplies
-- the sensitivity that Hearing.strength combines with the real distance.
local function sectorHearingFactor(from: Vector3, to: Vector3, distance: number): number
	local SC = MonsterConfig.Sectors
	local close = 1 + (SC.CloseBonus - 1) * math.clamp(1 - distance / SC.CloseDistance, 0, 1)
	local a, b = SectorGrid.idAt(from), SectorGrid.idAt(to)
	if not a or not b or a == b then
		return close
	end
	local straight = SectorGrid.straightSteps(a, b)
	if straight > SC.MaxBfsSteps then
		return close
	end
	local walk = SectorGrid.walkSteps(a, b, math.min(straight + 6, SC.MaxBfsSteps + 6)) or (straight + 7)
	local detour = math.max(0, walk - straight)
	return close * math.max(SC.MinWallFactor, SC.WallStepFactor ^ detour)
end

local function onNoise(event: any)
	if not active or not root or not head then
		return
	end
	local t = now()
	if t < graceUntil or state == ST.Attack or state == ST.Grab then
		return
	end
	if nearSafeZone(event.position, 6) then
		return -- what happens in the SAFE ZONE stays there: no hearing, no memory, no heat
	end
	-- it listens with its BODY (sensor grilles + chest), not from the head
	-- 17 studs up: rays from up there would clip hanging signs
	local ears = root.Position + Vector3.new(0, 1.5, 0)
	local distance = (event.position - ears).Magnitude
	-- a sound from another room / area reaches it weaker (walls, doors)
	local roomFactor = 1
	local zoneHere, zoneThere = MapLayout.zoneAt(ears), MapLayout.zoneAt(event.position)
	if zoneHere and zoneThere and zoneHere.id ~= zoneThere.id then
		roomFactor = A.RoomTransfer
	end
	local params = {
		maxRadius = MonsterConfig.Hearing.MaxRadius,
		sensitivity = sensitivity() * roomFactor * sectorHearingFactor(ears, event.position, distance),
		occluded = false,
		occlusionMultiplier = MonsterConfig.Hearing.OcclusionMultiplier,
	}
	if chase and event.source == chase.player then
		params.sensitivity *= MonsterConfig.Hearing.ChaseFocusBonus
	end
	if distance > Hearing.radius(event.loudness, params) then
		return -- out of range even without walls: skip the raycast
	end
	params.occluded = isOccluded(ears, event.position)
	local strength = Hearing.strength(event.loudness, distance, params)
	-- what kind of sound is it? person-like sounds keep its full interest,
	-- repetitive / mechanical ones (a freezer, a second noise bomb) fade
	strength *= soundMemory:interest(event.kind, event.position, t)
	if strength < MonsterConfig.Hearing.MinStrength then
		return
	end
	-- it only GUESSES where the sound came from: the farther (and through
	-- walls), the bigger the error. It never learns a player's exact position.
	local errorScale = distance * (if chase and event.source == chase.player then A.ChaseLocalizationError else A.LocalizationError) * (if params.occluded then 1.6 else 1)
	local angle = rng:NextNumber(0, math.pi * 2)
	local heardAt = event.position + Vector3.new(math.cos(angle), 0, math.sin(angle)) * rng:NextNumber(0, errorScale)
	event = { position = heardAt, loudness = event.loudness, source = event.source, kind = event.kind, time = event.time }
	-- 2B: a series of different actions by the same player reads stronger
	local isPersonalKind = event.kind == "Movement" or event.kind == "Body" or event.kind == "Cart" or event.kind == "Interact" or event.kind == "Door"
	if event.source and isPersonalKind then
		strength *= combo:push(event.source, event.kind, t)
	end
	-- 1B: the AREA becomes interesting (the guessed position, never the player)
	local heardSector = SectorGrid.idAt(event.position)
	if heardSector then
		sectorMemory:record(heardSector, event.kind, strength, t)
	end
	if strength >= A.RushStrength then
		eventPressure = math.min(1, eventPressure * 2 ^ (-(t - eventPressureAt) / MonsterConfig.Pressure.EventHalfLife) + MonsterConfig.Pressure.LoudSoundBoost)
		eventPressureAt = t
	end
	dbg(string.format("heard %s strength %.2f sector %s", tostring(event.kind), strength, tostring(heardSector)))
	remember(event.position, strength)
	soundMemory:add(event.position, strength, event.kind, event.source, t, errorScale)
	if event.source then
		lastKnown[event.source :: Player] = { position = event.position, time = t }
	end

	-- chase logic: only sounds produced by a player's body/cart can make it hunt that player
	local source: Player? = event.source
	local isPersonal = event.kind == "Movement" or event.kind == "Body" or event.kind == "Cart" or event.kind == "Interact" or event.kind == "Hide" or event.kind == "Door"
	local threatValue = 0
	if source and isPersonal then
		local entry = threat[source] or { value = 0, time = t }
		local weight = if event.kind == "Cart" then 0.8 elseif event.kind == "Door" then 0.6 else 1
		entry.value = Hearing.accumulate(entry.value, t - entry.time, A.ThreatDecay * pm("interestLoss"), strength * A.ThreatGain * weight)
		entry.time = t
		threat[source] = entry
		threatValue = entry.value
	end

	if state == ST.Chase and chase then
		if source == chase.player then
			chase.lastHeard = event.position
			chase.lastHeardTime = t
			table.insert(trail, event.position)
			if #trail > 8 then
				table.remove(trail, 1)
			end
			setFocus(event.position)
		elseif source and isPersonal and threatValue > ((threat[chase.player] and threat[chase.player].value) or 0) * 1.3 then
			startChase(source, event.position) -- a louder victim
		end
		return
	end

	if source and isPersonal and (strength >= A.InstantChaseStrength or threatValue >= chaseThreshold()) then
		startChase(source, event.position)
		return
	end

	-- faint but real: SUSPICIOUS (turn, creep a few steps, listen) - only
	-- from calm states, so it never interrupts a hunt
	if strength >= A.InvestigateThreshold and strength < A.SuspiciousMax and (state == ST.Patrol or state == ST.Idle or state == ST.Return) then
		suspect = { position = event.position, untilTime = t + rng:NextNumber(4, 6), stepsUntil = t + rng:NextNumber(1.2, 2) }
		setFocus(event.position)
		stopMoving()
		setState(ST.Suspicious)
		return
	end
	if state == ST.Suspicious and strength >= A.InvestigateThreshold then
		-- a second sound while suspicious: now it goes to check
		suspect = nil
		startInvestigate({ position = event.position, strength = strength, time = t, source = source, rush = strength >= A.RushStrength * pm("rush") })
		return
	end
	if strength >= A.InvestigateThreshold then
		local candidate: Target = { position = event.position, strength = strength, time = t, source = source }
		setFocus(event.position)
		if strength >= A.RushStrength * pm("rush") and state ~= ST.Recover then
			-- a very loud sound: no hesitation, it sprints to where it came from
			candidate.rush = true
			if state ~= ST.Investigate or not target or strength >= target.strength * 0.7 then
				startInvestigate(candidate)
				playSound("MonsterGrowl", 1.2)
			end
			return
		end
		if state == ST.Patrol or state == ST.Return or state == ST.Idle then
			pendingInvestigate = candidate
			startListening(rng:NextNumber(T.ListenDuration[1], T.ListenDuration[2]) * pm("listen"), false, ST.Investigate)
		elseif state == ST.Listening then
			if not pendingInvestigate or strength >= pendingInvestigate.strength then
				pendingInvestigate = candidate
			end
			if listen then
				listen.resume = ST.Investigate
			end
		elseif state == ST.Investigate then
			if not target or strength >= target.strength * 0.7 or t - target.time > 3 then
				target = candidate
			end
		elseif state == ST.Searching or state == ST.LosingTarget then
			startInvestigate(candidate)
		end
	end
end

----------------------------------------------------------------------
-- contact (touch) detection - the creature can feel what it bumps into
----------------------------------------------------------------------
-- Fair contact: the claws must actually reach - no catching through a wall,
-- a gondola or a freezer (distance alone let it grab players behind thin
-- partition walls). A ray from its chest to the player's torso has to be clear.
local function canStrike(proot: BasePart): boolean
	if not root then
		return false
	end
	local from = root.Position + Vector3.new(0, 2, 0)
	local to = proot.Position
	local direction = to - from
	if direction.Magnitude < 0.5 then
		return true
	end
	local hit = workspace:Raycast(from, direction, raycastParams)
	return hit == nil or (hit.Position - to).Magnitude < 1.2
end

local function checkContact(): boolean
	if not root or now() < attackCooldownUntil then
		return false
	end
	if state == ST.Recover or state == ST.Grab then
		return false
	end
	local range = if state == ST.Patrol or state == ST.Listening or state == ST.Return or state == ST.Idle then MonsterConfig.Attack.PatrolBumpRange else MonsterConfig.Attack.Range
	for _, player in S.GameManager:GetAlivePlayers() do
		if player:GetAttribute("Hidden") or S.HealthManager:IsInvulnerable(player) or S.RoundManager:IsInSafeZone(player) then
			continue -- the exit zone during evacuation is safe
		end
		local proot = S.CharacterService:GetRoot(player)
		if proot then
			local d = horizontalDistance(proot.Position, root.Position)
			if d <= range and math.abs(proot.Position.Y - root.Position.Y) < 9 and canStrike(proot) then
				startAttack(player)
				return true
			end
		end
	end
	return false
end

----------------------------------------------------------------------
-- state updates
----------------------------------------------------------------------
local function updateSuspicious()
	if not suspect or not root then
		setState(ST.Patrol)
		return
	end
	local t = now()
	if t >= suspect.untilTime then
		suspect = nil
		setState(ST.Patrol) -- nothing more: back to the tour
		return
	end
	-- first turn toward the sound, then creep a few steps, then freeze
	local look = flat(suspect.position - root.Position)
	if t < suspect.stepsUntil then
		if look.Magnitude > 1 then
			root.CFrame = root.CFrame:Lerp(CFrame.lookAt(root.Position, root.Position + look), 0.15)
		end
	elseif t < suspect.stepsUntil + 1.8 then
		moveTo(suspect.position, T.PathRecomputeDefault, 6)
	else
		stopMoving()
	end
end

local function updatePatrol()
	if now() >= nextIdleListen then
		nextIdleListen = now() + rng:NextNumber(T.IdleListenEvery[1], T.IdleListenEvery[2])
		startListening(rng:NextNumber(T.IdleListenDuration[1], T.IdleListenDuration[2]), true, ST.Patrol)
		return
	end
	if not patrolGoal then
		patrolGoal = pickPatrolGoal()
	end
	local status = moveTo(patrolGoal :: Vector3, T.PathRecomputeDefault, 6)
	if status == "arrived" and rng:NextNumber() < B.IdleChance * pm("idle") then
		-- pause at the patrol point: breathing, sniffing (it hears better when still)
		patrolGoal = nil
		idleUntil = now() + rng:NextNumber(B.IdleDuration[1], B.IdleDuration[2])
		stopMoving()
		setState(ST.Idle)
	elseif status ~= "moving" then
		patrolGoal = pickPatrolGoal()
	end
end

local finishLosingTarget: () -> () -- forward declaration (defined after loseTarget)

local function updateLosingTarget()
	if not losing then
		startReturn(nil)
		return
	end
	local status = moveTo(losing.guess, T.PathRecomputeDefault, 5)
	if now() >= losing.untilTime or status ~= "moving" then
		finishLosingTarget()
	end
end

local function updateIdle()
	if now() >= idleUntil then
		setState(ST.Patrol)
	end
end

local function updateRecover()
	if now() >= recoverUntil then
		startReturn(lastAttackPosition)
	end
end

local function updateListening()
	if not listen or not root then
		setState(ST.Patrol)
		return
	end
	-- slowly turn toward the sound it is focusing on
	if pendingInvestigate then
		local look = flat(pendingInvestigate.position - root.Position)
		if look.Magnitude > 1 then
			local desired = CFrame.lookAt(root.Position, root.Position + look)
			root.CFrame = root.CFrame:Lerp(desired, 0.18)
		end
	end
	if now() >= listen.untilTime then
		local resume = listen.resume
		listen = nil
		if resume == ST.Investigate and pendingInvestigate then
			startInvestigate(pendingInvestigate)
		else
			setState(ST.Patrol)
		end
	end
end

local function updateInvestigate()
	if not target then
		startReturn(nil)
		return
	end
	local status = moveTo(target.position, T.PathRecomputeDefault, 5)
	if status == "arrived" then
		beginSearch(target.position)
	elseif status == "failed" then
		beginSearch(if root then root.Position else target.position)
	end
end

local function finishSearchFruitless(center: Vector3)
	soundMemory:markFailed(center, now())
	local id = SectorGrid.idAt(center)
	if id then
		sectorMemory:markChecked(id, now(), false) -- 1B: don't re-check it without new evidence
	end
	continueHunt(center)
end

local function updateSearching()
	if not search or not root then
		startReturn(nil)
		return
	end
	if now() >= search.endsAt then
		-- nothing found: remember the corner so it is not searched again soon
		finishSearchFruitless(search.center)
		return
	end
	local point = search.points[search.index]
	if not point then
		-- every place checked early: move on instead of idling in the sector
		finishSearchFruitless(search.center)
		return
	end
	local status = moveTo(point, T.PathRecomputeDefault, 4)
	if status ~= "moving" then
		search.index += 1
		-- a quick look down the neighbouring aisle (head turn, short listen)
		if status == "arrived" and rng:NextNumber() < 0.3 then
			local nextPoint = search.points[search.index]
			if nextPoint then
				setFocus(nextPoint)
			end
			startListening(rng:NextNumber(0.6, 1.2), false, ST.Searching)
		end
	end
end

-- Lost the chased player: guess where the sound trail was heading (fair - it
-- only uses positions it HEARD), then either search there or wait in ambush.
local function loseTarget(last: Vector3)
	-- 3B/6B: if it SAW the player recently, estimate direction + speed from the
	-- last legal sightings; the search reaches farther the longer it has been
	local victim = if chase then chase.player else nil
	local seen = if victim then sightings[victim] else nil
	lostSteps = nil
	if seen and #seen >= 2 then
		local newest = seen[#seen]
		local oldest = seen[1]
		local span = newest.time - oldest.time
		if span > 0.15 and span <= MonsterConfig.Vision.SightingMemory * 1.5 then
			local velocity = flat(newest.position - oldest.position) / span
			local speed = math.min(velocity.Magnitude, MonsterConfig.Lost.MaxSpeedEstimate)
			local since = now() - newest.time
			lostSteps = math.clamp(math.ceil(speed * (since + 2) / MonsterConfig.Sectors.Size), MonsterConfig.Lost.MinSteps, MonsterConfig.Lost.MaxSteps)
			if speed > 2 then
				trail = { newest.position - velocity.Unit * 4, newest.position } -- direction for the guess below
				last = newest.position
			end
		end
	end
	chase = nil
	local guess = last
	if #trail >= 2 then
		local direction = flat(trail[#trail] - trail[math.max(1, #trail - 3)])
		if direction.Magnitude > 2 then
			guess = last + direction.Unit * B.TrailLead
		end
	end
	lostHeading = if #trail >= 2 then flat(trail[#trail] - trail[math.max(1, #trail - 3)]) else nil
	trail = {}
	-- LOSING_TARGET: a short beat where it slows down and walks to its guess
	losing = { guess = guess, untilTime = now() + rng:NextNumber(B.LosingDuration[1], B.LosingDuration[2]) }
	setFocus(guess)
	setState(ST.LosingTarget)
end

finishLosingTarget = function()
	local guess = if losing then losing.guess else (if root then root.Position else Vector3.zero)
	losing = nil
	if rng:NextNumber() < B.AmbushChance then
		-- ambush: stand still near the last sound with heightened hearing
		pendingInvestigate = { position = guess, strength = 0.05, time = now(), source = nil }
		startListening(rng:NextNumber(B.AmbushDuration[1], B.AmbushDuration[2]), false, ST.Investigate)
		setFocus(guess)
	else
		-- AGGRESSIVE SEARCH of the sectors the player could have reached in
		-- the time since it was last heard, toward where they were heading
		beginSearch(guess, lostHeading, lostSteps)
	end
	lostHeading = nil
	lostSteps = nil
end

local function updateChase()
	if not chase then
		startReturn(nil)
		return
	end
	local victim = chase.player
	if not victim.Parent or not S.GameManager:IsPlayerActive(victim) then
		loseTarget(chase.lastHeard)
		return
	end
	if S.RoundManager:IsInSafeZone(victim) then
		-- the victim reached the SAFE ZONE by the exit: it gives up and turns away
		chase = nil
		startReturn(MapLayout.ExitCenter)
		return
	end
	if now() - chase.lastHeardTime > T.ChaseLoseTargetAfter then
		loseTarget(chase.lastHeard)
		return
	end
	local status = moveTo(chase.lastHeard, T.PathRecomputeChase, 3, 9)
	if status == "arrived" then
		-- reached the last sound: if nothing new for a moment, start searching
		if now() - chase.lastHeardTime > 1.4 then
			loseTarget(chase.lastHeard)
		end
	elseif status == "failed" then
		loseTarget(chase.lastHeard)
	end
end

local function updateAttack()
	if not attack or not root then
		startReturn(nil)
		return
	end
	local t = now()
	if not attack.done and t >= attack.hitAt then
		attack.done = true
		local victim = attack.player
		local proot = S.CharacterService:GetRoot(victim)
		if proot and S.GameManager:IsPlayerActive(victim) and not victim:GetAttribute("Hidden") then
			if horizontalDistance(proot.Position, root.Position) <= MonsterConfig.Attack.HitRange and canStrike(proot) then
				S.HealthManager:Damage(victim, "Monster", root.Position)
				lastAttackPosition = proot.Position
				if not victim:GetAttribute("Alive") then
					-- final capture: hold the pose over the victim for the cinematic
					grabUntil = now() + 2.6
					root.CFrame = CFrame.lookAt(root.Position, Vector3.new(proot.Position.X, root.Position.Y, proot.Position.Z))
					attack = nil
					setState(ST.Grab)
					playSound("MonsterScreech", 0.8)
					return
				end
			end
		end
	end
	if t >= attack.recoverAt then
		local where = lastAttackPosition or root.Position
		attack = nil
		attackCooldownUntil = now() + T.RetreatAfterAttack
		-- fairness: after a hit it backs off and forgets the victim for a moment
		for player in threat do
			threat[player] = nil
		end
		lastAttackPosition = where
		recoverUntil = now() + B.RecoverDuration
		setState(ST.Recover)
	end
end

local function updateReturn()
	if not returnGoal then
		setState(ST.Patrol)
		return
	end
	local status = moveTo(returnGoal :: Vector3, T.PathRecomputeDefault, 6)
	if status ~= "moving" then
		returnGoal = nil
		patrolGoal = nil
		setState(ST.Patrol)
	end
end

local function updateSounds()
	if not root then
		return
	end
	local moved = horizontalDistance(root.Position, lastPosition)
	lastPosition = root.Position
	distanceSinceStep += moved
	-- one sound per planted foot of the client animation (MonsterConfig.Gait)
	local stride = MonsterConfig.stepDistance(state == ST.Chase)
	if distanceSinceStep >= stride then
		distanceSinceStep = 0
		playSound("MonsterStep", if state == ST.Chase then 1.2 else 0.8)
	end
	local t = now()
	if t >= nextClick and state ~= ST.Attack then
		nextClick = t + (if state == ST.Chase then rng:NextNumber(0.6, 1.2) elseif state == ST.Listening or state == ST.Searching then rng:NextNumber(1.2, 2.4) else rng:NextNumber(2.5, 5))
		playSound("MonsterClick", if state == ST.Chase then 1.2 else 0.9)
	end
	if t >= nextGrowl then
		nextGrowl = t + rng:NextNumber(9, 20)
		if state ~= ST.Attack then
			playSound("MonsterGrowl")
		end
	end
end

continueHunt = function(from: Vector3)
	search, target, pendingInvestigate = nil, nil, nil
	local goal: Vector3? = nil
	local cell = SectorGrid.nearestWalkable(from)
	if cell then
		local here = if root then SectorGrid.idAt(root.Position) else nil
		local options = SectorGrid.reachable(cell.id, 2, 4)
		for _ = 1, 8 do
			if #options == 0 then
				break
			end
			local pick = options[rng:NextInteger(1, #options)].cell
			local spot = pick.spots[rng:NextInteger(1, #pick.spots)]
			if pick.id ~= here and not inSealedArea(spot) and not soundMemory:recentlyFailed(spot, now()) then
				goal = spot
				break
			end
		end
	end
	if goal then
		returnGoal = nil
		patrolGoal = goal
		setState(ST.Patrol) -- aggressive / calm pace comes from the shift phase
	else
		startReturn(nil)
	end
end

----------------------------------------------------------------------
-- VISION (legal sightings): distance, field of view, a clear line from the
-- chest to the player's torso or head. Runs every Vision.CheckInterval.
-- A sighting is the ONLY way it gets a player's real position; it never
-- reads a hidden player's HumanoidRootPart.
----------------------------------------------------------------------
local visionParams = RaycastParams.new()
visionParams.FilterType = Enum.RaycastFilterType.Exclude

local function canSee(player: Player, eye: Vector3, look: Vector3): (boolean, Vector3?)
	local character = player.Character
	local proot = S.CharacterService:GetRoot(player)
	if not character or not proot then
		return false, nil
	end
	local V = MonsterConfig.Vision
	local range = V.Range
	if modifiers.powerOut then
		range = if player:GetAttribute("Flashlight") == true then V.FlashlightRange else V.DarkRange
	end
	local offset = proot.Position - eye
	local distance = offset.Magnitude
	if distance > range then
		return false, nil
	end
	local flatOffset = flat(offset)
	if flatOffset.Magnitude > 2 and flat(look).Magnitude > 0.1 then
		local cosAngle = flatOffset.Unit:Dot(flat(look).Unit)
		if cosAngle < math.cos(math.rad(V.FieldOfView / 2)) then
			return false, nil
		end
	end
	-- obstacles: the monster, carts and products never block; other players do not either
	local ignore: { Instance } = { monster :: Instance }
	for _, name in { "Carts", "ActiveProducts", "Pickups", "Batteries" } do
		local f = workspace:FindFirstChild(name)
		if f then
			table.insert(ignore, f)
		end
	end
	for _, p in Players:GetPlayers() do
		if p.Character and p ~= player then
			table.insert(ignore, p.Character)
		end
	end
	visionParams.FilterDescendantsInstances = ignore
	local headPart = character:FindFirstChild("Head")
	for _, targetPart in { proot, headPart } do
		if targetPart and targetPart:IsA("BasePart") then
			local hit = workspace:Raycast(eye, targetPart.Position - eye, visionParams)
			if hit and hit.Instance:IsDescendantOf(character) then
				return true, proot.Position
			end
		end
	end
	return false, nil
end

local function updateVision(dt: number)
	if not root or now() < graceUntil then
		return
	end
	local V = MonsterConfig.Vision
	local eye = root.Position + Vector3.new(0, V.EyeHeight, 0)
	local look = root.CFrame.LookVector
	local t = now()
	for _, player in S.GameManager:GetAlivePlayers() do
		if S.RoundManager:IsInSafeZone(player) or S.HealthManager:IsInvulnerable(player) then
			visibleFor[player] = nil
			continue
		end
		local visible, position = canSee(player, eye, look)
		if not visible or not position then
			visibleFor[player] = nil
			continue
		end
		visibleFor[player] = (visibleFor[player] or 0) + dt
		if (visibleFor[player] :: number) < V.ConfirmTime then
			continue -- a glimpse is not a sighting
		end
		-- CONFIRMED sighting: remember it (per player), then decide once
		local list = sightings[player] or {}
		table.insert(list, { position = position, time = t })
		while #list > 0 and t - list[1].time > V.SightingMemory do
			table.remove(list, 1)
		end
		sightings[player] = list
		local id = SectorGrid.idAt(position)
		if id then
			sectorMemory:recordSighting(id, t)
		end
		lastKnown[player] = { position = position, time = t }
		if state == ST.Attack or state == ST.Grab or state == ST.Recover then
			continue
		end
		if chase and chase.player == player then
			-- visible target: follow its REAL position while it stays in view
			chase.lastHeard = position
			chase.lastHeardTime = t
			table.insert(trail, position)
			if #trail > 8 then
				table.remove(trail, 1)
			end
			setFocus(position)
		elseif not chase or (chase and t - chase.lastHeardTime > 1.5) then
			-- no hunt yet, or the current target went quiet: this one is seen now
			dbg("sighting", player.Name, "-> chase")
			startChase(player, position)
		end
	end
end

-- 4B: the character value. Shift progress is read from the round's OWN
-- clock (MatchState TimeLeft / DayTime), no second timer.
local function updatePressure(dt: number)
	local P = MonsterConfig.Pressure
	local dayTime = tonumber(MatchState.get("DayTime")) or 0
	local timeLeft = tonumber(MatchState.get("TimeLeft")) or 0
	local progress = if dayTime > 0 then math.clamp(1 - timeLeft / dayTime, 0, 1) else 0
	local events = eventPressure * 2 ^ (-(now() - eventPressureAt) / P.EventHalfLife)
	local targetValue = math.clamp(P.Base + P.ProgressWeight * progress + (if modifiers.lit then 0 else P.DarkBonus) + events, 0, 1)
	pressure += (targetValue - pressure) * math.clamp(dt * P.Smoothing, 0, 1)
	if monster then
		local mode = if pressure >= P.AggressiveAbove then "Aggressive" elseif pressure >= P.CalmBelow then "Alert" else "Calm"
		if monster:GetAttribute("Mood") ~= mode then
			monster:SetAttribute("Mood", mode)
			-- the animator reads PatrolMode: aggressive pace from "alert" up
			monster:SetAttribute("PatrolMode", if mode == "Calm" then "Calm" else "Aggressive")
			dbg("character:", mode)
		end
	end
end

local function think()
	if not active or not root or not humanoid then
		return
	end
	if root.Position.Y < -50 then
		-- fell out of the world: put it back on a waypoint
		local list = activeWaypoints()
		local wp = list[rng:NextInteger(1, #list)].position
		local model = monster :: Model
		model:PivotTo(CFrame.new(wp + Vector3.new(0, 5, 0)))
	end
	if state ~= ST.Attack and state ~= ST.Grab and now() >= graceUntil then
		if checkContact() then
			return
		end
	end
	sectorVisited[sectorOf(root.Position)] = now() -- patrol tour bookkeeping
	local hereSector = SectorGrid.idAt(root.Position)
	if hereSector then
		sectorMemory:markVisited(hereSector, now())
	end
	updatePressure(T.ThinkRate)
	if now() - lastVisionAt >= MonsterConfig.Vision.CheckInterval then
		local elapsed = now() - lastVisionAt
		lastVisionAt = now()
		updateVision(math.min(elapsed, 0.5))
	end
	if (root.Position - progressPos).Magnitude > 4 or not MOVING_STATES[state] then
		progressPos = root.Position
		progressTime = now()
	end
	-- watchdog: no state may last forever (dead ends, unreachable goals)
	local limit = B.MaxStateTime[state]
	if limit and now() - stateSince > limit and state ~= ST.Patrol then
		warn("[MonsterAI] watchdog: " .. state .. " lasted too long, returning to patrol")
		search, target, pendingInvestigate, listen, losing = nil, nil, nil, nil, nil
		if chase then
			chase = nil
		end
		startReturn(nil)
		return
	end
	if state == ST.Grab then
		stopMoving()
		if now() >= grabUntil then
			recoverUntil = now() + B.RecoverDuration
			attackCooldownUntil = now() + T.RetreatAfterAttack
			setState(ST.Recover)
		end
	elseif state == ST.LosingTarget then
		updateLosingTarget()
	elseif state == ST.Idle then
		updateIdle()
	elseif state == ST.Recover then
		updateRecover()
	elseif state == ST.Patrol then
		updatePatrol()
	elseif state == ST.Suspicious then
		updateSuspicious()
	elseif state == ST.Listening then
		updateListening()
	elseif state == ST.Investigate then
		updateInvestigate()
	elseif state == ST.Searching then
		updateSearching()
	elseif state == ST.Chase then
		updateChase()
	elseif state == ST.Attack then
		updateAttack()
	elseif state == ST.Return then
		updateReturn()
	end
	-- keep speed in sync (modifiers may change mid-state); a rush = investigate at a run
	local speedState = if state == ST.Investigate and target and target.rush then "RUSH" else state
	local desired = MonsterConfig.speedFor(speedState, day, speedMultiplier())
	if state == ST.Chase and now() < detectUntil then
		desired = MonsterConfig.Detection.SpeedDuring -- it noticed you: a beat, then the run
	end
	if math.abs(humanoid.WalkSpeed - desired) > 0.05 then
		humanoid.WalkSpeed = desired
	end
	updateSounds()
end

----------------------------------------------------------------------
-- public API
----------------------------------------------------------------------
function MonsterAI:Init(services)
	-- V12: the 25-stud sector grid (hearing, search, patrol pacing)
	local okGrid, gridErr = pcall(SectorGrid.build)
	if not okGrid then
		warn("[MonsterAI] sector grid failed, falling back to plain hearing: " .. tostring(gridErr))
	end
	S = services
end

function MonsterAI:Start()
	folder = workspace:FindFirstChild("Monster") :: Folder?
	if not folder then
		local f = Instance.new("Folder")
		f.Name = "Monster"
		f.Parent = workspace
		folder = f
	end
	S.NoiseManager.Heard:Connect(onNoise)
	path = PathfindingService:CreatePath({
		AgentRadius = MonsterConfig.Path.AgentRadius,
		AgentHeight = MonsterConfig.Path.AgentHeight,
		AgentCanJump = MonsterConfig.Path.AgentCanJump,
		AgentCanClimb = false,
		WaypointSpacing = MonsterConfig.Path.WaypointSpacing,
	})
	-- a cart / door / shutter moved into the planned route: re-plan once
	-- (throttled; a stale result is ignored by pathToken in computePath)
	local lastBlocked = 0
	;(path :: Path).Blocked:Connect(function(blockedIndex: number)
		if active and pathGoal and blockedIndex >= waypointIndex and os.clock() - lastBlocked > 0.6 then
			lastBlocked = os.clock()
			dbg("path blocked ahead at waypoint", blockedIndex, "- re-planning")
			computePath(pathGoal :: Vector3)
		end
	end)
end

function MonsterAI:Spawn(dayNumber: number, difficultyPreset: any, avoidPositions: { Vector3 }?)
	self:Despawn()
	day = dayNumber
	difficulty = difficultyPreset
	modifiers.frenzy = false
	modifiers.powerOut = false
	modifiers.restless = false
	modifiers.lit = false
	-- choose the spawn farthest from the players
	refreshActiveWaypoints()
	local spawns = {}
	for _, cf in S.Layout.monsterSpawns do
		if not inSealedArea(cf.Position) then
			table.insert(spawns, cf)
		end
	end
	if #spawns == 0 then
		spawns = S.Layout.monsterSpawns
	end
	local best, bestScore = spawns[1], -math.huge
	for _, cf in spawns do
		local score = rng:NextNumber(0, 40)
		for _, p in avoidPositions or {} do
			score += math.min((cf.Position - p).Magnitude, 600)
		end
		if score > bestScore then
			best, bestScore = cf, score
		end
	end
	local spawnCF = CFrame.new(best.Position.X, -MonsterBuilder.Metrics.FloorOffset + 0.3, best.Position.Z) -- root height from the rig metrics
	monster = MonsterBuilder.build(folder :: Folder, spawnCF)
	local model = monster :: Model
	humanoid = model:FindFirstChildOfClass("Humanoid")
	root = model:FindFirstChild("HumanoidRootPart") :: BasePart
	head = model:FindFirstChild("Head") :: BasePart
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			d.CollisionGroup = "Monster"
		end
	end
	model:SetAttribute("Day", day)
	pcall(function()
		(root :: BasePart):SetNetworkOwner(nil)
	end)
	refreshIgnoreList()
	breathSound = AudioPlayer.create("MonsterBreath", head)
	if breathSound then
		breathSound:Play()
	end
	-- reset brain
	memory = {}
	soundMemory = SoundMemory.new(MonsterConfig.SoundKinds, {
		size = T.MemorySize,
		duration = T.MemoryDuration * adv("memoryDuration", 1),
		habituationStep = adv("habituation", 0.7), -- Nightmare: learns decoys faster
	})
	threat = {}
	heat = {}
	trail = {}
	suspect = nil
	sectorVisited = {}
	lastKnown = {}
	sectorMemory = SectorMemory.new(MonsterConfig.Memory)
	combo = NoiseCombo.new(MonsterConfig.Combo)
	sightings, visibleFor = {}, {}
	pressure, eventPressure, eventPressureAt, farMode = 0, 0, 0, false
	lastVisionAt, detectUntil = 0, 0
	target, pendingInvestigate, chase, search, attack, listen = nil, nil, nil, nil, nil, nil
	patrolGoal, returnGoal = nil, nil
	state = ""
	setState(ST.Patrol)
	graceUntil = now() + GameConfig.MonsterGraceSeconds
	attackCooldownUntil = graceUntil
	nextIdleListen = now() + rng:NextNumber(T.IdleListenEvery[1], T.IdleListenEvery[2])
	lastPosition = (root :: BasePart).Position
	lastProgressPos = lastPosition
	progressPos = lastPosition
	progressTime = now()
	lastProgressTime = now()
	active = true
	local accumulator = 0
	thinkConnection = RunService.Heartbeat:Connect(function(dt)
		accumulator += dt
		if accumulator >= T.ThinkRate then
			accumulator = 0
			local ok, err = pcall(think)
			if not ok then
				warn("[MonsterAI] think error: " .. tostring(err))
			end
		end
	end)
	-- refresh raycast ignore list periodically (characters respawn). One loop
	-- per spawn: the life token ends it even if Despawn+Spawn happen within 3 s
	lifeToken += 1
	local myLife = lifeToken
	task.spawn(function()
		while active and lifeToken == myLife do
			task.wait(3)
			if active and lifeToken == myLife then
				refreshIgnoreList()
			end
		end
	end)
end

function MonsterAI:Despawn()
	active = false
	lifeToken += 1
	pathToken += 1
	if thinkConnection then
		thinkConnection:Disconnect()
		thinkConnection = nil
	end
	if monster then
		monster:Destroy()
		monster = nil
	end
	humanoid, root, head, breathSound = nil, nil, nil, nil
	waypoints = {}
	pathGoal = nil
	computing = false
end

function MonsterAI:SetModifier(name: string, value: boolean)
	(modifiers :: any)[name] = value
	if name == "lit" and monster then
		-- CALM PATROL while the store is lit, AGGRESSIVE PATROL afterwards
		monster:SetAttribute("PatrolMode", if value then "Calm" else "Aggressive")
	end
end

function MonsterAI:GetPosition(): Vector3?
	return if root then root.Position else nil
end

-- debug / tests: shorten or skip the start-of-day grace period
function MonsterAI:SetGrace(seconds: number)
	graceUntil = now() + seconds
	attackCooldownUntil = graceUntil
end

-- debug / tests -----------------------------------------------------------
function MonsterAI:Debug(): any
	local hottest, hottestValue = nil, 0
	for zoneId in heat do
		local value = heatOf(zoneId)
		if value > hottestValue then
			hottest, hottestValue = zoneId, value
		end
	end
	return {
		state = state,
		hottestZone = hottest,
		memorySectors = sectorMemory.count,
		pressure = math.floor(pressure * 100) / 100,
		farMode = farMode,
		searchPoints = if search then #search.points else 0,
		sector = if root then SectorGrid.idAt(root.Position) else nil,
		firstSearchPoint = if search then search.points[search.index] else nil,
		sensitivity = sensitivity(),
		chasing = chase ~= nil,
		stuckFor = if active then now() - progressTime else 0,
		profile = profileName,
		memories = #soundMemory.entries,
		failedSearches = #soundMemory.failed,
		bestMemory = (function()
			local b = soundMemory:best(now())
			return if b then { position = b.position, level = soundMemory:level(b, now()), kind = b.kind } else nil
		end)(),
		target = if target then target.position else nil,
		position = if root then root.Position else nil,
		sectorsVisited = (function()
			local n = 0
			for _ in sectorVisited do
				n += 1
			end
			return n
		end)(),
	}
end

-- personality for the next shifts (MonsterConfig.Profiles)
function MonsterAI:SetProfile(name: string)
	local p = MonsterConfig.Profiles[name]
	if p then
		profileName, profile = name, p
		if monster then
			monster:SetAttribute("Profile", name)
		end
	end
end

function MonsterAI:GetProfile(): string
	return profileName
end

-- safe recovery: stuck for a long time -> put it on the nearest free patrol
-- waypoint (away from players) and restart the tour
-- Recovery for a creature that stopped making progress (DiagnosticsService).
-- V12 rule: NO teleporting for navigation - it drops its stale path and walks
-- to another reachable sector instead (the sector graph only links sectors a
-- body can really travel between).
function MonsterAI:Unstick(): boolean
	if not active or not root or not monster then
		return false
	end
	stopMoving()
	search, target, pendingInvestigate, listen, losing, suspect, chase = nil, nil, nil, nil, nil, nil, nil
	directCache = nil
	pathFailed = false
	fallbackUsed = false
	stuckCount = 0
	progressPos = root.Position
	progressTime = now()
	local cell = SectorGrid.nearestWalkable(root.Position)
	if cell then
		local options = SectorGrid.reachable(cell.id, 1, 3)
		if #options > 0 then
			local pick = options[rng:NextInteger(1, #options)].cell
			patrolGoal = pick.spots[rng:NextInteger(1, #pick.spots)]
			returnGoal = nil
			setState(ST.Patrol)
			return true
		end
	end
	patrolGoal = nil
	startReturn(nil)
	return true
end

-- tests / diagnostics: the next patrol goal it would pick (marks it visited
-- like arriving there would, so repeated calls walk the tour)
function MonsterAI:DebugPatrolGoal(): Vector3
	local goal = pickPatrolGoal()
	sectorVisited[sectorOf(goal)] = now()
	if root then
		root.CFrame = CFrame.new(goal + Vector3.new(0, 5, 0))
	end
	return goal
end

function MonsterAI:ForceState(name: string)
	state = ""
	if name == ST.Idle then
		idleUntil = now() + 60
	end
	setState(name)
end

function MonsterAI:Step()
	think()
end

function MonsterAI:GetState(): string
	return state
end

function MonsterAI:IsActive(): boolean
	return active
end

-- Forget a player entirely (disconnect, death)
function MonsterAI:ForgetPlayer(player: Player)
	lastKnown[player] = nil
	threat[player] = nil
	sightings[player] = nil
	visibleFor[player] = nil
	combo:forget(player)
	if chase and chase.player == player then
		local last = chase.lastHeard
		chase = nil
		if active then
			beginSearch(last)
		end
	end
end

return MonsterAI
