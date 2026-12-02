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
local search: { center: Vector3, points: { Vector3 }, index: number, endsAt: number, hideSpots: { Model }, checking: Model?, checkUntil: number }? = nil
local attack: { player: Player, hitAt: number, recoverAt: number, done: boolean }? = nil
local listen: { untilTime: number, idle: boolean, resume: string }? = nil
local patrolGoal: Vector3? = nil
local returnGoal: Vector3? = nil
local nextIdleListen = 0
local heat: { [string]: { value: number, time: number, position: Vector3 } } = {} -- zone memory
local suspicious: { [Model]: number } = {} -- hiding spots it heard someone use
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
	if modifiers.lit and (state == ST.Patrol or state == ST.Return) then
		m *= MonsterConfig.Phase.LitPatrolSpeed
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
		s *= MonsterConfig.Hearing.PowerOutageBonus
	end
	if modifiers.lit then
		s *= MonsterConfig.Phase.LitHearing
	end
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
	return chaseThresholdBase() * pm("chaseThreshold") * (if modifiers.lit then MonsterConfig.Phase.LitChaseThreshold else 1)
end

local function playSound(key: string, volume: number?)
	if head then
		AudioPlayer.play(key, head, volume)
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

-- Moves toward goal. Returns "moving" | "arrived" | "failed"
local function moveTo(goal: Vector3, recompute: number, arriveDistance: number?, goalShift: number?): string
	if not root or not humanoid then
		return "failed"
	end
	local reach = arriveDistance or 4.5
	if horizontalDistance(root.Position, goal) <= reach and math.abs(root.Position.Y - goal.Y) < 10 then
		return "arrived"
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
	-- stuck detection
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
		humanoid:MoveTo(root.Position + Vector3.new(rng:NextNumber(-6, 6), 0, rng:NextNumber(-6, 6)))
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

local function pickPatrolGoal(): Vector3
	local position = if root then root.Position else Vector3.zero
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

local function beginSearch(center: Vector3)
	-- expanding rings around the guess, pushed ahead along the direction the
	-- source was moving (only when it HEARD it move)
	local count = rng:NextInteger(T.SearchPointCount[1], T.SearchPointCount[2])
	local direction: Vector3? = nil
	for _, e in soundMemory.entries do
		if e.direction and (e.position - center).Magnitude < 30 and now() - e.time < 12 then
			direction = e.direction
			break
		end
	end
	local points = SoundMemory.searchPoints(center, count, T.SearchRadius * adv("searchRadius", 1), direction, rng)
	-- hiding spots near the sound are suspicious
	local spots = {}
	local chance = (MonsterConfig.HideSpotCheckChance + MonsterConfig.HideSpotCheckChancePerDay * (day - 1) + (aggression() - 1) * 0.4) * pm("hideChecks")
	for _, spot in S.HidingManager:SpotsNear(center, MonsterConfig.HideSpotCheckRadius) do
		local heardAt = suspicious[spot]
		if heardAt and now() - heardAt < MonsterConfig.Hearing.SuspicionMemory then
			table.insert(spots, 1, spot) -- it HEARD someone get in there: check it first
		elseif rng:NextNumber() < chance then
			table.insert(spots, spot)
		end
	end
	setFocus(center)
	search = {
		center = center,
		points = points,
		index = 1,
		endsAt = now() + rng:NextNumber(T.SearchDuration[1], T.SearchDuration[2]) * aggression() * pm("search") * adv("searchDuration", 1),
		hideSpots = spots,
		checking = nil,
		checkUntil = 0,
	}
	setState(ST.Searching)
end

local function startChase(player: Player, position: Vector3)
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
	local distance = (event.position - head.Position).Magnitude
	-- a sound from another room / area reaches it weaker (walls, doors)
	local roomFactor = 1
	local zoneHere, zoneThere = MapLayout.zoneAt(head.Position), MapLayout.zoneAt(event.position)
	if zoneHere and zoneThere and zoneHere.id ~= zoneThere.id then
		roomFactor = A.RoomTransfer
	end
	local params = {
		maxRadius = MonsterConfig.Hearing.MaxRadius,
		sensitivity = sensitivity() * roomFactor,
		occluded = false,
		occlusionMultiplier = MonsterConfig.Hearing.OcclusionMultiplier,
	}
	if chase and event.source == chase.player then
		params.sensitivity *= MonsterConfig.Hearing.ChaseFocusBonus
	end
	if distance > Hearing.radius(event.loudness, params) then
		return -- out of range even without walls: skip the raycast
	end
	params.occluded = isOccluded(head.Position, event.position)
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
	remember(event.position, strength)
	soundMemory:add(event.position, strength, event.kind, event.source, t, errorScale)
	if event.source then
		lastKnown[event.source :: Player] = { position = event.position, time = t }
	end
	if event.kind == "Hide" and strength >= MonsterConfig.Hearing.SuspiciousHideStrength then
		for _, spot in S.HidingManager:SpotsNear(event.position, 6) do
			suspicious[spot] = t
		end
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

