--!strict
-- MovementManager: server-authoritative movement speeds + stamina.
-- The client only tells the server which mode it WANTS (Sneak / Walk / Run);
-- the server decides the WalkSpeed (stamina, pushing a cart, hidden, dead).
-- Holding Run long enough turns into a Sprint (fastest + loudest).

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local GameConfig = require(Shared.Config.GameConfig)
local Net = require(Shared.Util.Net)

local MovementManager = {}
local S: any

local MODES = { Sneak = true, Walk = true, Run = true }
local M = GameConfig.Movement

-- fatigue (0..1): builds up slowly over a shift from running / sprinting /
-- pushing a loaded cart and wears off when resting (standing, sneaking,
-- hiding). It never blocks movement: it only makes stamina come back up to
-- 35% slower, and the client plays heavier breathing / a slight sway.
type MoveState = { mode: string, runSince: number?, stamina: number, exhausted: boolean, fatigue: number }
local states: { [Player]: MoveState } = {}

local function get(player: Player): MoveState
	local st = states[player]
	if not st then
		st = { mode = "Walk", runSince = nil, stamina = M.StaminaMax, exhausted = false, fatigue = 0 }
		states[player] = st
	end
	return st
end

function MovementManager:RefillStamina(player: Player)
	local st = get(player)
	st.stamina = M.StaminaMax
	st.exhausted = false
	player:SetAttribute("Stamina", M.StaminaMax)
end

function MovementManager:ResetStamina(player: Player)
	local st = get(player)
	st.stamina = M.StaminaMax
	st.exhausted = false
	st.mode = "Walk"
	st.runSince = nil
	st.fatigue = 0
	player:SetAttribute("Fatigue", 0)
	player:SetAttribute("Stamina", M.StaminaMax)
	player:SetAttribute("MoveMode", "Walk")
	player:SetAttribute("BoostUntil", nil)
end

-- No climbing on SHELF-LIKE furniture (shelves, fridges, freezers, endcaps,
-- racks, checkouts, vending machines: models tagged "NoClimb"). Small props
-- (boxes, chairs, tables, pallets...) can be climbed freely. A character
-- standing on tagged furniture is put back where it last stood elsewhere.
local CollectionService = game:GetService("CollectionService")
local lastGround: { [Player]: CFrame } = {}
local downParams = RaycastParams.new()
downParams.FilterType = Enum.RaycastFilterType.Exclude
local function standingOnNoClimb(player: Player, root: BasePart): boolean
	local ignore: { Instance } = {}
	for _, other in Players:GetPlayers() do
		if other.Character then
			table.insert(ignore, other.Character)
		end
	end
	downParams.FilterDescendantsInstances = ignore
	local hit = workspace:Raycast(root.Position, Vector3.new(0, -7, 0), downParams)
	if not hit then
		return false
	end
	local node: Instance? = hit.Instance
	while node and node ~= workspace do
		if CollectionService:HasTag(node, "NoClimb") then
			return true
		end
		node = node.Parent
	end
	return false
end
MovementManager.StandingOnNoClimb = standingOnNoClimb
local function preventClimbing(player: Player, humanoid: Humanoid, root: BasePart)
	if player:GetAttribute("Hidden") or not player:GetAttribute("Alive") then
		lastGround[player] = nil
		return
	end
	if humanoid.FloorMaterial == Enum.Material.Air then
		return -- mid-jump
	end
	if standingOnNoClimb(player, root) then
		local back = lastGround[player]
		if back then
			root.AssemblyLinearVelocity = Vector3.zero
			root.CFrame = back
			Net.fireClient("Notify", player, "You can't climb the shelves.", "info", 2)
		end
	else
		lastGround[player] = root.CFrame
	end
end