local function updateSearching()
	if not search or not root then
		startReturn(nil)
		return
	end
	if now() >= search.endsAt then
		-- nothing found: remember the corner so it is not searched again soon
		soundMemory:markFailed(search.center, now())
		startReturn(nil)
		return
	end
	-- currently checking a hiding spot
	if search.checking then
		if now() >= search.checkUntil then
			local spot = search.checking :: Model
			search.checking = nil
			local occupant = S.HidingManager:OccupantOf(spot)
			if occupant and S.GameManager:IsPlayerActive(occupant) and not S.HealthManager:IsInvulnerable(occupant) then
				S.HidingManager:ForceExit(occupant, "found")
				startAttack(occupant)
				-- found someone: the hit always lands
				if attack then
					attack.hitAt = now() + 0.25
				end
			end
		end
		return
	end
	-- next hide spot near
	if #search.hideSpots > 0 then
		local spot = search.hideSpots[1]
		local spotPart = spot:FindFirstChild("Exit") :: BasePart?
		if spotPart then
			local status = moveTo(spotPart.Position, T.PathRecomputeDefault, 4)
			if status == "arrived" then
				table.remove(search.hideSpots, 1)
				search.checking = spot
				search.checkUntil = now() + 1.6
				stopMoving()
				playSound("MonsterSniff")
				S.HidingManager:Rattle(spot)
			elseif status == "failed" then
				table.remove(search.hideSpots, 1)
			end
			return
		end
		table.remove(search.hideSpots, 1)
	end
	local point = search.points[search.index]
	if not point then
		-- finished points: linger and listen until the search time runs out
		if humanoid and humanoid.MoveDirection.Magnitude > 0 then
			stopMoving()
		end
		return
	end
	local status = moveTo(point, T.PathRecomputeDefault, 4)
	if status ~= "moving" then
		search.index += 1
		if rng:NextNumber() < 0.35 then
			startListening(rng:NextNumber(1, 2), false, ST.Searching)
		end
	end
end

-- Lost the chased player: guess where the sound trail was heading (fair - it
-- only uses positions it HEARD), then either search there or wait in ambush.
local function loseTarget(last: Vector3)
	chase = nil
	local guess = last
	if #trail >= 2 then
		local direction = flat(trail[#trail] - trail[math.max(1, #trail - 3)])
		if direction.Magnitude > 2 then
			guess = last + direction.Unit * B.TrailLead
		end
	end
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
		beginSearch(guess)
	end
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
	if math.abs(humanoid.WalkSpeed - desired) > 0.05 then
		humanoid.WalkSpeed = desired
	end
	updateSounds()
end

----------------------------------------------------------------------
-- public API
----------------------------------------------------------------------
function MonsterAI:Init(services)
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
	local spawnCF = CFrame.new(best.Position.X, 7.6, best.Position.Z)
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
	suspicious = {}
	trail = {}
	suspect = nil
	sectorVisited = {}
	lastKnown = {}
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
	local suspiciousCount = 0
	for _ in suspicious do
		suspiciousCount += 1
	end
	return {
		state = state,
		hottestZone = hottest,
		suspicious = suspiciousCount,
		searchHideSpots = if search then #search.hideSpots else 0,
		firstSearchSpot = if search and search.hideSpots[1] then search.hideSpots[1] else nil,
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
function MonsterAI:Unstick(): boolean
	if not active or not root or not monster then
		return false
	end
	local avoid = nil
	for _, p in S.GameManager:GetAlivePlayers() do
		local r = S.CharacterService:GetRoot(p)
		if r then
			avoid = r.Position
		end
	end
	local wp = nearestWaypoint(root.Position, avoid, if avoid then 50 else 0)
	if not wp then
		return false
	end
	stopMoving()
	search, target, pendingInvestigate, listen, losing, suspect, chase = nil, nil, nil, nil, nil, nil, nil
	;(monster :: Model):PivotTo(CFrame.new(wp + Vector3.new(0, 4, 0)))
	progressPos = wp
	progressTime = now()
	patrolGoal = nil
	setState(ST.Patrol)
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
	if chase and chase.player == player then
		local last = chase.lastHeard
		chase = nil
		if active then
			beginSearch(last)
		end
	end
end

return MonsterAI