local accumulator = 0
local function step(dt: number)
	local t = os.clock()
	for _, player in Players:GetPlayers() do
		local humanoid = S.CharacterService:GetHumanoid(player)
		if not humanoid then
			continue
		end
		local st = get(player)
		local inMatch = S.GameManager:IsInMatch(player)
		local speed = M.Walk
		local moveMode = st.mode
		local root = S.CharacterService:GetRoot(player)
		local moving = false
		if root then
			local v = root.AssemblyLinearVelocity
			moving = Vector3.new(v.X, 0, v.Z).Magnitude > 2
		end
		if inMatch and root then
			preventClimbing(player, humanoid, root)
		end
		if not inMatch then
			-- lobby: relaxed movement, no stamina
			speed = if st.mode == "Run" then 20 elseif st.mode == "Sneak" then M.Sneak else 14
		elseif player:GetAttribute("Hidden") or not player:GetAttribute("Alive") then
			speed = 0
		else
			-- spicy chips: faster run / sprint, stamina comes back much faster
			local boosted = S.PickupService:IsBoosted(player)
			local runBoost = if boosted then GameConfig.SpicyChips.RunSpeedMultiplier else 1
			local regenBoost = if boosted then GameConfig.SpicyChips.StaminaRegenMultiplier else 1
			if st.mode == "Sneak" then
				speed = M.Sneak
				st.runSince = nil
			elseif st.mode == "Run" and not st.exhausted and moving then
				st.runSince = st.runSince or t
				if t - (st.runSince :: number) >= M.SprintAfter then
					speed = M.Sprint * runBoost
					moveMode = "Sprint"
					st.stamina -= M.SprintDrain * dt * S.ClassService:Mod(player, "staminaDrain", 1)
				else
					speed = M.Run * runBoost
					st.stamina -= M.RunDrain * dt * S.ClassService:Mod(player, "staminaDrain", 1)
				end
				if st.stamina <= 0 then
					st.stamina = 0
					st.exhausted = true
					Net.fireClient("Notify", player, "You're out of breath...", "warning", 2)
				end
			else
				speed = M.Walk
				if st.mode == "Run" and st.exhausted then
					moveMode = "Exhausted"
				elseif st.mode ~= "Run" then
					st.runSince = nil
				end
			end
			-- fatigue: + while running / sprinting / pushing a heavy cart, - while resting
			local load = player:GetAttribute("CartLoad") or 0
			local gain = if moveMode == "Sprint" then 0.012 elseif moveMode == "Run" then 0.006 else 0
			if player:GetAttribute("Pushing") and moving then
				gain += 0.0008 * load
			end
			local rest = if not moving then 0.01 elseif st.mode == "Sneak" then 0.006 elseif moveMode == "Walk" then 0.002 else 0
			st.fatigue = math.clamp(st.fatigue + (gain - rest) * dt, 0, 1)
			if moveMode ~= "Sprint" and (st.mode ~= "Run" or st.exhausted or not moving) then
				st.stamina = math.min(M.StaminaMax, st.stamina + M.StaminaRegen * dt * (if st.mode == "Sneak" then 1.3 else 1) * S.ClassService:Mod(player, "staminaRegen", 1) * S.UpgradeService:Mod("staminaRegen", 1) * regenBoost * (1 - 0.35 * st.fatigue))
			end
			if st.exhausted and st.stamina >= M.ExhaustedThreshold then
				st.exhausted = false
			end
			if player:GetAttribute("Pushing") then
				local load = player:GetAttribute("CartLoad") or 0
				speed *= M.PushMultiplier * (1 - 0.05 * load) * S.ClassService:Mod(player, "cartSpeed", 1)
			end
			if S.MatchState.get("Phase") ~= "Day" then
				speed = math.min(speed, M.Walk)
			end
		end
		if math.abs(humanoid.WalkSpeed - speed) > 0.01 then
			humanoid.WalkSpeed = speed
		end
		local roundedStamina = math.floor(st.stamina + 0.5)
		if player:GetAttribute("Stamina") ~= roundedStamina then
			player:SetAttribute("Stamina", roundedStamina)
		end
		if player:GetAttribute("MoveMode") ~= moveMode then
			player:SetAttribute("MoveMode", moveMode)
		end
		if player:GetAttribute("Hidden") and inMatch then
			st.fatigue = math.max(0, st.fatigue - 0.015 * dt) -- hiding is resting
		end
		local roundedFatigue = math.floor(st.fatigue * 20 + 0.5) / 20 -- replicate in 5% steps
		if player:GetAttribute("Fatigue") ~= roundedFatigue then
			player:SetAttribute("Fatigue", roundedFatigue)
		end
	end
end

function MovementManager:Init(services)
	S = services
end

function MovementManager:Start()
	Net.on("SetMovement", function(player, mode)
		if type(mode) ~= "string" or not MODES[mode] then
			return
		end
		local st = get(player)
		if st.mode ~= mode then
			st.mode = mode
			if mode ~= "Run" then
				st.runSince = nil
			end
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		states[player] = nil
		lastGround[player] = nil
	end)
	RunService.Heartbeat:Connect(function(dt)
		accumulator += dt
		if accumulator >= 0.1 then
			local elapsed = accumulator
			accumulator = 0
			step(elapsed)
		end
	end)
end

return MovementManager
